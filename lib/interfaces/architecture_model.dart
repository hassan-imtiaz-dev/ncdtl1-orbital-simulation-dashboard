/// Functional block identifiers in the NCDTL-1 spacecraft architecture (L02 s11).
enum ArchitectureBlockId {
  eps,
  adcs,
  obc,
  camera,
  radioAntenna,
  structure,
  thermal,
  istGround,
}

/// Functional category of a block.
enum BlockCategory {
  spacecraftActive('Active Subsystem'),
  supporting('Supporting Subsystem'),
  externalGround('External Ground Segment');

  const BlockCategory(this.label);
  final String label;
}

/// Block definition in the interactive functional architecture diagram (L02 s11).
final class ArchitectureBlock {
  const ArchitectureBlock({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.componentIds,
    required this.physicalIcdIds,
    required this.digitalInterfaceIds,
    required this.functionalRole,
  });

  final ArchitectureBlockId id;
  final String title;
  final String subtitle;
  final BlockCategory category;
  final List<String> componentIds;
  final List<String> physicalIcdIds;
  final List<String> digitalInterfaceIds;
  final String functionalRole;
}

/// Functional arrow between two blocks (functional flow only — not wiring).
final class FunctionalLink {
  const FunctionalLink({
    required this.from,
    required this.to,
    required this.label,
    required this.bidirectional,
  });

  final ArchitectureBlockId from;
  final ArchitectureBlockId to;
  final String label;
  final bool bidirectional;
}

/// Static L02 s11 functional architecture registry.
abstract final class FunctionalArchitectureCatalog {
  static const List<ArchitectureBlock> blocks = <ArchitectureBlock>[
    ArchitectureBlock(
      id: ArchitectureBlockId.eps,
      title: 'EPS',
      subtitle: 'Solar Panels, ICEPS2, 2S Battery',
      category: BlockCategory.spacecraftActive,
      componentIds: <String>['C02', 'C03', 'C04', 'AUX'],
      physicalIcdIds: <String>['PICD-01', 'PICD-04'],
      digitalInterfaceIds: <String>['DIF-03'],
      functionalRole:
          'Harvests solar power (C04), regulates 3.3 V / 5 V + battery rail (C02/C03), and supplies spacecraft loads.',
    ),
    ArchitectureBlock(
      id: ArchitectureBlockId.adcs,
      title: 'ADCS',
      subtitle: 'Wheels, Magnetorquers, CubeADCS Core',
      category: BlockCategory.spacecraftActive,
      componentIds: <String>['C06', 'C07', 'C08'],
      physicalIcdIds: <String>['PICD-01', 'PICD-04'],
      digitalInterfaceIds: <String>['DIF-01', 'DIF-02', 'DIF-04'],
      functionalRole:
          '3-axis attitude determination and nadir pointing over Pakistan targets using orthogonal wheels and torquers.',
    ),
    ArchitectureBlock(
      id: ArchitectureBlockId.obc,
      title: 'OBC / OBSW',
      subtitle: 'ISISPACE iOBC & Flight Software',
      category: BlockCategory.spacecraftActive,
      componentIds: <String>['C05'],
      physicalIcdIds: <String>['PICD-02', 'PICD-04'],
      digitalInterfaceIds: <String>[
        'DIF-01',
        'DIF-02',
        'DIF-03',
        'DIF-04',
        'DIF-05',
        'DIF-06',
        'DIF-07',
      ],
      functionalRole:
          'Central command, scheduling, image/message queue management, and telemetry routing.',
    ),
    ArchitectureBlock(
      id: ArchitectureBlockId.camera,
      title: 'Camera',
      subtitle: 'XCAM C3D (Adopted) / KissCAM (L02)',
      category: BlockCategory.spacecraftActive,
      componentIds: <String>['C3D', 'C11'],
      physicalIcdIds: <String>['PICD-02', 'PICD-04'],
      digitalInterfaceIds: <String>['DIF-05', 'DIF-06'],
      functionalRole:
          'Adopted flight payload XCAM C3D (1280x1024, f=9.6 mm, 5.3 um, 85 g, I2C/SPI) captures Pakistan targets when imaging gates hold; C11 KissCAM retained as L02 fixture.',
    ),
    ArchitectureBlock(
      id: ArchitectureBlockId.radioAntenna,
      title: 'Radio + Antenna',
      subtitle: 'TRXVU Transceiver & VHF/UHF Antenna',
      category: BlockCategory.spacecraftActive,
      componentIds: <String>['C09', 'C10'],
      physicalIcdIds: <String>['PICD-03', 'PICD-04'],
      digitalInterfaceIds: <String>['DIF-05', 'DIF-06', 'DIF-07'],
      functionalRole:
          'Downlinks queued imagery and telemetry at 9.6 kbps (27 dBm TX, 0 dBi nominal) and receives IST commands.',
    ),
    ArchitectureBlock(
      id: ArchitectureBlockId.structure,
      title: 'Structure',
      subtitle: '1U Frame, Rails, Harness & Brackets',
      category: BlockCategory.supporting,
      componentIds: <String>['C01', 'AUX'],
      physicalIcdIds: <String>['PICD-04'],
      digitalInterfaceIds: <String>[],
      functionalRole:
          'Provides 100x100x113.5 mm mechanical housing, launch rails, board stack mounting, and harness support for all blocks.',
    ),
    ArchitectureBlock(
      id: ArchitectureBlockId.thermal,
      title: 'Thermal',
      subtitle: 'Passive Control (Week 03 Dynamic Model)',
      category: BlockCategory.supporting,
      componentIds: <String>[],
      physicalIcdIds: <String>['PICD-04'],
      digitalInterfaceIds: <String>['DIF-02'],
      functionalRole:
          'Supports all spacecraft subsystems across sunlit/eclipse thermal cycles; dedicated thermal hardware and dynamic model pending Week 03.',
    ),
    ArchitectureBlock(
      id: ArchitectureBlockId.istGround,
      title: 'IST Ground Station',
      subtitle: 'IST-GS-01 (33.52 N, 73.18 E, 10 deg mask)',
      category: BlockCategory.externalGround,
      componentIds: <String>[],
      physicalIcdIds: <String>['PICD-03'],
      digitalInterfaceIds: <String>['DIF-01', 'DIF-02', 'DIF-07', 'DIF-08'],
      functionalRole:
          'External ground station for contact passes, RF downlink/uplink, mission planning, and digital twin telemetry export.',
    ),
  ];

  static const List<FunctionalLink> links = <FunctionalLink>[
    FunctionalLink(
      from: ArchitectureBlockId.eps,
      to: ArchitectureBlockId.adcs,
      label: 'Power',
      bidirectional: false,
    ),
    FunctionalLink(
      from: ArchitectureBlockId.eps,
      to: ArchitectureBlockId.obc,
      label: 'Power',
      bidirectional: false,
    ),
    FunctionalLink(
      from: ArchitectureBlockId.obc,
      to: ArchitectureBlockId.camera,
      label: 'Cmd / Image Data',
      bidirectional: true,
    ),
    FunctionalLink(
      from: ArchitectureBlockId.camera,
      to: ArchitectureBlockId.radioAntenna,
      label: 'Queued Imagery',
      bidirectional: false,
    ),
    FunctionalLink(
      from: ArchitectureBlockId.obc,
      to: ArchitectureBlockId.radioAntenna,
      label: 'TM / TC',
      bidirectional: true,
    ),
    FunctionalLink(
      from: ArchitectureBlockId.radioAntenna,
      to: ArchitectureBlockId.istGround,
      label: 'RF Link (437 MHz)',
      bidirectional: true,
    ),
  ];
}
