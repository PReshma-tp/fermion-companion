import 'dart:async';

import 'package:flutter/foundation.dart';

abstract class CaptureBackend {
  VoidCallback? onStopped;
  Future<bool> requestPermission();
  Future<void> start();
  Future<void> stop();
  Future<void> dispose();
}

enum CapturePhase { idle, starting, active, stopping, failed }

class CaptureController extends ChangeNotifier {
  CaptureController(this.backend) {
    backend.onStopped = () => unawaited(stop());
  }

  final CaptureBackend backend;
  CapturePhase phase = CapturePhase.idle;
  String? message;
  Duration elapsed = Duration.zero;
  Timer? _timer;
  DateTime? _startedAt;
  int _operation = 0;
  bool _disposed = false;

  bool get isActive => phase == CapturePhase.active;
  bool get isBusy =>
      phase == CapturePhase.starting || phase == CapturePhase.stopping;

  Future<void> start() async {
    if (_disposed || isActive || isBusy) return;
    final operation = ++_operation;
    phase = CapturePhase.starting;
    message = null;
    notifyListeners();
    try {
      final allowed = await backend.requestPermission();
      if (_disposed || operation != _operation) return;
      if (!allowed) {
        phase = CapturePhase.idle;
        message = 'Screen capture was cancelled. You can try again whenever you’re ready.';
        notifyListeners();
        return;
      }
      await backend.start();
      if (_disposed || operation != _operation) {
        await backend.stop();
        return;
      }
      phase = CapturePhase.active;
      elapsed = Duration.zero;
      _startedAt = DateTime.now();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        elapsed = DateTime.now().difference(_startedAt!);
        notifyListeners();
      });
      notifyListeners();
    } catch (error, stack) {
      debugPrint('Screen capture failed: $error\n$stack');
      try {
        await backend.stop();
      } catch (cleanupError) {
        debugPrint('Capture cleanup failed: $cleanupError');
      }
      if (_disposed || operation != _operation) return;
      phase = CapturePhase.failed;
      message = 'Couldn’t start screen capture. Please try again and approve the Android sharing prompt.';
      notifyListeners();
    }
  }

  Future<void> stop() async {
    if (_disposed || phase == CapturePhase.stopping) return;
    ++_operation;
    _timer?.cancel();
    _timer = null;
    phase = CapturePhase.stopping;
    notifyListeners();
    try {
      await backend.stop();
      if (_disposed) return;
      phase = CapturePhase.idle;
      elapsed = Duration.zero;
      message = null;
    } catch (error, stack) {
      debugPrint('Stopping capture failed: $error\n$stack');
      if (_disposed) return;
      phase = CapturePhase.failed;
      message = 'Couldn’t finish stopping capture. Use Android’s screen-sharing control to stop it.';
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    ++_operation;
    _timer?.cancel();
    backend.onStopped = null;
    unawaited(
      backend.dispose().catchError((Object error) {
        debugPrint('Capture disposal failed: $error');
      }),
    );
    super.dispose();
  }
}
