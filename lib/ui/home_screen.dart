import 'package:flutter/material.dart';

import 'app_scope.dart';
import 'common.dart';
import 'items_tab.dart';
import 'log_tab.dart';
import 'more_tab.dart';
import 'trends_tab.dart';

/// Four tabs: log waste, see where the money goes, keep the item prices,
/// and everything else.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    // A brand-new log starts on Items: there is nothing to pick yet.
    if (LogScope.read(context).log.items.isEmpty) _tab = 2;
  }

  void _goTo(int i) => setState(() => _tab = i);

  @override
  Widget build(BuildContext context) {
    final store = LogScope.of(context);
    const titles = ['Log waste', 'Trends', 'Items', 'More'];
    final name = store.log.kitchenName;
    return Scaffold(
      appBar: AppBar(
        title: Text(name.isEmpty ? titles[_tab] : '${titles[_tab]} · $name'),
      ),
      body: ListView(
        // Each tab opens at its top, not at the last tab's scroll offset.
        key: ValueKey(_tab),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          StorageBanners(
            damaged: store.damagedData != null,
            saveError: store.saveError,
            persistent: store.isPersistent,
          ),
          switch (_tab) {
            0 => LogTab(onItems: () => _goTo(2)),
            1 => const TrendsTab(),
            2 => const ItemsTab(),
            _ => const MoreTab(),
          },
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _goTo,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.delete_outline), label: 'Log'),
          NavigationDestination(
            icon: Icon(Icons.insights_outlined),
            label: 'Trends',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            label: 'Items',
          ),
          NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More'),
        ],
      ),
    );
  }
}
