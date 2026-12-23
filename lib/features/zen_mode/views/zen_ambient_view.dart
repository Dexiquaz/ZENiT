import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/providers/settings_provider.dart';
import '../providers/zen_mode_provider.dart';

Future<void> openZenAmbientView(BuildContext context) {
  return Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      builder: (_) => const ZenAmbientView(),
      settings: const RouteSettings(name: 'zen_ambient_focus'),
    ),
  );
}

class ZenAmbientView extends ConsumerStatefulWidget {
  const ZenAmbientView({super.key});

  @override
  ConsumerState<ZenAmbientView> createState() => _ZenAmbientViewState();
}

class _ZenAmbientViewState extends ConsumerState<ZenAmbientView> {
  static const _orientationChannel = MethodChannel('zenit/orientation');
  static const _driftOffsets = <Offset>[
    Offset(0, 0),
    Offset(8, -5),
    Offset(-6, 6),
    Offset(6, 7),
    Offset(-8, -3),
    Offset(4, -6),
  ];

  Timer? _hideControlsTimer;
  bool _controlsVisible = true;
  bool _isClosingRoute = false;

  @override
  void initState() {
    super.initState();
    _enterAmbientPresentation();
    _showControlsTemporarily();
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    unawaited(_exitAmbientPresentation());
    super.dispose();
  }

  Future<void> _enterAmbientPresentation() async {
    await _setAmbientRotationOverride();
    await WakelockPlus.enable();
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  Future<void> _exitAmbientPresentation() async {
    await WakelockPlus.disable();
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await _clearAmbientRotationOverride();
  }

  Future<void> _setAmbientRotationOverride() async {
    try {
      await _orientationChannel.invokeMethod<void>(
        'setAmbientRotationOverride',
      );
    } on MissingPluginException {
      // Non-Android platforms do not expose this channel.
    } on PlatformException {
      // Keep Ambient usable even when orientation override fails.
    }
  }

  Future<void> _clearAmbientRotationOverride() async {
    try {
      await _orientationChannel.invokeMethod<void>(
        'clearAmbientRotationOverride',
      );
    } on MissingPluginException {
      // Non-Android platforms do not expose this channel.
    } on PlatformException {
      // No-op when cleanup fails; app falls back to system behavior.
    }
  }

  Future<void> _requestCloseAmbient() async {
    if (!mounted || _isClosingRoute) return;
    _isClosingRoute = true;

    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;

    final route = ModalRoute.of(context);
    if (route?.isCurrent != true) {
      _isClosingRoute = false;
      return;
    }

    final navigator = Navigator.of(context, rootNavigator: true);
    if (navigator.canPop()) {
      navigator.pop();
    }
  }

  void _showControlsTemporarily() {
    if (!mounted) return;

    setState(() => _controlsVisible = true);
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      setState(() => _controlsVisible = false);
    });
  }

  void _toggleControls() {
    if (_controlsVisible) {
      _hideControlsTimer?.cancel();
      setState(() => _controlsVisible = false);
    } else {
      _showControlsTemporarily();
    }
  }

  Offset _currentDriftOffset(ZenTimerState state) {
    final startedAt = state.sessionStartedAt;
    if (startedAt == null) {
      return _driftOffsets.first;
    }

    final minuteIndex = DateTime.now().difference(startedAt).inMinutes;
    return _driftOffsets[minuteIndex % _driftOffsets.length];
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(zenTimerProvider);
    final notifier = ref.read(zenTimerProvider.notifier);
    ref.listen<ZenTimerState>(zenTimerProvider, (previous, next) {
      final hadSession = previous?.activeSessionId != null;
      final hasSession = next.activeSessionId != null;
      if (hadSession && !hasSession) {
        unawaited(_requestCloseAmbient());
      }
    });
    final colorScheme = Theme.of(context).colorScheme;
    final aodBackground = colorScheme.scrim.withValues(alpha: 1);
    final isDarkBackground =
        ThemeData.estimateBrightnessForColor(aodBackground) == Brightness.dark;
    final baseForeground = isDarkBackground ? Colors.white : Colors.black;
    final strongText = baseForeground.withValues(alpha: 0.9);
    final softText = baseForeground.withValues(alpha: 0.62);
    final mutedPrimary = Color.alphaBlend(
      baseForeground.withValues(alpha: 0.12),
      colorScheme.primary,
    ).withValues(alpha: 0.88);
    final timeParts = state.timeLabel.split(':');
    final minuteLabel = timeParts.isNotEmpty ? timeParts.first : '00';
    final secondLabel = timeParts.length > 1 ? timeParts.last : '00';

    Future<void> closeAmbient() => _requestCloseAmbient();

    final drift = _currentDriftOffset(state);
    final reducedMotion =
        ref.watch(settingsProvider).value?.reducedMotion ?? false;
    final motionDuration = reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 700);
    final controlsDuration = reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 180);

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (_, __) {
        _hideControlsTimer?.cancel();
      },
      child: Scaffold(
        backgroundColor: aodBackground,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggleControls,
          child: SafeArea(
            child: Stack(
              children: [
                Center(
                  child: AnimatedContainer(
                    duration: motionDuration,
                    curve: Curves.easeInOut,
                    transform: Matrix4.translationValues(drift.dx, drift.dy, 0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          state.phaseLabel,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: mutedPrimary,
                                letterSpacing: 0,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _ClockPanel(
                              value: minuteLabel,
                              textColor: strongText,
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: Text(
                                ':',
                                style: Theme.of(context).textTheme.displaySmall
                                    ?.copyWith(
                                      color: strongText.withValues(alpha: 0.7),
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                            _ClockPanel(
                              value: secondLabel,
                              textColor: strongText,
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Text(
                          state.isRunning
                              ? 'Focus session active'
                              : '${state.phaseLabel} paused',
                          style: Theme.of(
                            context,
                          ).textTheme.bodyMedium?.copyWith(color: softText),
                        ),
                        if (state.hasLinkedTask) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            width: 280,
                            child: Text(
                              state.linkedTaskTitle ?? 'Linked task',
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyLarge
                                  ?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: strongText,
                                  ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        SizedBox(
                          width: 240,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              minHeight: 3,
                              value: state.progress,
                              backgroundColor: strongText.withValues(
                                alpha: 0.12,
                              ),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                mutedPrimary.withValues(alpha: 0.7),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!_controlsVisible)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 8,
                    child: Center(
                      child: Text(
                        'Tap to show controls',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: softText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 20,
                  child: AnimatedOpacity(
                    opacity: _controlsVisible ? 1 : 0,
                    duration: controlsDuration,
                    child: IgnorePointer(
                      ignoring: !_controlsVisible,
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: strongText.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            if (state.isRunning)
                              FilledButton.icon(
                                onPressed: () {
                                  notifier.pause();
                                  _showControlsTemporarily();
                                },
                                icon: const Icon(Icons.pause),
                                label: const Text('Pause'),
                              )
                            else
                              FilledButton.icon(
                                onPressed: state.hasStarted
                                    ? () {
                                        notifier.resume();
                                        _showControlsTemporarily();
                                      }
                                    : null,
                                icon: const Icon(Icons.play_arrow),
                                label: const Text('Resume'),
                              ),
                            OutlinedButton.icon(
                              onPressed: state.hasStarted
                                  ? () {
                                      notifier.skipPhase();
                                      _showControlsTemporarily();
                                    }
                                  : null,
                              icon: const Icon(Icons.skip_next),
                              label: const Text('Skip'),
                            ),
                            OutlinedButton.icon(
                              onPressed: state.hasStarted
                                  ? () async {
                                      final navigator = Navigator.of(context);
                                      await notifier.reset();
                                      if (!mounted) return;
                                      if (navigator.canPop()) {
                                        navigator.pop();
                                      }
                                    }
                                  : null,
                              icon: const Icon(Icons.stop_circle_outlined),
                              label: const Text('End'),
                            ),
                            OutlinedButton.icon(
                              onPressed: closeAmbient,
                              icon: const Icon(
                                Icons.dashboard_customize_outlined,
                              ),
                              label: const Text('Details'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ClockPanel extends StatelessWidget {
  final String value;
  final Color textColor;

  const _ClockPanel({required this.value, required this.textColor});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 150,
      child: Text(
        value,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.displayLarge?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
          color: textColor,
        ),
      ),
    );
  }
}
