import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../theme/ktm_theme.dart';
import '../widgets/ktm_bottom_navigation_bar.dart';
import 'costs_screen.dart';
import 'dashboard_screen.dart';
import 'garage_screen.dart';
import 'navigation_screen.dart';
import 'settings_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 2; // Default to Home tab in center (index 2)
  late final Widget _garageScreen;
  late final Widget _navigationScreen;
  late final Widget _costsScreen;
  late final Widget _settingsScreen;

  @override
  void initState() {
    super.initState();
    _garageScreen = GarageScreen(onBack: _onBackToHome);
    _navigationScreen = NavigationScreen(onBack: _onBackToHome);
    _costsScreen = CostsScreen(onBack: _onBackToHome);
    _settingsScreen = SettingsScreen(onBack: _onBackToHome);
  }

  void _onTabSelected(int index) {
    if (_currentIndex != index) {
      setState(() {
        _currentIndex = index;
      });
    }
  }

  void _onBackToHome() {
    if (_currentIndex != 2) {
      setState(() {
        _currentIndex = 2;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).primaryColor;
    final state = context.watch<AppStateProvider>();
    if (state.requestedNavigationTabIndex != null) {
      final target = state.requestedNavigationTabIndex!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        state.clearRequestedTabNavigation();
        _onTabSelected(target);
      });
    }

    return Scaffold(
      backgroundColor: KtmTheme.background,
      body: PopScope(
        canPop: _currentIndex == 2,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && _currentIndex != 2) {
            _onBackToHome();
          }
        },
        child: IndexedStack(
          index: _currentIndex,
          children: [
            _garageScreen,
            _navigationScreen,
            DashboardScreen(
              onNavigateToTab: _onTabSelected,
              isActive: _currentIndex == 2,
            ),
            _costsScreen,
            _settingsScreen,
          ],
        ),
      ),
      bottomNavigationBar: KtmBottomNavigationBar(
        currentIndex: _currentIndex,
        onTabSelected: _onTabSelected,
        accentColor: accent,
      ),
    );
  }
}
