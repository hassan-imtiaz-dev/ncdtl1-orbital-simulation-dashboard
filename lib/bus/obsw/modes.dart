/// Spacecraft virtual OBSW operating modes (`L03 s27–s28`).
enum ObswMode {
  nominal('NOMINAL'),
  safe('SAFE');

  const ObswMode(this.label);
  final String label;
}

/// Toggleable spacecraft bus load entry distinguishing essential vs sheddable loads.
///
/// Reconciles `L03 s12` (`1.83 W` scenario total) and `L03 s27` (`C05 iOBC = 0.40 W`
/// verified essential load; remainder `1.43 W` flagged as assumed nonessential until
/// instructor / D05 confirms exact subsystem power breakdown).
final class BusLoadItem {
  const BusLoadItem({
    required this.id,
    required this.name,
    required this.powerW,
    required this.essential,
    required this.enabled,
    required this.provenanceNote,
  });

  final String id;
  final String name;
  final double powerW;
  final bool essential;
  final bool enabled;
  final String provenanceNote;

  BusLoadItem copyWith({bool? enabled, double? powerW}) => BusLoadItem(
        id: id,
        name: name,
        powerW: powerW ?? this.powerW,
        essential: essential,
        enabled: enabled ?? this.enabled,
        provenanceNote: provenanceNote,
      );

  static List<BusLoadItem> defaultNominalTable() => const <BusLoadItem>[
        BusLoadItem(
          id: 'C05_OBC',
          name: 'C05 iOBC Core',
          powerW: 0.40,
          essential: true,
          enabled: true,
          provenanceNote: 'V (L03 s27): Essential load kept powered in SAFE',
        ),
        BusLoadItem(
          id: 'SCENARIO_NONESSENTIAL',
          name: 'Payload / ADCS / Comm Scenario Budget',
          powerW: 1.43,
          essential: false,
          enabled: true,
          provenanceNote:
              'A (L03 s12/s27): Remaining 1.83 - 0.40 W nominal load; inhibited in SAFE',
        ),
      ];
}
