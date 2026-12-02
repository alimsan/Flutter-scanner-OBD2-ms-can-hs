import 'package:flutter/material.dart';

import '../core/bluetooth/obd_connection.dart';
import '../state/obd_app_controller.dart';
import 'home_screen.dart';
import 'live_data_screen.dart';
import 'raw_terminal_screen.dart';
import 'scanner_screen.dart';
import 'service_screen.dart';

/// Kerangka navigasi utama 5 tab: Koneksi, Scanner, Live, Service, dan Terminal.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.controller});

  final ObdAppController controller;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final isConnected = ctrl.isConnected;
        final isConnecting =
            ctrl.connectionState == ObdConnectionState.connecting;

        final statusColor = isConnected
            ? Colors.greenAccent.shade400
            : (isConnecting ? Colors.amberAccent : Colors.redAccent.shade200);
        final statusText = isConnected
            ? (ctrl.isSimulationMode ? 'SIMULATOR' : 'TERHUBUNG')
            : (isConnecting ? 'MENGHUBUNGKAN' : 'TERPUTUS');

        return Scaffold(
          appBar: AppBar(
            title: const Text('ForLims OBD-II'),
            actions: [
              if (ctrl.isLivePolling)
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.redAccent),
                  ),
                  child: const Text(
                    'LIVE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.redAccent,
                    ),
                  ),
                ),
              Container(
                margin: const EdgeInsets.only(right: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: statusColor.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$statusText • ${ctrl.activeBus.label}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                    ),
                  ],
                ),
              ),
            ],
            bottom: (ctrl.isBusy || ctrl.isLivePolling)
                ? const PreferredSize(
                    preferredSize: Size.fromHeight(3),
                    child: LinearProgressIndicator(minHeight: 3),
                  )
                : null,
          ),
          body: IndexedStack(
            index: _selectedIndex,
            children: [
              HomeScreen(
                controller: ctrl,
                onNavigateToScanner: () => setState(() => _selectedIndex = 1),
              ),
              ScannerScreen(controller: ctrl),
              LiveDataScreen(controller: ctrl),
              ServiceScreen(controller: ctrl),
              RawTerminalScreen(controller: ctrl),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (index) {
              setState(() => _selectedIndex = index);
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.bluetooth_outlined),
                selectedIcon: Icon(Icons.bluetooth_connected),
                label: 'Koneksi',
              ),
              NavigationDestination(
                icon: Icon(Icons.car_repair_outlined),
                selectedIcon: Icon(Icons.car_repair),
                label: 'Scanner',
              ),
              NavigationDestination(
                icon: Icon(Icons.speed_outlined),
                selectedIcon: Icon(Icons.speed),
                label: 'Live',
              ),
              NavigationDestination(
                icon: Icon(Icons.build_circle_outlined),
                selectedIcon: Icon(Icons.build_circle),
                label: 'Service',
              ),
              NavigationDestination(
                icon: Icon(Icons.terminal_outlined),
                selectedIcon: Icon(Icons.terminal),
                label: 'Terminal',
              ),
            ],
          ),
        );
      },
    );
  }
}
