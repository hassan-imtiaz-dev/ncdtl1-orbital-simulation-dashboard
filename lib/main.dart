import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/ui/dashboard_screen.dart';

void main() {
  runApp(const ProviderScope(child: OrbitalDashboardApp()));
}

/// Root application widget for the NCDTL-1 Orbital Simulation Dashboard.
class OrbitalDashboardApp extends StatelessWidget {
  const OrbitalDashboardApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NCDTL-1 Orbital Simulation Dashboard',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0284C7),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF04070E),
      ),
      home: const DashboardScreen(),
    );
  }
}
