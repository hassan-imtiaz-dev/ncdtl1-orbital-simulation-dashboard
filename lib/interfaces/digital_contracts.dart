/// Exception raised when a DIF contract definition or payload fails validation.
final class ContractValidationException implements Exception {
  const ContractValidationException(this.message);

  final String message;

  @override
  String toString() => 'ContractValidationException: $message';
}

/// Signal definition inside a digital interface data contract (L02 s22).
final class InterfaceSignal {
  const InterfaceSignal({
    required this.name,
    required this.unit,
    required this.frame,
    required this.cadence,
    required this.validRange,
    this.minNumeric,
    this.maxNumeric,
  });

  final String name;
  final String unit;
  final String frame;
  final String cadence;
  final String validRange;
  final double? minNumeric;
  final double? maxNumeric;
}

/// Digital Interface Data Contract (DIF-01..08), flagged PROVISIONAL - replace with D07.
final class DigitalContract {
  const DigitalContract({
    required this.id,
    required this.name,
    required this.producer,
    required this.consumer,
    required this.status,
    required this.signals,
    required this.notes,
  });

  final String id;
  final String name;
  final String producer;
  final String consumer;
  final String status;
  final List<InterfaceSignal> signals;
  final String notes;
}

/// Schema and runtime payload validator for DIF-01..08 contracts.
abstract final class DigitalContractValidator {
  static const String provisionalStatusLabel = 'PROVISIONAL - replace with D07';

  /// Validates that [contract] defines id, producer, consumer, non-empty
  /// status, and that every signal has non-empty `unit`, `frame`, `cadence`,
  /// and `validRange`. Throws [ContractValidationException] on any gap.
  static void validateContract(DigitalContract contract) {
    if (contract.id.trim().isEmpty) {
      throw const ContractValidationException('Contract id must be non-empty.');
    }
    if (contract.producer.trim().isEmpty || contract.consumer.trim().isEmpty) {
      throw ContractValidationException(
        '${contract.id}: producer and consumer must be non-empty.',
      );
    }
    if (contract.status.trim().isEmpty) {
      throw ContractValidationException(
        '${contract.id}: status must be non-empty.',
      );
    }
    if (contract.signals.isEmpty) {
      throw ContractValidationException(
        '${contract.id}: must declare at least one signal.',
      );
    }

    for (final sig in contract.signals) {
      if (sig.name.trim().isEmpty) {
        throw ContractValidationException(
          '${contract.id}: signal name must be non-empty.',
        );
      }
      if (sig.unit.trim().isEmpty) {
        throw ContractValidationException(
          '${contract.id}.${sig.name}: missing unit.',
        );
      }
      if (sig.frame.trim().isEmpty) {
        throw ContractValidationException(
          '${contract.id}.${sig.name}: missing reference frame.',
        );
      }
      if (sig.cadence.trim().isEmpty) {
        throw ContractValidationException(
          '${contract.id}.${sig.name}: missing cadence.',
        );
      }
      if (sig.validRange.trim().isEmpty) {
        throw ContractValidationException(
          '${contract.id}.${sig.name}: missing valid range.',
        );
      }
    }
  }

  /// Validates a runtime message payload against [contract] before consuming it.
  static void validatePayload(
    DigitalContract contract,
    Map<String, Object?> payload, {
    String? declaredFrame,
    String? declaredUnit,
  }) {
    validateContract(contract);

    for (final sig in contract.signals) {
      if (!payload.containsKey(sig.name)) {
        throw ContractValidationException(
          '${contract.id}: missing required signal "${sig.name}".',
        );
      }
      final val = payload[sig.name];
      if (val == null) {
        throw ContractValidationException(
          '${contract.id}.${sig.name}: payload value is null.',
        );
      }
      if (val is num) {
        if (!val.isFinite) {
          throw ContractValidationException(
            '${contract.id}.${sig.name}: value must be finite.',
          );
        }
        if (sig.minNumeric != null && val < sig.minNumeric!) {
          throw ContractValidationException(
            '${contract.id}.${sig.name}: value $val < min ${sig.minNumeric} ${sig.unit}.',
          );
        }
        if (sig.maxNumeric != null && val > sig.maxNumeric!) {
          throw ContractValidationException(
            '${contract.id}.${sig.name}: value $val > max ${sig.maxNumeric} ${sig.unit}.',
          );
        }
      }
    }

    if (declaredFrame != null &&
        !contract.signals.any((s) => s.frame == declaredFrame)) {
      throw ContractValidationException(
        '${contract.id}: frame "$declaredFrame" does not match contract.',
      );
    }
    if (declaredUnit != null &&
        !contract.signals.any((s) => s.unit == declaredUnit)) {
      throw ContractValidationException(
        '${contract.id}: unit "$declaredUnit" does not match contract.',
      );
    }
  }
}

/// Provisional DIF-01..08 catalog (L02 s22, pending D07).
abstract final class DigitalContractCatalog {
  static const List<DigitalContract> contracts = <DigitalContract>[
    DigitalContract(
      id: 'DIF-01',
      name: 'Orbit State',
      producer: 'T01 Orbit Propagator / GNSS (OBC)',
      consumer: 'ADCS, Payload, Ground / UI',
      status: DigitalContractValidator.provisionalStatusLabel,
      notes: 'Carries explicit frame tag (TEME or ITRS) and UTC timestamp.',
      signals: <InterfaceSignal>[
        InterfaceSignal(
          name: 'time_utc',
          unit: 's (ISO-8601 UTC)',
          frame: 'UTC',
          cadence: '1 Hz',
          validRange: '>= 2026-11-23T00:00:00Z',
        ),
        InterfaceSignal(
          name: 'position_m',
          unit: 'm',
          frame: 'TEME / ITRS',
          cadence: '1 Hz',
          validRange: '[6.4e6, 7.2e6] norm',
          minNumeric: 6.4e6,
          maxNumeric: 7.2e6,
        ),
        InterfaceSignal(
          name: 'velocity_mps',
          unit: 'm/s',
          frame: 'TEME / ITRS',
          cadence: '1 Hz',
          validRange: '[6500, 8200] norm',
          minNumeric: 6500.0,
          maxNumeric: 8200.0,
        ),
        InterfaceSignal(
          name: 'frame_tag',
          unit: 'enum',
          frame: 'TEME | ITRS | GCRS',
          cadence: '1 Hz',
          validRange: 'TEME, ITRS, GCRS',
        ),
      ],
    ),
    DigitalContract(
      id: 'DIF-02',
      name: 'Environment State',
      producer: 'T01 Environment / Sun & Ground Engine',
      consumer: 'EPS, Thermal, ADCS, Payload',
      status: DigitalContractValidator.provisionalStatusLabel,
      notes: 'Sun direction, cylindrical eclipse flag, and IST-GS-01 visibility.',
      signals: <InterfaceSignal>[
        InterfaceSignal(
          name: 'sun_unit_vec',
          unit: 'dimensionless',
          frame: 'TEME',
          cadence: '1 Hz',
          validRange: '[-1.0, 1.0] per axis',
          minNumeric: -1.0,
          maxNumeric: 1.0,
        ),
        InterfaceSignal(
          name: 'is_sunlit',
          unit: 'bool',
          frame: 'Earth-Shadow',
          cadence: '1 Hz',
          validRange: 'true | false',
        ),
        InterfaceSignal(
          name: 'ist_visible',
          unit: 'bool',
          frame: 'Topocentric ENU (IST-GS-01)',
          cadence: '1 Hz',
          validRange: 'true | false (el >= 10 deg)',
        ),
      ],
    ),
    DigitalContract(
      id: 'DIF-03',
      name: 'EPS State',
      producer: 'C02 ICEPS2 / C03 Battery',
      consumer: 'OBC, Thermal, UI Telemetry',
      status: DigitalContractValidator.provisionalStatusLabel,
      notes: 'Bus voltage, solar power generation, load power, battery SoC.',
      signals: <InterfaceSignal>[
        InterfaceSignal(
          name: 'bus_voltage_v',
          unit: 'V',
          frame: 'EPS-Bus',
          cadence: '1 Hz',
          validRange: '[3.0, 8.6] V',
          minNumeric: 3.0,
          maxNumeric: 8.6,
        ),
        InterfaceSignal(
          name: 'net_power_w',
          unit: 'W',
          frame: 'EPS-Bus',
          cadence: '1 Hz',
          validRange: '[-20.0, 20.0] W',
          minNumeric: -20.0,
          maxNumeric: 20.0,
        ),
        InterfaceSignal(
          name: 'battery_energy_wh',
          unit: 'Wh',
          frame: 'Battery-2S',
          cadence: '0.2 Hz',
          validRange: '[0.0, 28.8] Wh',
          minNumeric: 0.0,
          maxNumeric: 28.8,
        ),
      ],
    ),
    DigitalContract(
      id: 'DIF-04',
      name: 'ADCS State',
      producer: 'C08 CubeADCS Core / C06 / C07',
      consumer: 'OBC, Payload, UI',
      status: DigitalContractValidator.provisionalStatusLabel,
      notes: 'Attitude quaternion, body rates, and wheel momentum.',
      signals: <InterfaceSignal>[
        InterfaceSignal(
          name: 'attitude_err_deg',
          unit: 'deg',
          frame: 'Body-to-LVLH',
          cadence: '1 Hz',
          validRange: '[0.0, 180.0] deg',
          minNumeric: 0.0,
          maxNumeric: 180.0,
        ),
        InterfaceSignal(
          name: 'body_rate_dps',
          unit: 'deg/s',
          frame: 'Body XYZ',
          cadence: '1 Hz',
          validRange: '[-30.0, 30.0] deg/s',
          minNumeric: -30.0,
          maxNumeric: 30.0,
        ),
        InterfaceSignal(
          name: 'wheel_momentum_mnms',
          unit: 'mN.m.s',
          frame: 'Body XYZ',
          cadence: '1 Hz',
          validRange: '[-1.77, 1.77] mN.m.s',
          minNumeric: -1.77,
          maxNumeric: 1.77,
        ),
      ],
    ),
    DigitalContract(
      id: 'DIF-05',
      name: 'OBSW Commands & Telemetry',
      producer: 'C05 ISISPACE iOBC',
      consumer: 'Camera, ADCS, Radio, IST Ground',
      status: DigitalContractValidator.provisionalStatusLabel,
      notes: 'Telecommand execution, mode transitions, and housekeeping beacon.',
      signals: <InterfaceSignal>[
        InterfaceSignal(
          name: 'mode_id',
          unit: 'enum',
          frame: 'OBSW-StateMachine',
          cadence: '0.1 Hz / event',
          validRange: 'SAFE, IDLE, IMAGING, DOWNLINK',
        ),
        InterfaceSignal(
          name: 'cmd_seq',
          unit: 'count',
          frame: 'OBSW-Packet',
          cadence: 'event',
          validRange: '[0, 65535]',
          minNumeric: 0.0,
          maxNumeric: 65535.0,
        ),
        InterfaceSignal(
          name: 'queue_bytes',
          unit: 'B',
          frame: 'OBSW-Storage',
          cadence: '0.2 Hz',
          validRange: '[0, 2.0e9] B',
          minNumeric: 0.0,
          maxNumeric: 2.0e9,
        ),
      ],
    ),
    DigitalContract(
      id: 'DIF-06',
      name: 'Payload & Image Metadata',
      producer: 'C11 KissCAM V2.0',
      consumer: 'OBC Storage, C09 Radio',
      status: DigitalContractValidator.provisionalStatusLabel,
      notes: 'Image dimensions, byte size, and capture timestamp over Pakistan.',
      signals: <InterfaceSignal>[
        InterfaceSignal(
          name: 'image_bytes',
          unit: 'B',
          frame: 'Payload-Frame',
          cadence: 'per capture',
          validRange: '[1000, 10000000] B',
          minNumeric: 1000.0,
          maxNumeric: 10000000.0,
        ),
        InterfaceSignal(
          name: 'off_nadir_deg',
          unit: 'deg',
          frame: 'Body -Z Nadir',
          cadence: 'per capture',
          validRange: '[0.0, 30.0] deg',
          minNumeric: 0.0,
          maxNumeric: 30.0,
        ),
        InterfaceSignal(
          name: 'target_sun_elev_deg',
          unit: 'deg',
          frame: 'Topocentric ENU (Target)',
          cadence: 'per capture',
          validRange: '[10.0, 90.0] deg',
          minNumeric: 10.0,
          maxNumeric: 90.0,
        ),
      ],
    ),
    DigitalContract(
      id: 'DIF-07',
      name: 'Radio & Link State',
      producer: 'C09 TRXVU + C10 Antenna',
      consumer: 'OBC, IST Ground, UI RF Panel',
      status: DigitalContractValidator.provisionalStatusLabel,
      notes: 'TX power, data rate, slant range, and link margin (D05-C pending).',
      signals: <InterfaceSignal>[
        InterfaceSignal(
          name: 'tx_power_dbm',
          unit: 'dBm',
          frame: 'RF-Port',
          cadence: '1 Hz (pass)',
          validRange: '[0.0, 27.0] dBm',
          minNumeric: 0.0,
          maxNumeric: 27.0,
        ),
        InterfaceSignal(
          name: 'bitrate_bps',
          unit: 'bit/s',
          frame: 'RF-Link',
          cadence: '1 Hz (pass)',
          validRange: '[1200, 9600] bit/s',
          minNumeric: 1200.0,
          maxNumeric: 9600.0,
        ),
        InterfaceSignal(
          name: 'link_margin_db',
          unit: 'dB',
          frame: 'IST-Downlink',
          cadence: '1 Hz (pass)',
          validRange: '[-20.0, 40.0] dB',
          minNumeric: -20.0,
          maxNumeric: 40.0,
        ),
      ],
    ),
    DigitalContract(
      id: 'DIF-08',
      name: 'Dashboard Export & Configuration',
      producer: 'Simulation & Spacecraft Designer UI',
      consumer: 'CSV / JSON Exporters, Optimizer View',
      status: DigitalContractValidator.provisionalStatusLabel,
      notes: 'Schema-validated mission config, BOM, budgets, and issue register.',
      signals: <InterfaceSignal>[
        InterfaceSignal(
          name: 'sim_elapsed_s',
          unit: 's',
          frame: 'UTC-Epoch-Offset',
          cadence: '1-30 Hz UI',
          validRange: '[0.0, 2592000.0] s',
          minNumeric: 0.0,
          maxNumeric: 2592000.0,
        ),
        InterfaceSignal(
          name: 'export_format',
          unit: 'enum',
          frame: 'File-Schema',
          cadence: 'on export',
          validRange: 'CSV, JSON',
        ),
      ],
    ),
  ];
}
