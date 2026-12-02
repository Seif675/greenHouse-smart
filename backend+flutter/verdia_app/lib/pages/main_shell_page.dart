import 'dart:ui';
import 'package:flutter/material.dart';
import '../core/theme/verdia_theme.dart';
import '../models/user_model.dart';
import '../services/esp32_state.dart';
import 'controls_page.dart';
import 'dashboard_page.dart';
import 'history_alerts_page.dart';
import 'settings_thresholds_page.dart';

class MainShellPage extends StatefulWidget {
  final UserModel user;

  const MainShellPage({super.key, required this.user});

  @override
  State<MainShellPage> createState() => _MainShellPageState();
}

class _MainShellPageState extends State<MainShellPage> {
  late final Esp32State _esp32;
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _esp32 = Esp32State();
  }

  @override
  void dispose() {
    _esp32.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardPage(
        user: widget.user,
        esp32: _esp32,
        onOpenControls: () => setState(() => _selectedIndex = 1),
      ),
      ControlsPage(esp32: _esp32),
      HistoryAlertsPage(esp32: _esp32),
      SettingsThresholdsPage(user: widget.user, esp32: _esp32),
    ];

    return Scaffold(
      backgroundColor: VerdiaColors.bg,
      body: Stack(
        children: [
          IndexedStack(
            index: _selectedIndex,
            children: pages,
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 16 + MediaQuery.of(context).padding.bottom,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  height: 68,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xCC081812),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: VerdiaColors.line),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.45),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _NavItem(
                        icon: Icons.dashboard_rounded,
                        label: 'Serre',
                        selected: _selectedIndex == 0,
                        onTap: () => setState(() => _selectedIndex = 0),
                      ),
                      _NavItem(
                        icon: Icons.tune_rounded,
                        label: 'Contrôle',
                        selected: _selectedIndex == 1,
                        onTap: () => setState(() => _selectedIndex = 1),
                      ),
                      _NavItem(
                        icon: Icons.show_chart_rounded,
                        label: 'Historique',
                        selected: _selectedIndex == 2,
                        onTap: () => setState(() => _selectedIndex = 2),
                      ),
                      _NavItem(
                        icon: Icons.settings_rounded,
                        label: 'Réglages',
                        selected: _selectedIndex == 3,
                        onTap: () => setState(() => _selectedIndex = 3),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? VerdiaColors.emerald.withValues(alpha: 0.18)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 22,
              color: selected
                  ? VerdiaColors.emeraldLight
                  : VerdiaColors.textMuted,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? VerdiaColors.emeraldLight
                    : VerdiaColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
