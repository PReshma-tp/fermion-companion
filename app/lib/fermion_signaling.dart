import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Fermion's request envelope, independent of the media adapter.
class FermionSignaling {
  WebSocket? _socket;
  final _pending = <String, Completer<Map<String, dynamic>>>{};
  int _sequence = 0;
  bool _closed = false;
  void Function(String event)? onEnded;

  Future<void> connect(Uri uri) async {
    final socket = await WebSocket.connect(uri.toString())
        .timeout(const Duration(seconds: 15));
    if (_closed) {
      await socket.close();
      throw StateError('Connection cancelled');
    }
    _socket = socket;
    _socket!.pingInterval = const Duration(seconds: 10);
    _socket!.listen(
      _receive,
      onError: (Object _) => _ended('Connection lost'),
      onDone: () => _ended('Classroom connection closed'),
    );
  }

  void _receive(dynamic raw) {
    try {
      final message = Map<String, dynamic>.from(
        jsonDecode(raw as String) as Map,
      );
      final payload = Map<String, dynamic>.from(message['payload'] as Map);
      final event = payload['eventType'];
      if (const [
        'sessionAlreadyActive',
        'sessionReplaced',
        'liveSessionEnded',
        'removedFromMeeting',
        'blacklistedFromMeeting',
      ].contains(event)) {
        _ended(event as String);
        unawaited(close());
        return;
      }
      _pending.remove(message['messageId'])?.complete(payload);
    } catch (_) {
      _ended('Invalid signaling message');
      unawaited(close());
    }
  }

  Future<Map<String, dynamic>> request(
    String event, [
    Map<String, dynamic> fields = const {},
  ]) async {
    final socket = _socket;
    if (socket == null || socket.readyState != WebSocket.open) {
      throw StateError('Not connected to the classroom');
    }
    final id = 'companion-${++_sequence}';
    final response = Completer<Map<String, dynamic>>();
    _pending[id] = response;
    try {
      socket.add(
        jsonEncode({
          'messageId': id,
          'payload': {'eventType': event, ...fields},
        }),
      );
      final reply = await response.future.timeout(const Duration(seconds: 15));
      final data = Map<String, dynamic>.from((reply['payload'] as Map?) ?? {});
      if (data['status'] == 'error') {
        // Do not include server errors that might contain credentials in UI/logs.
        throw StateError('The server rejected $event');
      }
      return data;
    } finally {
      _pending.remove(id);
    }
  }

  void _ended(String reason) {
    for (final pending in _pending.values) {
      if (!pending.isCompleted) pending.completeError(StateError(reason));
    }
    _pending.clear();
    onEnded?.call(reason);
  }

  Future<void> close() async {
    _closed = true;
    final socket = _socket;
    _socket = null;
    _ended('Disconnected');
    await socket?.close();
  }
}
