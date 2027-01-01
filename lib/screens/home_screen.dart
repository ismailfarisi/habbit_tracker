import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../widgets/adaptive.dart';
import '../widgets/customize_today.dart';
import 'chat_screen.dart';
import 'plan_screen.dart';
import 'settings_screen.dart';
import 'progress_screen.dart';
import 'today_screen.dart';

class HomeTab {
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget Function(AppState state, void Function(int tab) goTo) build;
  const HomeTab(this.label, this.icon, this.selectedIcon, this.build);
}

/// The app shell. [tabs] is the one place that lists the bottom tabs; keep
/// the `*Tab` indexes in step with it. Settings is not a tab: it opens from
/// the gear in the app bar, and [settingsTab] (passed to `goTo` or
/// `AppState.requestedTab`) opens it too.
class HomeScreen extends StatefulWidget {
  static const todayTab = 0, planTab = 1, chatTab = 2, progressTab = 3;
  static const settingsTab = 4;

  static final tabs = <HomeTab>[
    HomeTab('Today', Icons.home_outlined, Icons.home_rounded, (s, goTo) => TodayScreen(state: s, onNavigate: goTo)),
    HomeTab('Plan', Icons.event_note_outlined, Icons.event_note, (s, _) => PlanScreen(state: s)),
    HomeTab('Chat', Icons.chat_bubble_outline, Icons.chat_bubble, (s, _) => ChatScreen(state: s)),
    HomeTab('Progress', Icons.bar_chart_outlined, Icons.bar_chart_rounded, (s, _) => ProgressScreen(state: s)),
  ];

  final AppState state;
  const HomeScreen({super.key, required this.state});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.state.requestedTab.addListener(_onTabRequest);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onTabRequest());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.state.requestedTab.removeListener(_onTabRequest);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // Notification actions may have updated the log while we were away.
    if (s == AppLifecycleState.resumed) widget.state.refreshFromDisk();
  }

  void _onTabRequest() {
    final t = widget.state.requestedTab.value;
    if (t == null || !mounted) return;
    widget.state.requestedTab.value = null;
    goTo(t);
  }

  void goTo(int tab) {
    if (tab == HomeScreen.settingsTab) {
      openSettings(context, widget.state);
      return;
    }
    setState(() => _tab = tab.clamp(0, HomeScreen.tabs.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final ios = isCupertino(context);
    final wide = MediaQuery.sizeOf(context).width >= 840;
    return Scaffold(
      appBar: AppBar(
        title: Text(HomeScreen.tabs[_tab].label),
        actions: [
          if (_tab == HomeScreen.todayTab)
            IconButton(
              tooltip: 'Customize',
              icon: const Icon(Icons.tune_rounded),
              onPressed: () => customizeToday(context, widget.state),
            ),
          IconButton(
            tooltip: 'Settings',
            icon: Icon(ios ? CupertinoIcons.gear : Icons.settings_outlined),
            onPressed: () => openSettings(context, widget.state),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Row(children: [
          if (wide)
            NavigationRail(
              scrollable: true,
              labelType: NavigationRailLabelType.all,
              selectedIndex: _tab,
              onDestinationSelected: goTo,
              destinations: [
                for (final t in HomeScreen.tabs)
                  NavigationRailDestination(icon: Icon(t.icon), selectedIcon: Icon(t.selectedIcon), label: Text(t.label)),
              ],
            ),
          Expanded(key: const ValueKey('tab-content'), child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 940),
              child: IndexedStack(index: _tab, children: [for (final t in HomeScreen.tabs) t.build(widget.state, goTo)]),
            ),
          )),
        ]),
      ),
      bottomNavigationBar: wide ? null : ios
          ? CupertinoTabBar(
              currentIndex: _tab,
              onTap: goTo,
              activeColor: Theme.of(context).colorScheme.primary,
              backgroundColor: Theme.of(context).colorScheme.surface.withValues(alpha: 0.92),
              items: [
                for (final t in HomeScreen.tabs)
                  BottomNavigationBarItem(icon: Icon(t.icon), activeIcon: Icon(t.selectedIcon), label: t.label),
              ],
            )
          : DecoratedBox(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: Theme.of(context).dividerColor))),
              child: NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: goTo,
                destinations: [
                  for (final t in HomeScreen.tabs)
                    NavigationDestination(icon: Icon(t.icon), selectedIcon: Icon(t.selectedIcon), label: t.label),
                ],
              ),
            ),
    );
  }
}
