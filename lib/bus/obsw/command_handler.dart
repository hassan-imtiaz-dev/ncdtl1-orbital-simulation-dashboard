import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/event_log.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/guards.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/modes.dart';

enum ObswCommandType {
  recoverNominal('CMD_RECOVER_NOMINAL'),
  enterSafe('CMD_ENTER_SAFE'),
  enableWheels('CMD_ENABLE_WHEELS'),
  disableWheels('CMD_DISABLE_WHEELS'),
  clearFaults('CMD_CLEAR_FAULTS'),
  setLoadEnabled('CMD_SET_LOAD');

  const ObswCommandType(this.defaultId);
  final String defaultId;
}

/// Telecommand sent to the virtual OBSW.
final class ObswCommand {
  const ObswCommand({
    required this.commandId,
    required this.type,
    this.targetLoadId,
    this.targetLoadEnabled,
  });

  final String commandId;
  final ObswCommandType type;
  final String? targetLoadId;
  final bool? targetLoadEnabled;
}

/// Receipt returned immediately by [ObswCommandHandler.execute].
final class ObswCommandReceipt {
  const ObswCommandReceipt({
    required this.commandId,
    required this.tSeconds,
    required this.timestampUtc,
    required this.accepted,
    required this.resultingMode,
    required this.resultingWheelsEnabled,
    required this.reason,
    required this.inhibitedLoads,
  });

  final String commandId;
  final double tSeconds;
  final DateTime timestampUtc;
  final bool accepted;
  final ObswMode resultingMode;
  final bool resultingWheelsEnabled;
  final String reason;
  final List<String> inhibitedLoads;
}

/// Pure-Dart OBSW command processor enforcing SAFE recovery & rail guards (`L03 s27–s28`).
abstract final class ObswCommandHandler {
  static ObswCommandReceipt execute({
    required ObswCommand command,
    required double tSeconds,
    required DateTime timestampUtc,
    required ObswMode currentMode,
    required double socPct,
    required bool healthGood,
    required double motorRailV,
    required bool wheelsEnabled,
    required List<BusLoadItem> loads,
    required ObswEventLog eventLog,
    double recoverySocPct = BusParameters.safeRecoverySocPct,
    double minRailV = BusParameters.wheelMotorRailMinV,
  }) {
    var nextMode = currentMode;
    var nextWheels = wheelsEnabled;
    var accepted = false;
    var reason = '';

    switch (command.type) {
      case ObswCommandType.recoverNominal:
        if (currentMode == ObswMode.nominal) {
          accepted = true;
          reason = 'Already in NOMINAL mode';
        } else if (!healthGood) {
          accepted = false;
          reason = 'Recovery rejected: health flags fault active';
        } else if (socPct < recoverySocPct) {
          accepted = false;
          reason =
              'Recovery rejected: SOC ${socPct.toStringAsFixed(2)}% < ${recoverySocPct.toStringAsFixed(0)}% threshold';
        } else {
          accepted = true;
          nextMode = ObswMode.nominal;
          reason =
              'Recovered to NOMINAL (SOC ${socPct.toStringAsFixed(2)}% >= ${recoverySocPct.toStringAsFixed(0)}%, healthy)';
        }

      case ObswCommandType.enterSafe:
        accepted = true;
        nextMode = ObswMode.safe;
        nextWheels = false;
        reason = 'Ground command entered SAFE mode; nonessential loads inhibited';

      case ObswCommandType.enableWheels:
        final guard = ObswGuards.checkWheelEnable(
          motorRailV: motorRailV,
          mode: currentMode,
          healthGood: healthGood,
          minRailV: minRailV,
        );
        if (guard.permitted) {
          accepted = true;
          nextWheels = true;
          reason =
              'Reaction wheels enabled (motor rail ${motorRailV.toStringAsFixed(2)} V >= ${minRailV.toStringAsFixed(1)} V)';
        } else {
          accepted = false;
          nextWheels = false;
          reason = 'Wheel enable NACK: ${guard.reason}';
        }

      case ObswCommandType.disableWheels:
        accepted = true;
        nextWheels = false;
        reason = 'Reaction wheels disabled by command';

      case ObswCommandType.clearFaults:
        accepted = true;
        reason = 'OBSW fault latches cleared by command';

      case ObswCommandType.setLoadEnabled:
        final id = command.targetLoadId;
        final enable = command.targetLoadEnabled;
        if (id == null || enable == null) {
          accepted = false;
          reason = 'Invalid setLoadEnabled arguments';
        } else {
          final idx = loads.indexWhere((l) => l.id == id);
          if (idx < 0) {
            accepted = false;
            reason = 'Unknown load ID: $id';
          } else if (nextMode == ObswMode.safe &&
              enable &&
              !loads[idx].essential) {
            accepted = false;
            reason = 'Nonessential load $id inhibited in SAFE mode';
          } else {
            loads[idx] = loads[idx].copyWith(enabled: enable);
            accepted = true;
            reason = 'Load $id set enabled=$enable';
          }
        }
    }

    final inhibited = loads
        .where((l) => l.enabled && nextMode == ObswMode.safe && !l.essential)
        .map((l) => l.id)
        .toList(growable: false);

    eventLog.record(
      ObswEventEntry(
        tSeconds: tSeconds,
        timestampUtc: timestampUtc,
        mode: nextMode,
        commandId: command.commandId,
        kind: accepted ? ObswEventKind.commandAck : ObswEventKind.commandNack,
        reason: reason,
        inhibitedLoads: inhibited,
      ),
    );

    return ObswCommandReceipt(
      commandId: command.commandId,
      tSeconds: tSeconds,
      timestampUtc: timestampUtc,
      accepted: accepted,
      resultingMode: nextMode,
      resultingWheelsEnabled: nextWheels,
      reason: reason,
      inhibitedLoads: inhibited,
    );
  }
}
