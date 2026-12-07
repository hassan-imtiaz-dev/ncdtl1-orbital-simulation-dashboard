import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/ui/state/simulation_providers.dart';

/// Shared simulation clock controls: play/pause, reset, speed multiplier,
/// step nudge, and 0..86400 s time slider.
class SimulationClockBar extends ConsumerWidget {
  const SimulationClockBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clock = ref.watch(clockProvider);
    final notifier = ref.read(clockProvider.notifier);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton.filled(
                tooltip: clock.isPlaying ? 'Pause' : 'Play',
                onPressed: notifier.togglePlayPause,
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                ),
                icon: Icon(clock.isPlaying ? Icons.pause : Icons.play_arrow),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Reset to epoch (t = 0)',
                onPressed: notifier.reset,
                icon: const Icon(Icons.replay, size: 18),
              ),
              IconButton(
                tooltip: 'Step -10 s',
                onPressed: () => notifier.seekSeconds(clock.elapsedSeconds - 10),
                icon: const Icon(Icons.fast_rewind, size: 18),
              ),
              IconButton(
                tooltip: 'Step +10 s',
                onPressed: () => notifier.seekSeconds(clock.elapsedSeconds + 10),
                icon: const Icon(Icons.fast_forward, size: 18),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _formatUtc(clock.currentUtc),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFF8FAFC),
                ),
              ),
              Text(
                'MET ${_formatDuration(clock.elapsedSeconds)} / ${_formatDuration(clock.durationSeconds.toDouble())}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: Color(0xFF94A3B8),
                ),
              ),
            ],
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 220, maxWidth: 460),
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              ),
              child: Slider(
                value: clock.elapsedSeconds.clamp(
                  0.0,
                  clock.durationSeconds.toDouble(),
                ),
                min: 0.0,
                max: clock.durationSeconds.toDouble(),
                onChanged: (v) => notifier.seekSeconds(v),
              ),
            ),
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 4,
            children: [
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Text(
                  'SPEED',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              ),
              for (final mult in MissionConstants.playbackSpeedOptions)
                ChoiceChip(
                  label: Text('${mult.toInt()}x'),
                  selected: clock.speedMultiplier == mult,
                  visualDensity: VisualDensity.compact,
                  labelStyle: const TextStyle(fontSize: 11),
                  onSelected: (_) => notifier.setSpeedMultiplier(mult),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _formatUtc(DateTime utc) {
    final u = utc.toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${u.year}-${two(u.month)}-${two(u.day)} '
        '${two(u.hour)}:${two(u.minute)}:${two(u.second)} UTC';
  }

  static String _formatDuration(double seconds) {
    final total = seconds.round().clamp(0, 9999999);
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    return '${h.toString().padLeft(2, '0')}:'
        '${m.toString().padLeft(2, '0')}:'
        '${s.toString().padLeft(2, '0')}';
  }
}
