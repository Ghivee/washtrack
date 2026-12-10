import 'package:flutter/material.dart';

import 'theme.dart';

class Destination {
  const Destination(this.label, this.icon, this.page, {this.subtitle, this.actions = const []});
  final String label;
  final IconData icon;
  final Widget page;
  final String? subtitle;
  final List<Widget> actions;
}

/// Kerangka bernavigasi bawah yang sama untuk keempat peran.
class RoleShell extends StatelessWidget {
  const RoleShell({super.key, required this.destinations, required this.index, required this.onSelect});

  final List<Destination> destinations;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final d = destinations[index];
    return PopScope(
      canPop: index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onSelect(0);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(index == 0 ? 'WashTrack' : d.label),
              if (d.subtitle != null)
                Text(
                  d.subtitle!,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall!.copyWith(color: AppColors.muted),
                ),
            ],
          ),
          actions: [...d.actions, const SizedBox(width: 4)],
        ),
        body: SafeArea(
          child: KeyedSubtree(key: ValueKey(index), child: d.page),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: onSelect,
          destinations: [
            for (final x in destinations) NavigationDestination(icon: Icon(x.icon), label: x.label),
          ],
        ),
      ),
    );
  }
}
