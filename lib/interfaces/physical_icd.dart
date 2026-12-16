/// Status of a Physical ICD item (never marked closed without hardware/doc evidence).
enum PhysicalIcdStatus {
  open('OPEN'),
  verified('VERIFIED');

  const PhysicalIcdStatus(this.label);
  final String label;
}

/// Risk severity for an unresolved physical interface.
enum InterfaceRisk {
  high('HIGH'),
  medium('MEDIUM'),
  low('LOW');

  const InterfaceRisk(this.label);
  final String label;
}

/// Physical Interface Control Document (ICD) item from L02 s21.
final class PhysicalIcdItem {
  const PhysicalIcdItem({
    required this.id,
    required this.title,
    required this.sideA,
    required this.sideB,
    required this.question,
    required this.status,
    required this.source,
    required this.risk,
    required this.riskDetail,
    required this.verificationNeeded,
  });

  final String id;
  final String title;
  final String sideA;
  final String sideB;
  final String question;
  final PhysicalIcdStatus status;
  final String source;
  final InterfaceRisk risk;
  final String riskDetail;
  final String verificationNeeded;
}

/// Catalog of Physical ICDs (all initially open per L02 s21).
abstract final class PhysicalIcdCatalog {
  static const List<PhysicalIcdItem> items = <PhysicalIcdItem>[
    PhysicalIcdItem(
      id: 'PICD-01',
      title: 'EPS to Wheel Motor Rail',
      sideA: 'C02 ISISPACE ICEPS2 Type A',
      sideB: 'C06 CubeSpace CW0017 Reaction Wheels (x3)',
      question:
          'Does a regulated or compatible 6.4-16.8 V motor rail exist on ICEPS2, or is DC-DC conversion needed?',
      status: PhysicalIcdStatus.open,
      source: 'L02 s13, s16, s21',
      risk: InterfaceRisk.high,
      riskDetail:
          '2S Li-Ion unregulated battery voltage may dip near or below 6.4 V at low SoC, risking wheel brownout or torque loss; extra converter adds mass/volume.',
      verificationNeeded:
          'Confirm ICEPS2 battery rail min/max voltage and switchable current limit in D05-A / D05-B.',
    ),
    PhysicalIcdItem(
      id: 'PICD-02',
      title: 'OBC to Camera Electrical/Protocol Interface',
      sideA: 'C05 ISISPACE iOBC',
      sideB: 'C11 MVP Aerospace KissCAM V2.0',
      question:
          'Is UART / RS422 / RS485 electrical and protocol adaptation required between iOBC and KissCAM V2.0?',
      status: PhysicalIcdStatus.open,
      source: 'L02 s15, s17, s21',
      risk: InterfaceRisk.high,
      riskDetail:
          'C11 specifies RS422/485 while iOBC default I/O voltage is 3.3 V; direct connection without line driver or level translation could fail or damage I/O.',
      verificationNeeded:
          'Confirm available RS422/485 ports on C05 iOBC or specify adapter PCB inside AUX allocation (D05-A/D07).',
    ),
    PhysicalIcdItem(
      id: 'PICD-03',
      title: 'Radio to Antenna RF Feed & Band Match',
      sideA: 'C09 ISISPACE TRXVU Transceiver',
      sideB: 'C10 ISISPACE VHF/UHF Antenna',
      question:
          'Are RF connectors, coax harness bend radius, and VHF/UHF transmit/receive bands compatible?',
      status: PhysicalIcdStatus.open,
      source: 'L02 s17, s21',
      risk: InterfaceRisk.high,
      riskDetail:
          'Mismatched coax connectors, tight +Z bend radius, or band mismatch degrades VSWR and invalidates the assumed 3.0 dB loss / 5.75 dB link margin.',
      verificationNeeded:
          'Confirm TRXVU and antenna RF connector types, coax routing in Z, and UHF/VHF band plan (D05-A / D05-C).',
    ),
    PhysicalIcdItem(
      id: 'PICD-04',
      title: 'Structure to Boards & ADCS Mounting / Clearances',
      sideA: 'C01 ISISPACE 1U Structure',
      sideB: 'C02/C05/C09 Stack, C06/C07/C08 ADCS, C11 Camera, AUX',
      question:
          'Are PC104 mounting rails, wall thickness, fastener stack, and lateral/Z-bay clearances compatible?',
      status: PhysicalIcdStatus.open,
      source: 'L02 s13, s20, s21',
      risk: InterfaceRisk.high,
      riskDetail:
          'Nominal 96-98 mm wide boards leave 1.0-2.0 mm radial margin inside 100 mm outer rails, and 47 mm Z-magnetorquer exceeds 35.65 mm ADCS bay height.',
      verificationNeeded:
          'Inspect C01 internal rail CAD, C08 CubeADCS envelope, and harness keep-out zones in D05-A.',
    ),
  ];
}
