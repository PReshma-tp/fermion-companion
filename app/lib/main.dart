import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'android_capture_backend.dart';
import 'capture_controller.dart';
import 'classroom_publisher.dart';

void main() => runApp(const CompanionApp());

const _background = Color(0xFF131619);
const _surface = Color(0xFF1E2227);
const _muted = Color(0xFFA9B0BB);
const _blue = Color(0xFFA8C7FA);
const _green = Color(0xFFC4EED0);

class CompanionApp extends StatelessWidget {
  const CompanionApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Fermion Companion',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: _background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: _blue,
        brightness: Brightness.dark,
      ),
      fontFamily: 'sans-serif',
    ),
    home: const CapturePage(),
  );
}

class CapturePage extends StatefulWidget {
  const CapturePage({super.key, this.controller, this.preview});

  final CaptureController? controller;
  final Widget? preview;

  @override
  State<CapturePage> createState() => _CapturePageState();
}

class _CapturePageState extends State<CapturePage> {
  AndroidCaptureBackend? _backend;
  late final CaptureController _capture;
  final _classroom = ClassroomPublisher();
  final _connectionUrl = TextEditingController();
  bool _wasActive = false;

  void _captureChanged() {
    final active = _capture.isActive;
    if (active && !_wasActive && _classroom.connected) {
      final stream = _backend?.stream;
      if (stream != null) unawaited(_classroom.publish(stream));
    } else if (!active && _wasActive && _classroom.connected) {
      if (_classroom.busy) {
        unawaited(
          _classroom.disconnect(
            reason: 'Capture stopped. Reconnect to share again.',
          ),
        );
      } else {
        unawaited(_classroom.stopPublishing());
      }
    }
    _wasActive = active;
  }

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _capture = widget.controller!;
    } else {
      _backend = AndroidCaptureBackend();
      _capture = CaptureController(_backend!);
    }
    _capture.addListener(_captureChanged);
    _classroom.onConnectionLost = () {
      if (_capture.isActive) unawaited(_capture.stop());
    };
  }

  @override
  void dispose() {
    _capture.removeListener(_captureChanged);
    _classroom.dispose();
    _connectionUrl.dispose();
    if (widget.controller == null) _capture.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([_capture, _classroom]),
    builder: (context, _) {
      final active = _capture.isActive;
      final minutes = _capture.elapsed.inMinutes.toString().padLeft(2, '0');
      final seconds = (_capture.elapsed.inSeconds % 60).toString().padLeft(
        2,
        '0',
      );
      return PopScope(
        canPop: !active && !_capture.isBusy,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && active) _capture.stop();
        },
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1280),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _header(active),
                      const SizedBox(height: 24),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            if (constraints.maxWidth >= 820) {
                              return Row(
                                children: [
                                  Expanded(flex: 7, child: _preview(active)),
                                  const SizedBox(width: 28),
                                  Expanded(
                                    flex: 4,
                                    child: SingleChildScrollView(
                                      child: _details(active),
                                    ),
                                  ),
                                ],
                              );
                            }
                            return ListView(
                              children: [
                                SizedBox(
                                  height: constraints.maxHeight * .55 < 220
                                      ? 220
                                      : constraints.maxHeight * .55,
                                  child: _preview(active),
                                ),
                                const SizedBox(height: 24),
                                _details(active),
                              ],
                            );
                          },
                        ),
                      ),
                      if (_capture.message != null) ...[
                        const SizedBox(height: 12),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _capture.message!,
                            style: const TextStyle(color: _blue, fontSize: 14),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      _controls(active, '$minutes:$seconds'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _header(bool active) => Row(
    children: [
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: _blue,
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(
          Icons.cast_rounded,
          color: Color(0xFF17345B),
          size: 25,
        ),
      ),
      const SizedBox(width: 12),
      const Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Fermion',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w600,
                letterSpacing: -.5,
              ),
            ),
            Text('Companion', style: TextStyle(color: _muted, fontSize: 13)),
          ],
        ),
      ),
      Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF22392C) : _surface,
            borderRadius: BorderRadius.circular(30),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                active ? Icons.circle : Icons.science_outlined,
                size: 12,
                color: active ? _green : _muted,
              ),
              const SizedBox(width: 7),
              Text(
                active ? 'Capture on' : 'Local test',
                style: TextStyle(color: active ? _green : _muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _preview(bool active) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: _surface,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(
        color: active ? _green.withValues(alpha: .65) : const Color(0xFF353A41),
        width: active ? 2 : 1,
      ),
    ),
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              Icon(
                active
                    ? Icons.present_to_all_rounded
                    : Icons.desktop_windows_outlined,
                color: active ? _green : _muted,
                size: 18,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  active ? 'Your screen · local preview' : 'Screen preview',
                  style: const TextStyle(fontSize: 13, color: _muted),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: active
              ? ColoredBox(
                  color: Colors.black,
                  child:
                      widget.preview ??
                      RTCVideoView(
                        _backend!.renderer,
                        mirror: false,
                        objectFit:
                            RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
                      ),
                )
              : Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: 280,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 90,
                              height: 90,
                              decoration: BoxDecoration(
                                color: const Color(0xFF2A3443),
                                borderRadius: BorderRadius.circular(28),
                              ),
                              child: const Icon(
                                Icons.screen_share_outlined,
                                color: _blue,
                                size: 43,
                              ),
                            ),
                            const SizedBox(height: 20),
                            const Text(
                              'A little screen. Big ideas.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Your preview will appear here.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: _muted, fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Text(
            _classroom.connected
                ? _classroom.status
                : 'Preview only · Not connected to a classroom',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted, fontSize: 12),
          ),
        ),
      ],
    ),
  );

  Widget _classroomControls() => Container(
    margin: const EdgeInsets.only(bottom: 24),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: _surface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Test classroom',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        const Text(
          'Use a server-issued connection URL for a separate test participant.',
          style: TextStyle(color: _muted, fontSize: 13),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _connectionUrl,
          enabled: !_classroom.connected && !_classroom.busy,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(
            labelText: 'WebSocket connection URL',
            hintText: 'ws://127.0.0.1:10000/ws?token=…',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.tonal(
          onPressed: _classroom.busy || _capture.isActive || _capture.isBusy
              ? null
              : () async {
                  if (_classroom.connected) {
                    await _classroom.disconnect();
                  } else {
                    await _classroom.connect(_connectionUrl.text);
                    if (_classroom.connected) _connectionUrl.clear();
                  }
                },
          child: Text(
            _classroom.busy
                ? 'Please wait…'
                : _classroom.connected
                ? 'Disconnect'
                : 'Connect',
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _classroom.status,
          style: const TextStyle(color: _blue, fontSize: 13),
        ),
        if (_classroom.localMediaPort != null) ...[
          const SizedBox(height: 10),
          const Text(
            'Before sharing, run in WSL:',
            style: TextStyle(color: _muted, fontSize: 12),
          ),
          SelectableText(
            'adb reverse tcp:${_classroom.localMediaPort} tcp:${_classroom.localMediaPort}',
            style: const TextStyle(fontSize: 13),
          ),
        ],
      ],
    ),
  );

  Widget _details(bool active) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _classroomControls(),
      Text(
        active
            ? 'Your screen is\nbeing captured.'
            : 'Ready to share\nyour ideas?',
        style: const TextStyle(
          fontSize: 34,
          height: 1.12,
          fontWeight: FontWeight.w500,
          letterSpacing: -1,
        ),
      ),
      const SizedBox(height: 16),
      Text(
        active
            ? 'Open your slides or notes app to try capturing it. Return here to stop, or use the Companion notification.'
            : 'Present slides, sketch a solution, or write with your stylus. Start with a quick screen-capture test.',
        style: const TextStyle(color: _muted, fontSize: 16, height: 1.55),
      ),
      const SizedBox(height: 24),
      if (!active) ...[
        _step('1', 'Tap Share screen'),
        _step('2', 'Choose an app or your entire screen'),
        _step('3', 'Approve Android’s sharing prompt'),
      ] else
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF22392C),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.tips_and_updates_outlined, color: _green, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Sharing your entire screen can create a repeating preview here. Choose a single app for a cleaner test.',
                  style: TextStyle(color: _green, height: 1.5),
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 20),
      const Wrap(
        spacing: 16,
        runSpacing: 10,
        children: [
          _QuietLabel(icon: Icons.mic_off_outlined, text: 'Microphone off'),
          _QuietLabel(icon: Icons.videocam_off_outlined, text: 'Camera off'),
        ],
      ),
    ],
  );

  Widget _step(String number, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      children: [
        Container(
          width: 27,
          height: 27,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: Color(0xFF2B3037),
            shape: BoxShape.circle,
          ),
          child: Text(
            number,
            style: const TextStyle(color: _blue, fontSize: 12),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
      ],
    ),
  );

  Widget _controls(bool active, String timer) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: _surface,
      borderRadius: BorderRadius.circular(22),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final button = FilledButton.icon(
          onPressed: _capture.isBusy
              ? null
              : (active ? _capture.stop : _capture.start),
          style: FilledButton.styleFrom(
            backgroundColor: active ? const Color(0xFFB83B35) : _blue,
            foregroundColor: active ? Colors.white : const Color(0xFF142F50),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 19),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          icon: _capture.isBusy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  active
                      ? Icons.stop_screen_share_outlined
                      : Icons.present_to_all_rounded,
                  size: 22,
                ),
          label: Text(
            _capture.phase == CapturePhase.starting
                ? 'Starting…'
                : _capture.phase == CapturePhase.stopping
                ? 'Stopping…'
                : active
                ? 'Stop capture'
                : 'Share screen',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        );
        final status = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              active ? 'Screen capture · $timer' : 'Your screen, on your terms',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 4),
            const Text(
              'Screen video only. No audio.',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
          ],
        );
        if (constraints.maxWidth < 500) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [status, const SizedBox(height: 14), button],
          );
        }
        return Row(
          children: [
            Expanded(child: status),
            const SizedBox(width: 16),
            button,
          ],
        );
      },
    ),
  );
}

class _QuietLabel extends StatelessWidget {
  const _QuietLabel({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 17, color: _muted),
      const SizedBox(width: 7),
      Text(text, style: const TextStyle(color: _muted, fontSize: 12)),
    ],
  );
}
