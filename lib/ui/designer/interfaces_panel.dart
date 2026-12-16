import 'package:flutter/material.dart';
import 'package:orbital_simulation_dashboard/interfaces/digital_contracts.dart';
import 'package:orbital_simulation_dashboard/interfaces/physical_icd.dart';
import 'package:orbital_simulation_dashboard/ui/designer/budget_panels.dart';

/// Physical ICD (L02 s21) and Digital Interfaces DIF-01..08 (L02 s22) panels.
class InterfacesPanel extends StatelessWidget {
  const InterfacesPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1020) {
          return const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 4, child: _PhysicalIcdCard()),
              SizedBox(width: 12),
              Expanded(flex: 6, child: _DigitalContractsCard()),
            ],
          );
        }
        return const Column(
          children: [
            _PhysicalIcdCard(),
            SizedBox(height: 12),
            _DigitalContractsCard(),
          ],
        );
      },
    );
  }
}

class _PhysicalIcdCard extends StatelessWidget {
  const _PhysicalIcdCard();

  @override
  Widget build(BuildContext context) {
    return budgetCardShell(
      title: 'PHYSICAL ICD (L02 s21)',
      icon: Icons.cable_outlined,
      statusLabel: '4 OPEN',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Every physical interface stays OPEN until hardware evidence (D05-A/B/C) is verified.',
            style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 8),
          for (final item in PhysicalIcdCatalog.items)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF0A101D),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.55),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${item.id}: ${item.title}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFF8FAFC),
                          ),
                        ),
                      ),
                      budgetStatusBadge('${item.status.label} • ${item.risk.label} RISK'),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${item.sideA} <-> ${item.sideB}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      color: Color(0xFF38BDF8),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Question: ${item.question}',
                    style: const TextStyle(fontSize: 11, color: Color(0xFFE2E8F0)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Risk: ${item.riskDetail}',
                    style: const TextStyle(fontSize: 10, color: Color(0xFFFCA5A5)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Source: ${item.source} • Action: ${item.verificationNeeded}',
                    style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DigitalContractsCard extends StatelessWidget {
  const _DigitalContractsCard();

  @override
  Widget build(BuildContext context) {
    return budgetCardShell(
      title: 'DIGITAL INTERFACES DIF-01..08 (L02 s22)',
      icon: Icons.data_object,
      statusLabel: 'PROVISIONAL (D07)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'All DIF-01..08 contracts are PROVISIONAL - replace with D07. Schema validator enforces unit, frame, cadence, and valid range.',
            style: TextStyle(fontSize: 10, color: Color(0xFFF59E0B)),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 32,
              dataRowMinHeight: 34,
              dataRowMaxHeight: 68,
              columnSpacing: 14,
              columns: const [
                DataColumn(label: Text('ID')),
                DataColumn(label: Text('Interface')),
                DataColumn(label: Text('Producer -> Consumer')),
                DataColumn(label: Text('Signals (unit | frame | cadence | range)')),
                DataColumn(label: Text('Status')),
              ],
              rows: DigitalContractCatalog.contracts.map((c) {
                final sigSummary = c.signals
                    .map(
                      (s) =>
                          '${s.name} (${s.unit} | ${s.frame} | ${s.cadence} | ${s.validRange})',
                    )
                    .join('\n');
                return DataRow(
                  cells: [
                    DataCell(
                      Text(
                        c.id,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    DataCell(Text(c.name, style: const TextStyle(fontSize: 11))),
                    DataCell(
                      Text(
                        '${c.producer} -> ${c.consumer}',
                        style: const TextStyle(fontSize: 10),
                      ),
                    ),
                    DataCell(
                      Text(
                        sigSummary,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9.5,
                          color: Color(0xFFCBD5E1),
                        ),
                      ),
                    ),
                    DataCell(budgetStatusBadge(c.status)),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
