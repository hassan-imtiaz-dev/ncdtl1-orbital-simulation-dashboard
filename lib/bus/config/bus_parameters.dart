/// Provenance tag required on every Task 03 parameter (`TASK03_BRIEF` §0 & §3).
enum ParameterTag {
  v('V', 'Verified reference'),
  a('A', 'Assumption'),
  d('D', 'Derived'),
  tbd('TBD', 'To be determined / unknown');

  const ParameterTag(this.code, this.label);
  final String code;
  final String label;
}

/// One documented parameter entry surfaced in code, UI, and `docs/parameters.md`.
final class BusParameterSpec {
  const BusParameterSpec({
    required this.id,
    required this.group,
    required this.name,
    required this.value,
    required this.displayValue,
    required this.unit,
    required this.tag,
    required this.slideRef,
    this.qualifier,
    this.notes = '',
  });

  final String id;
  final String group;
  final String name;
  final Object? value; // Unknown values stay null; never use 0 for unknown.
  final String displayValue;
  final String unit;
  final ParameterTag tag;
  final String slideRef;
  final String? qualifier;
  final String notes;

  bool get isUnknown => value == null || tag == ParameterTag.tbd;
}

/// Centralized Task 03 Bus Simulator constants & provenance catalog (`L03 s01–s33`).
///
/// Every physical constant uses SI units internally (except battery energy in Wh
/// matching L03 equations and UI temperatures in both K and degC). Unknown
/// parameters are explicitly `null` and tagged `TBD`.
abstract final class BusParameters {
  // ---------------------------------------------------------------------------
  // Cadence & Sub-stepping (L03 s29)
  // ---------------------------------------------------------------------------
  static const double outputStepSeconds = 1.0; // [s] (A)
  static const double defaultAttitudeSubStepSeconds = 0.1; // [s] (A)
  static const double secondsPerHour = 3600.0; // [s/h] (V)
  static const double kelvinOffset = 273.15; // [K] (V)

  // ---------------------------------------------------------------------------
  // Solar Array & EPS (L03 s8–s11)
  // ---------------------------------------------------------------------------
  static const List<String> solarFaceLabels = <String>['+X', '-X', '+Y', '-Y'];
  static const int cellsPerFace = 2; // [cells] (A, L03 s8)
  static const double cellPowerBolW = 1.23; // [W] (V, reference, L03 s8)
  static const double solarDeratingKi = 1.0; // [-] (A, L03 s10)
  static const double epsConversionEfficiency = 0.90; // [-] (A, L03 s8)
  static const double solarConstantWm2 = 1361.0; // [W/m^2] (V, L03 s8)

  // ---------------------------------------------------------------------------
  // Battery & Load (L03 s12–s15, s27–s28)
  // ---------------------------------------------------------------------------
  static const double batteryCapacityWh = 22.5; // [Wh] (A, provisional, L03 s13)
  static const double batteryAlternativeCapacityWh = 28.8; // [Wh] (TBD variant)
  static const double batteryInitialEnergyWh = 18.0; // [Wh] (A, L03 s13)
  static const double batteryInitialSocPct = 80.0; // [%] (D, 18/22.5*100)
  static const double batteryChargeEfficiency = 0.90; // [-] (A, L03 s13)
  static const double batteryDischargeEfficiency = 0.90; // [-] (A, L03 s13)
  static const double conservationResidualToleranceRatio = 0.01; // 1% (L03 s15)

  static const double nominalTotalLoadW = 1.83; // [W] (A, scenario, L03 s12)
  static const double obcC05SupplyV = 3.3; // [V] (V, L03 s27)
  static const double obcC05NominalPowerW = 0.40; // [W] (V, L03 s27)
  static const double nonessentialScenarioLoadW = 1.43; // [W] (D, 1.83 - 0.40, A split)
  static const bool includeActuatorPowerInLoadDefault = false; // (A, log actuator W separately)
  static const bool scenario01StartAtNadirDefault = true; // (A, L03 s26)

  // ---------------------------------------------------------------------------
  // Virtual OBSW & Rails (L03 s15, s24, s28)
  // ---------------------------------------------------------------------------
  static const double safeEntrySocPct = 20.0; // [%] (4.50 Wh at 22.5 Wh, A)
  static const double safeEntryEnergyWh = 4.50; // [Wh] (D, L03 s15/s28)
  static const double safeRecoverySocPct = 30.0; // [%] (6.75 Wh at 22.5 Wh, A)
  static const double safeRecoveryEnergyWh = 6.75; // [Wh] (D, L03 s28)

  static const double wheelMotorRailMinV = 6.4; // [V] (V, L03 s24)
  static const double wheelMotorRailMaxV = 16.8; // [V] (V, L03 s24)
  static const double defaultWheelMotorRailV = 7.2; // [V] (A, 2S battery bus, L03 s13)
  static const double? defaultPointingFaultThresholdDeg = null; // [deg] (TBD, L03 s28)

  // ---------------------------------------------------------------------------
  // Two-Node Thermal Model (L03 s17–s19)
  // ---------------------------------------------------------------------------
  static const double initialStructureTempK = 293.15; // [K] (20.0 degC, A, L03 s19)
  static const double initialBatteryTempK = 293.15; // [K] (20.0 degC, A, L03 s19)
  static const double structureHeatCapacityJK = 100.0; // [J/K] (A, L03 s19)
  static const double batteryHeatCapacityJK = 80.0; // [J/K] (A, L03 s19)
  static const double thermalConductanceWK = 0.10; // [W/K] (A, L03 s19)
  static const double structureAbsorptivityAlpha = 0.60; // [-] (A, L03 s19)
  static const double structureEmissivityEpsilon = 0.80; // [-] (A, L03 s19)
  static const double structureAbsorbingAreaM2 = 0.01; // [m^2] (A, L03 s19)
  static const double structureRadiatingAreaM2 = 0.01; // [m^2] (A, L03 s19)
  static const double deepSpaceTempK = 3.0; // [K] (A, L03 s19)
  static const double structureInternalHeatW = 0.80; // [W] (A, L03 s19)
  static const double batteryInternalHeatW = 0.20; // [W] (A, L03 s19)
  static const double stefanBoltzmannSigma = 5.670374419e-8; // [W/(m^2 K^4)] (V, L03 s17)
  static const bool albedoEnabledDefault = false; // (A, L03 s19)
  static const bool earthIrEnabledDefault = false; // (A, L03 s19)
  static const String defaultThermalNormalLabel = '+X'; // (A, L03 s19)

  // Temperature limits (L03 s19)
  static const double epsC02MinDegC = -20.0; // [degC] (V, course ref)
  static const double epsC02MaxDegC = 70.0; // [degC] (V, course ref)
  static const double solarC04MinDegC = -40.0; // [degC] (V)
  static const double solarC04MaxDegC = 80.0; // [degC] (V)
  static const double obcC05MinDegC = -25.0; // [degC] (V)
  static const double obcC05MaxDegC = 65.0; // [degC] (V)
  static const double? batteryTempMinDegC = null; // [degC] (TBD, never guess)
  static const double? batteryTempMaxDegC = null; // [degC] (TBD, never guess)
  static const double? adcsTempMinDegC = null; // [degC] (TBD, never guess)
  static const double? adcsTempMaxDegC = null; // [degC] (TBD, never guess)

  // ---------------------------------------------------------------------------
  // Attitude, Inertia, Sensors, Actuators & Control (L03 s6–s7, s22–s26)
  // ---------------------------------------------------------------------------
  static const List<double> initialQuaternion = <double>[1.0, 0.0, 0.0, 0.0]; // [w,x,y,z] (A)
  static const List<double> initialAngularRateRadS = <double>[0.0, 0.0, 0.0]; // [rad/s] (A)
  static const double testCubeMassKg = 1.2; // [kg] (A, test)
  static const double testCubeSideM = 0.10; // [m] (V)
  static const double defaultInertiaDiagKgM2 = 0.002; // [kg*m^2] (A, test, L03 s22)
  static const List<double> cameraBoresightBody = <double>[0.0, 0.0, -1.0]; // [-] (V, L03 s6)

  static const double gyroDefaultBiasRadS = 0.001; // [rad/s] (A, L03 s23)
  static const double gyroDefaultSigmaRadS = 0.0001; // [rad/s] (A, L03 s23)
  static const double testMagneticFieldTesla = 40.0e-6; // [T] (40 uT test vector, L03 s23/s25)
  static const double dipoleEquatorialB0Tesla = 3.12e-5; // [T] (A, Earth dipole ref)

  static const double wheelMaxMomentumNms = 0.00177; // [N*m*s] (V, 1.77 mN*m*s, L03 s24)
  static const double wheelTorqueCapNm = 0.00023; // [N*m] (A, pilot, L03 s24)
  static const double wheelPowerAt2000RpmW = 0.18; // [W] (V, L03 s24)

  static const double rodMaxDipoleAm2 = 0.20; // [A*m^2] (V, L03 s25)
  static const double rodResistanceOhm = 51.0; // [ohm] (V, L03 s25)
  static const double rodMaxVoltageV = 5.0; // [V] (V, L03 s25)
  static const double rodMaxCurrentA = rodMaxVoltageV / rodResistanceOhm; // 0.09804 A (D)
  static const double rodMaxPowerW =
      (rodMaxVoltageV * rodMaxVoltageV) / rodResistanceOhm; // 0.4902 W (D)

  static const double pdKpNmPerRad = 0.0001; // [N*m/rad] (A, D06-A, L03 s26)
  static const double pdKdNmsPerRad = 0.0008; // [N*m*s/rad] (A, D06-A, L03 s26)

  // ---------------------------------------------------------------------------
  // Scenarios & Fault Defaults
  // ---------------------------------------------------------------------------
  static const int defaultSeed = 20261216; // (A, deterministic pinned seed)
  static const double scenario04ThermalSpikeW = 2.0; // [W] (+2 W for 600 s, proposed)
  static const double scenario04ThermalDurationS = 600.0; // [s]

  /// Complete Section 3 parameter registry for UI table & `docs/parameters.md`.
  static const List<BusParameterSpec> catalog = <BusParameterSpec>[
    BusParameterSpec(
      id: 'SOL-01',
      group: 'Solar',
      name: 'PV Faces (outward unit normals)',
      value: '+X, -X, +Y, -Y (4 faces)',
      displayValue: '4: +X, -X, +Y, -Y',
      unit: 'unit vectors',
      tag: ParameterTag.a,
      slideRef: 'L03 s8',
      notes: 'Four 1U side panels; -Z camera & +Z antenna faces carry no PV cells.',
    ),
    BusParameterSpec(
      id: 'SOL-02',
      group: 'Solar',
      name: 'Cells per face (N)',
      value: cellsPerFace,
      displayValue: '2',
      unit: 'cells/face',
      tag: ParameterTag.a,
      slideRef: 'L03 s8',
    ),
    BusParameterSpec(
      id: 'SOL-03',
      group: 'Solar',
      name: 'Cell peak power BOL (P_cell)',
      value: cellPowerBolW,
      displayValue: '1.23',
      unit: 'W',
      tag: ParameterTag.v,
      qualifier: 'reference',
      slideRef: 'L03 s8',
      notes: 'Matches C04 ISISPACE 1U solar panel BOL cell rating.',
    ),
    BusParameterSpec(
      id: 'SOL-04',
      group: 'Solar',
      name: 'Incidence/degradation factor (k_i)',
      value: solarDeratingKi,
      displayValue: '1',
      unit: '-',
      tag: ParameterTag.a,
      slideRef: 'L03 s10',
    ),
    BusParameterSpec(
      id: 'SOL-05',
      group: 'Solar',
      name: 'EPS conversion efficiency (eta_s)',
      value: epsConversionEfficiency,
      displayValue: '0.90',
      unit: '-',
      tag: ParameterTag.a,
      slideRef: 'L03 s8',
    ),
    BusParameterSpec(
      id: 'SOL-06',
      group: 'Solar',
      name: 'Solar constant (S)',
      value: solarConstantWm2,
      displayValue: '1361',
      unit: 'W/m^2',
      tag: ParameterTag.v,
      slideRef: 'L03 s8',
    ),
    BusParameterSpec(
      id: 'BAT-01',
      group: 'Battery',
      name: 'Capacity (C)',
      value: batteryCapacityWh,
      displayValue: '22.5 (28.8 unresolved)',
      unit: 'Wh',
      tag: ParameterTag.a,
      qualifier: 'provisional',
      slideRef: 'L03 s13',
      notes: '28.8 Wh C03 alternative remains unresolved (see Task 02 ISS-03).',
    ),
    BusParameterSpec(
      id: 'BAT-02',
      group: 'Battery',
      name: 'Initial energy / SOC',
      value: batteryInitialEnergyWh,
      displayValue: '18.0 Wh / 80 %',
      unit: 'Wh / %',
      tag: ParameterTag.a,
      slideRef: 'L03 s13',
    ),
    BusParameterSpec(
      id: 'BAT-03',
      group: 'Battery',
      name: 'Charge / discharge efficiency (eta_c, eta_d)',
      value: '0.90, 0.90',
      displayValue: '0.90, 0.90',
      unit: '-',
      tag: ParameterTag.a,
      slideRef: 'L03 s13',
    ),
    BusParameterSpec(
      id: 'LOD-01',
      group: 'Load',
      name: 'Nominal total load',
      value: nominalTotalLoadW,
      displayValue: '1.83',
      unit: 'W',
      tag: ParameterTag.a,
      qualifier: 'scenario',
      slideRef: 'L03 s12',
      notes: '0.40 W essential C05 OBC (V) + 1.43 W nonessential scenario budget (A).',
    ),
    BusParameterSpec(
      id: 'LOD-02',
      group: 'Load',
      name: 'Include actuator power in bus load',
      value: includeActuatorPowerInLoadDefault,
      displayValue: 'false (OFF; wheels/rods logged separately)',
      unit: 'bool',
      tag: ParameterTag.a,
      slideRef: 'L03 s12, s24',
      notes: 'Optional toggle in Bus Simulator; scenario fixtures keep 1.83 W.',
    ),
    BusParameterSpec(
      id: 'FSW-01',
      group: 'OBSW',
      name: 'SAFE mode entry threshold',
      value: safeEntrySocPct,
      displayValue: 'SOC <= 20 % (4.50 Wh)',
      unit: '% / Wh',
      tag: ParameterTag.a,
      slideRef: 'L03 s15, s28',
    ),
    BusParameterSpec(
      id: 'FSW-02',
      group: 'OBSW',
      name: 'SAFE recovery criteria',
      value: safeRecoverySocPct,
      displayValue: 'SOC >= 30 % (6.75 Wh), healthy, command',
      unit: '% / Wh',
      tag: ParameterTag.a,
      slideRef: 'L03 s28',
    ),
    BusParameterSpec(
      id: 'FSW-03',
      group: 'OBSW',
      name: 'Pointing-fault threshold',
      value: defaultPointingFaultThresholdDeg,
      displayValue: 'null (TBD)',
      unit: 'deg',
      tag: ParameterTag.tbd,
      slideRef: 'L03 s28',
      notes: 'D06-A unavailable; configurable in fault injection panel without guessing a default.',
    ),
    BusParameterSpec(
      id: 'RAL-01',
      group: 'Rails',
      name: 'Wheel motor rail & digital rail specs',
      value: '6.4..16.8 V motor; 3.3 V digital',
      displayValue: '6.4–16.8 V; 3.3 V',
      unit: 'V',
      tag: ParameterTag.v,
      slideRef: 'L03 s24',
    ),
    BusParameterSpec(
      id: 'RAL-02',
      group: 'Rails',
      name: 'Nominal motor rail supply',
      value: defaultWheelMotorRailV,
      displayValue: '7.2',
      unit: 'V',
      tag: ParameterTag.a,
      slideRef: 'L03 s13, s24',
      notes: 'Illustrative 2S battery bus voltage; ICEPS2 rail adaptation remains OPEN (ISS-02).',
    ),
    BusParameterSpec(
      id: 'THM-01',
      group: 'Thermal',
      name: 'Initial temperatures (Ts = Tb)',
      value: initialStructureTempK,
      displayValue: '293.15 (20.00 degC)',
      unit: 'K',
      tag: ParameterTag.a,
      slideRef: 'L03 s19',
    ),
    BusParameterSpec(
      id: 'THM-02',
      group: 'Thermal',
      name: 'Heat capacities (Cs, Cb)',
      value: '100 J/K, 80 J/K',
      displayValue: '100, 80',
      unit: 'J/K',
      tag: ParameterTag.a,
      slideRef: 'L03 s19',
    ),
    BusParameterSpec(
      id: 'THM-03',
      group: 'Thermal',
      name: 'Structure-battery conductance (G)',
      value: thermalConductanceWK,
      displayValue: '0.10',
      unit: 'W/K',
      tag: ParameterTag.a,
      slideRef: 'L03 s19',
    ),
    BusParameterSpec(
      id: 'THM-04',
      group: 'Thermal',
      name: 'Absorptivity / emissivity (alpha, epsilon)',
      value: '0.60, 0.80',
      displayValue: '0.60, 0.80',
      unit: '-',
      tag: ParameterTag.a,
      slideRef: 'L03 s19',
    ),
    BusParameterSpec(
      id: 'THM-05',
      group: 'Thermal',
      name: 'Effective non-PV absorbing / radiating area',
      value: structureAbsorbingAreaM2,
      displayValue: '0.01 / 0.01 (+X default normal)',
      unit: 'm^2',
      tag: ParameterTag.a,
      slideRef: 'L03 s19',
      notes: 'Absorbing face normal selectable in UI; open item for instructor.',
    ),
    BusParameterSpec(
      id: 'THM-06',
      group: 'Thermal',
      name: 'Deep space sink temperature (T_space)',
      value: deepSpaceTempK,
      displayValue: '3',
      unit: 'K',
      tag: ParameterTag.a,
      slideRef: 'L03 s19',
    ),
    BusParameterSpec(
      id: 'THM-07',
      group: 'Thermal',
      name: 'Internal heat dissipation (structure / battery)',
      value: '0.8 W / 0.2 W',
      displayValue: '0.8, 0.2',
      unit: 'W',
      tag: ParameterTag.a,
      slideRef: 'L03 s19',
    ),
    BusParameterSpec(
      id: 'THM-08',
      group: 'Thermal',
      name: 'Stefan-Boltzmann constant (sigma)',
      value: stefanBoltzmannSigma,
      displayValue: '5.670374419e-8',
      unit: 'W/(m^2 K^4)',
      tag: ParameterTag.v,
      slideRef: 'L03 s17',
    ),
    BusParameterSpec(
      id: 'THM-09',
      group: 'Thermal',
      name: 'Albedo & Earth IR heating',
      value: false,
      displayValue: 'disabled in starter run',
      unit: '-',
      tag: ParameterTag.a,
      slideRef: 'L03 s19',
    ),
    BusParameterSpec(
      id: 'LIM-01',
      group: 'Limits',
      name: 'C02 EPS temperature limits',
      value: '[-20, +70]',
      displayValue: '-20 to +70',
      unit: 'degC',
      tag: ParameterTag.v,
      qualifier: 'course reference',
      slideRef: 'L03 s19',
    ),
    BusParameterSpec(
      id: 'LIM-02',
      group: 'Limits',
      name: 'C04 Solar panels temperature limits',
      value: '[-40, +80]',
      displayValue: '-40 to +80',
      unit: 'degC',
      tag: ParameterTag.v,
      slideRef: 'L03 s19',
    ),
    BusParameterSpec(
      id: 'LIM-03',
      group: 'Limits',
      name: 'C05 Computer temperature limits',
      value: '[-25, +65]',
      displayValue: '-25 to +65',
      unit: 'degC',
      tag: ParameterTag.v,
      slideRef: 'L03 s19',
    ),
    BusParameterSpec(
      id: 'LIM-04',
      group: 'Limits',
      name: 'Battery & ADCS temperature limits',
      value: null,
      displayValue: 'null (TBD)',
      unit: 'degC',
      tag: ParameterTag.tbd,
      slideRef: 'L03 s19',
      notes: 'Unknown in L03 & D05 unavailable; never guessed and never flagged as pass.',
    ),
    BusParameterSpec(
      id: 'ADC-01',
      group: 'Attitude',
      name: 'Initial attitude & rate (q0, omega0)',
      value: '[1,0,0,0], [0,0,0]',
      displayValue: '[1,0,0,0], 0',
      unit: '- / rad/s',
      tag: ParameterTag.a,
      slideRef: 'L03 s7',
    ),
    BusParameterSpec(
      id: 'ADC-02',
      group: 'Attitude',
      name: 'Inertia tensor (J)',
      value: defaultInertiaDiagKgM2,
      displayValue: '0.002 I (1.2 kg cube, a=0.10 m)',
      unit: 'kg*m^2',
      tag: ParameterTag.a,
      qualifier: 'test',
      slideRef: 'L03 s22',
      notes: 'Task 02 mass properties incomplete (C08 null), so 0.002 I is an explicit test value.',
    ),
    BusParameterSpec(
      id: 'ADC-03',
      group: 'Attitude',
      name: 'Camera boresight (body frame)',
      value: cameraBoresightBody,
      displayValue: '[0, 0, -1]',
      unit: 'unit vector',
      tag: ParameterTag.v,
      slideRef: 'L03 s6',
    ),
    BusParameterSpec(
      id: 'ADC-04',
      group: 'Attitude',
      name: 'Nominal orbit initial attitude (Scenario 01)',
      value: scenario01StartAtNadirDefault,
      displayValue: 'Nadir-aligned at t0 (identity acquisition toggle)',
      unit: 'mode',
      tag: ParameterTag.a,
      slideRef: 'L03 s26',
      notes: 'Fixed-target PD tests always keep q0=[1,0,0,0].',
    ),
    BusParameterSpec(
      id: 'SEN-01',
      group: 'Sensors',
      name: 'Gyro bias / white noise sigma',
      value: '0.001 / 0.0001 (0 in dynamics tests)',
      displayValue: '0.001 / 0.0001',
      unit: 'rad/s',
      tag: ParameterTag.a,
      slideRef: 'L03 s23',
    ),
    BusParameterSpec(
      id: 'SEN-02',
      group: 'Sensors',
      name: 'Orbit magnetic field model (B_ECI)',
      value: dipoleEquatorialB0Tesla,
      displayValue: 'Simple Earth dipole B0=31.2 uT (40 uT in ADC-003)',
      unit: 'T',
      tag: ParameterTag.a,
      slideRef: 'L03 s23, s25',
      notes: 'Slides specify only the 40 uT test input; dipole used for orbit runs.',
    ),
    BusParameterSpec(
      id: 'WHL-01',
      group: 'Wheels',
      name: 'Max momentum storage (h_max)',
      value: wheelMaxMomentumNms,
      displayValue: '0.00177',
      unit: 'N*m*s',
      tag: ParameterTag.v,
      slideRef: 'L03 s24',
    ),
    BusParameterSpec(
      id: 'WHL-02',
      group: 'Wheels',
      name: 'Reaction wheel torque cap (u_max)',
      value: wheelTorqueCapNm,
      displayValue: '0.00023',
      unit: 'N*m',
      tag: ParameterTag.a,
      qualifier: 'pilot',
      slideRef: 'L03 s24',
    ),
    BusParameterSpec(
      id: 'WHL-03',
      group: 'Wheels',
      name: 'Reaction wheel power @ 2000 rpm',
      value: wheelPowerAt2000RpmW,
      displayValue: '0.18',
      unit: 'W',
      tag: ParameterTag.v,
      slideRef: 'L03 s24',
    ),
    BusParameterSpec(
      id: 'ROD-01',
      group: 'Rods',
      name: 'Magnetorquer dipole / resistance / max voltage',
      value: '0.20 A*m^2 / 51 ohm / 5 V',
      displayValue: '0.20 / 51 / 5',
      unit: 'A*m^2 / ohm / V',
      tag: ParameterTag.v,
      slideRef: 'L03 s25',
    ),
    BusParameterSpec(
      id: 'CTL-01',
      group: 'Control',
      name: 'PD gains (Kp, Kd)',
      value: '0.0001 N*m/rad, 0.0008 N*m*s/rad',
      displayValue: '1e-4, 8e-4',
      unit: 'N*m/rad, N*m*s/rad',
      tag: ParameterTag.a,
      qualifier: 'D06-A',
      slideRef: 'L03 s26',
    ),
    BusParameterSpec(
      id: 'OBC-01',
      group: 'OBC',
      name: 'C05 iOBC supply voltage / average power',
      value: '3.3 V / 0.4 W',
      displayValue: '3.3 / 0.4',
      unit: 'V / W',
      tag: ParameterTag.v,
      slideRef: 'L03 s27',
    ),
  ];
}
