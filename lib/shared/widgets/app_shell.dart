import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';

class AppShell extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;

  const AppShell({super.key, required this.navigationShell});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  DateTime? lastBackPressed;
  final List<int> _navigationHistory = [0];
  bool _isBackNavigation = false;

  String _getModuleName(int index) {
    switch (index) {
      case 0:
        return 'TODAY';
      case 1:
        return 'TASKS';
      case 2:
        return 'FOCUS';
      case 3:
        return 'HABITS';
      case 4:
        return 'CALENDAR & JOURNAL';
      default:
        return '';
    }
  }

  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final currentIndex = widget.navigationShell.currentIndex;
    if (oldWidget.navigationShell.currentIndex != currentIndex) {
      if (_isBackNavigation) {
        _isBackNavigation = false;
      } else {
        // Normal navigation: update history
        _navigationHistory.remove(currentIndex);
        _navigationHistory.add(currentIndex);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final navigationShell = widget.navigationShell;
    final currentIndex = navigationShell.currentIndex;

    final bottomNavDestinations = const [
      ('Today', Icons.today_outlined, Icons.today),
      ('Tasks', Icons.checklist_rtl_outlined, Icons.checklist_rtl),
      ('Focus', Icons.timer_outlined, Icons.timer),
      ('Habits', Icons.track_changes_outlined, Icons.track_changes),
      ('Journal', Icons.calendar_month_outlined, Icons.calendar_month),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;

        // 1. Recursive back navigation through tabs
        if (_navigationHistory.length > 1) {
          _isBackNavigation = true;
          setState(() {
            _navigationHistory.removeLast();
            final previousIndex = _navigationHistory.last;
            navigationShell.goBranch(previousIndex);
          });
          return;
        }

        // 2. We are at the root (Today or only one item in history)
        // Ensure we are actually on Today (branch 0)
        if (currentIndex != 0) {
          _isBackNavigation = true;
          navigationShell.goBranch(0);
          if (!_navigationHistory.contains(0)) {
            _navigationHistory.clear();
            _navigationHistory.add(0);
          }
          return;
        }

        // 3. Exit logic on Today screen
        final now = DateTime.now();
        if (lastBackPressed == null ||
            now.difference(lastBackPressed!) > const Duration(seconds: 2)) {
          lastBackPressed = now;
          ScaffoldMessenger.of(context).removeCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Press back again to exit'),
              duration: Duration(seconds: 2),
            ),
          );
        } else {
          // Force exit
          await SystemNavigator.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: GestureDetector(
            onTap: () {
              navigationShell.goBranch(0);
            },
            child: Row(
              children: [
                Icon(
                  Icons.spa_outlined,
                  size: 26,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'ZENiT',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.5,
                        ),
                      ),
                      Text(
                        '// ${_getModuleName(currentIndex)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          centerTitle: false,
          actions: [
            IconButton(
              tooltip: 'More',
              onPressed: () => context.push('/more'),
              icon: const Icon(Icons.grid_view_outlined),
            ),
          ],
        ),
        body: navigationShell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: currentIndex.clamp(
            0,
            bottomNavDestinations.length - 1,
          ),
          onDestinationSelected: (index) {
            navigationShell.goBranch(index);
          },
          destinations: bottomNavDestinations
              .map(
                ((String, IconData, IconData) item) => NavigationDestination(
                  icon: Icon(item.$2),
                  selectedIcon: Icon(item.$3),
                  label: item.$1,
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}
