/// Selectable IST-GS-01 ground station hardware node for the 3D facility view (`D04-C`).
enum GroundStationEquipmentId {
  antenna(
    'GS-ANT',
    'Antenna Array (Ref: Tartu 2 VHF + 4 UHF Crossed Yagis)',
    'Reference layout from L04 slides (Tartu; NOT an IST-GS-01 flight specification). '
        'UHF: 437.0 MHz, 18 dBi peak, 30 deg HPBW; VHF: 145.9 MHz, 13 dBi (A), 42 deg HPBW (A).',
  ),
  rotator(
    'GS-ROT',
    'Az/El Rotator Mount',
    'Azimuth 0..400 deg (40 deg overlap for continuous north crossing) at <= 6.0 deg/s (A); '
        'Elevation 0..180 deg at <= 2.77 deg/s (A).',
  ),
  lna(
    'GS-LNA',
    'Tower-Mounted LNA',
    'Reference UHF/VHF pre-amp (+20 dB gain illustration in RF-10; Rx noise temp Tr = 80 K ref in RF-05).',
  ),
  filterFeed(
    'GS-FED',
    'Bandpass Filter & Coax Feed',
    '1.0 dB TX/feed cable loss (V/A, L04 ref); separates 145.9 MHz UL and 437 MHz DL paths.',
  ),
  radioSdr(
    'GS-SDR',
    'Ground Transceiver / SDR',
    '9600 bit/s BPSK/GMSK downlink modem (sens -120 dBm), 1200 bit/s uplink (A), Doppler pre-compensation.',
  ),
  computer(
    'GS-PC',
    'Mission Control & Tracking Computer',
    'Schedules passes, verifies CRC-16 commands, tracks byte offsets, issues ARQ retransmission requests, checks SHA-256.',
  );

  const GroundStationEquipmentId(this.code, this.title, this.details);
  final String code;
  final String title;
  final String details;
}
