import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'capture_controller.dart';

class AndroidCaptureBackend extends CaptureBackend {
  AndroidCaptureBackend() {
    _service.setMethodCallHandler((call) async {
      if (call.method == 'captureServiceStopped' && _stream != null) {
        onStopped?.call();
      }
    });
  }

  static const _service = MethodChannel('companion_mode/screen_capture');
  final renderer = RTCVideoRenderer();
  MediaStream? _stream;
  MediaStream? get stream => _stream;
  bool _initialized = false;
  bool _disposed = false;
  Future<void>? _stopping;

  @override
  Future<bool> requestPermission() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      throw UnsupportedError('This POC currently supports Android only.');
    }
    // A denial does not block capture; the in-app stop control remains available.
    await _service.invokeMethod<bool>('requestNotificationPermission');
    // Ask on every start: Android capture tokens cannot be reused.
    return Helper.requestCapturePermission();
  }

  @override
  Future<void> start() async {
    if (_disposed) throw StateError('Capture backend is disposed.');
    if (!_initialized) {
      await renderer.initialize();
      _initialized = true;
    }
    if (_disposed) throw StateError('Capture backend is disposed.');
    // The native method returns only after the mediaProjection service is foreground.
    await _service.invokeMethod<void>('startService');
    final stream = await navigator.mediaDevices.getDisplayMedia({
      'video': true,
      'audio': false,
    });
    _stream = stream;
    if (stream.getVideoTracks().isEmpty || stream.getAudioTracks().isNotEmpty) {
      throw StateError('Expected screen video only.');
    }
    for (final track in stream.getVideoTracks()) {
      track.onEnded = () => onStopped?.call();
    }
    await renderer.setSrcObject(stream: stream);
  }

  @override
  Future<void> stop() {
    return _stopping ??= _stop().whenComplete(() => _stopping = null);
  }

  Future<void> _stop() async {
    final stream = _stream;
    _stream = null;
    Object? failure;
    try {
      if (_initialized) await renderer.setSrcObject();
    } catch (error) {
      failure = error;
    }
    if (stream != null) {
      for (final track in stream.getTracks()) {
        track.onEnded = null;
        try {
          await track.stop();
        } catch (error) {
          failure ??= error;
        }
      }
      try {
        await stream.dispose();
      } catch (error) {
        failure ??= error;
      }
    }
    try {
      await _service.invokeMethod<void>('stopService');
    } catch (error) {
      failure ??= error;
    }
    if (failure != null) throw failure;
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _service.setMethodCallHandler(null);
    try {
      await stop();
    } finally {
      if (_initialized) await renderer.dispose();
    }
  }
}
