import 'package:orbital_simulation_dashboard/bus/obsw/modes.dart';

enum ObswEventKind {
  commandAck('ACK'),
  commandNack('NACK'),
  autoTransition('AUTO'),
  fault('FAULT');

  const ObswEventKind(this.label);
  final String label;
}

/// One timestamped OBSW command/mode/guard/fault log entry (`L03 s27–s28`).
final class ObswEventEntry {
  const ObswEventEntry({
    required this.tSeconds,
    required this.timestampUtc,
    required this.mode,
    required this.commandId,
    required this.kind,
    required this.reason,
    required this.inhibitedLoads,
  });

  final double tSeconds;
  final DateTime timestampUtc;
  final ObswMode mode;
  final String commandId;
  final ObswEventKind kind;
  final String reason;
  final List<String> inhibitedLoads;
}

/// Appendable pure-Dart OBSW event & command log.
final class ObswEventLog {
  final List<ObswEventEntry> _entries = <ObswEventEntry>[];

  List<ObswEventEntry> get entries => List<ObswEventEntry>.unmodifiable(_entries);

  void record(ObswEventEntry entry) => _entries.add(entry);

  void clear() => _entries.clear();
}
