import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:mediasfu_mediasoup_client/mediasfu_mediasoup_client.dart' as ms;

// The pinned adapter uses this type publicly but does not re-export it.
import 'package:mediasfu_mediasoup_client/src/handlers/handler_interface.dart'
    show RTCIceServer, RTCIceCredentialType;

import 'fermion_signaling.dart';

class ClassroomPublisher extends ChangeNotifier {
  FermionSignaling? _signaling;
  ms.Device? _device;
  ms.Transport? _transport;
  ms.Producer? _producer;
  Completer<ms.Producer>? _producing;
  Timer? _heartbeat;
  bool busy = false;
  bool connected = false;
  bool publishing = false;
  bool _disposed = false;
  String status = 'Not connected to a classroom';
  int? localMediaPort;
  VoidCallback? onConnectionLost;

  String _diagnostic(Object error) => error.toString()
      .replaceAll(RegExp(r'(?:ws|wss|http|https)://[^\s]+'), '[URL removed]')
      .replaceAll(RegExp(r'eyJ[A-Za-z0-9_=-]+\.[A-Za-z0-9_=-]+\.[A-Za-z0-9_=-]+'), '[token removed]');

  void _update(String value) {
    status = value;
    if (!_disposed) notifyListeners();
  }

  static Uri connectionUri(String input) {
    final uri = Uri.parse(input.trim());
    if (!['ws', 'wss'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        (uri.queryParameters['token'] ?? '').isEmpty) {
      throw const FormatException(
        'Paste a server-issued WebSocket URL with a token.',
      );
    }
    if (uri.queryParameters.containsKey('takeover')) {
      throw const FormatException('Takeover connections are not supported.');
    }
    return uri.replace(
      queryParameters: {...uri.queryParameters, 'purpose': 'signaling'},
    );
  }

  Future<void> connect(String input) async {
    if (busy || connected || _disposed) return;
    busy = true;
    _update('Connecting to classroom…');
    try {
      final uri = connectionUri(input);
      if (uri.userInfo.isNotEmpty)
        throw const FormatException(
          'Use a token URL without embedded user credentials.',
        );
      final signaling = FermionSignaling();
      _signaling = signaling;
      signaling.onEnded = (reason) {
        if (_signaling != signaling) return;
        unawaited(disconnect(reason: reason));
        onConnectionLost?.call();
      };
      await signaling.connect(uri);
      final state = await signaling.request(
        'syncInitialMeetingStateWithServer',
      );
      if (_signaling != signaling || _disposed) return;
      final personal = state['personalUserData'] as Map;
      final permissions = personal['initialPermissions'] as Map?;
      if (personal['userType'] != 'regular' ||
          permissions?['isScreenshareAllowed'] != true) {
        throw StateError('This participant is not allowed to share a screen');
      }
      final caps = await signaling.request('getRouterRtpCapabilities');
      final device = ms.Device();
      _device = device;
      await device.load(
        routerRtpCapabilities: ms.RtpCapabilities.fromMap(
          caps['rtpCapabilities'] as Map,
        ),
      );
      if (_signaling != signaling || _disposed) return;
      final result = await signaling.request('createWebrtcTransport', {
        'transportType': 'producer',
      });
      if (_signaling != signaling || _disposed) return;
      final params = Map<String, dynamic>.from(
        result['connectionParams'] as Map,
      );
      final candidates = List<Map<String, dynamic>>.from(
        (params['iceCandidates'] as List).map(
          (e) => Map<String, dynamic>.from(e as Map),
        ),
      );
      // ADB reverse forwards TCP only. Keep the server's normal UDP path for browsers.
      if (['127.0.0.1', 'localhost'].contains(uri.host)) {
        candidates.removeWhere((e) => e['protocol'] != 'tcp');
        if (candidates.isEmpty) {
          throw StateError(
            'Restart the local media server to enable TCP forwarding',
          );
        }
        localMediaPort = candidates.first['port'] as int;
      }
      final transport = device.createSendTransport(
        id: params['id'] as String,
        iceParameters: ms.IceParameters.fromMap(params['iceParameters'] as Map),
        iceCandidates: candidates.map(ms.IceCandidate.fromMap).toList(),
        dtlsParameters: ms.DtlsParameters.fromMap(
          params['dtlsParameters'] as Map,
        ),
        iceServers: ((params['iceServers'] as List?) ?? [])
            .map(
              (e) => RTCIceServer(
                urls: e['urls'] is String
                    ? [e['urls'] as String]
                    : List<String>.from(e['urls'] as List),
                username: e['username'] as String? ?? '',
                credential: e['credential'],
                credentialType: RTCIceCredentialType.password,
              ),
            )
            .toList(),
        producerCallback: (ms.Producer producer) {
          if (_disposed || !connected || _producing == null) {
            producer.close();
            unawaited(
              signaling
                  .request('closeProducer', {
                    'payload': {'producerId': producer.id},
                  })
                  .catchError((Object _) => <String, dynamic>{}),
            );
          } else {
            _producer = producer;
            if (!_producing!.isCompleted) _producing!.complete(producer);
          }
        },
      );
      _transport = transport;
      transport.on('connect', (Map data) async {
        try {
          await signaling.request('webrtcTransportConnect', {
            'payload': {
              'dtlsParametersJsonString': jsonEncode(
                data['dtlsParameters'].toMap(),
              ),
              'transportType': 'producer',
            },
          });
          data['callback']();
        } catch (error) {
          debugPrint('Companion transport negotiation: ${_diagnostic(error)}');
          data['errback'](StateError('Transport negotiation failed')); 
        }
      });
      transport.on('produce', (Map data) async {
        try {
          final result = await signaling.request(
            'createProducerFromWebrtcTransport',
            {
              'payload': {
                'kind': 'video',
                'mediaType': 'screenshare',
                'rtpParametersJsonString': jsonEncode(
                  data['rtpParameters'].toMap(),
                ),
              },
            },
          );
          data['callback'](result['producerId']);
        } catch (error) {
          debugPrint('Companion producer creation: ${_diagnostic(error)}');
          data['errback'](StateError('Screen publication rejected')); 
        }
      });
      transport.on('connectionstatechange', (Map data) {
        if (_transport != transport) return;
        final state = data['connectionState'];
        if (state == 'connected' && _producer != null) {
          publishing = true;
          _update('Screen video connected · Verify playback on the laptop');
        } else if (state == 'failed' || state == 'disconnected') {
          unawaited(
            disconnect(reason: 'Media connection lost. Reconnect to retry.'),
          );
          onConnectionLost?.call();
        }
      });
      connected = true;
      _heartbeat = Timer.periodic(const Duration(seconds: 20), (_) {
        unawaited(
          signaling.request('ping').catchError((Object _) {
            if (_signaling == signaling) {
              unawaited(disconnect(reason: 'Classroom connection timed out'));
              onConnectionLost?.call();
            }
            return <String, dynamic>{};
          }),
        );
      });
      _update('Connected as ${personal['userFullName']} · Ready to publish');
    } catch (error) {
      final message = error is FormatException
          ? error.message
          : error is StateError
          ? error.message.toString()
          : 'Could not connect. Check the URL, authorization and ADB forwarding.';
      await disconnect(reason: message);
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> publish(ms.MediaStream stream) async {
    if (!connected || busy || _producer != null || _disposed) return;
    busy = true;
    _producing = Completer<ms.Producer>();
    _update('Negotiating screen video…');
    try {
      final codec = _device!.rtpCapabilities.codecs.firstWhere(
        (codec) => codec.mimeType.toLowerCase() == 'video/vp8',
      );
      debugPrint('Companion publish: VP8 with adapter default encoding');
      _transport!.produce(
        track: stream.getVideoTracks().single,
        stream: stream,
        codec: codec,
        stopTracks: false,
        source: 'screenshare',
        // Use the adapter's default single encoding. Explicit encodings hit
        // a nullable scalabilityMode dereference in adapter 0.1.7.
        appData: {'mediaType': 'screenshare'},
      );
      await _producing!.future.timeout(const Duration(seconds: 25));
      if (_transport?.connectionState == 'connected') {
        publishing = true;
        _update('Screen video connected · Verify playback on the laptop');
      } else {
        _update('Producer created · Waiting for media connection');
      }
    } catch (error) {
      debugPrint('Companion publish failed: ${_diagnostic(error)}');
      await disconnect(
        reason: 'Could not publish: ${_diagnostic(error)}',
      );
      onConnectionLost?.call();
    } finally {
      _producing = null;
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> stopPublishing() async {
    final producer = _producer;
    _producer = null;
    publishing = false;
    producer?.close();
    if (producer != null) {
      try {
        await _signaling?.request('closeProducer', {
          'payload': {'producerId': producer.id},
        });
      } catch (_) {
        await disconnect(reason: 'Share cleanup failed. Reconnect to retry.');
        return;
      }
    }
    if (connected) _update('Connected · Screen sharing stopped');
  }

  Future<void> disconnect({String reason = 'Disconnected'}) async {
    final signaling = _signaling;
    _signaling = null;
    if (_producing != null && !_producing!.isCompleted) {
      _producing!.completeError(StateError('Publishing cancelled'));
    }
    connected = false;
    publishing = false;
    _heartbeat?.cancel();
    _heartbeat = null;
    _producer?.close();
    _producer = null;
    _transport?.close();
    _transport = null;
    _device = null;
    localMediaPort = null;
    signaling?.onEnded = null;
    await signaling?.close();
    _update(reason);
  }

  @override
  void dispose() {
    _disposed = true;
    onConnectionLost = null;
    unawaited(disconnect());
    super.dispose();
  }
}
