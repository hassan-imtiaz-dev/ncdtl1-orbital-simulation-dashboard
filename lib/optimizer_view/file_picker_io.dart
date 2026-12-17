import 'dart:io';

import 'package:flutter/material.dart';

/// Prompts for one or more local `.csv` / `.json` file paths on desktop IO.
Future<Map<String, String>?> pickOptimizerFiles(BuildContext context) async {
  final ctrl = TextEditingController(text: 'optimizer/results/best.json');
  final submitted = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF0F172A),
      title: const Text(
        'Load Custom Optimizer CSV/JSON',
        style: TextStyle(color: Color(0xFFF8FAFC), fontSize: 15),
      ),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter one or more comma-separated file paths (.csv or .json):',
              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: ctrl,
              style: const TextStyle(
                color: Color(0xFFF8FAFC),
                fontFamily: 'monospace',
                fontSize: 12,
              ),
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(ctrl.text),
          child: const Text('Load'),
        ),
      ],
    ),
  );
  ctrl.dispose();

  if (submitted == null || submitted.trim().isEmpty) return null;
  final out = <String, String>{};
  for (final rawPath in submitted.split(',')) {
    final p = rawPath.trim();
    if (p.isEmpty) continue;
    final file = File(p);
    if (!await file.exists()) {
      throw FileSystemException('File not found', p);
    }
    final name = file.uri.pathSegments.last;
    out[name] = await file.readAsString();
  }
  return out;
}
