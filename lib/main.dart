import 'dart:io';
import 'dart:async';
import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_widget/home_widget.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'core/services/notification_service.dart';
import 'core/services/widget_bridge_service.dart';
import 'core/theme/app_theme.dart';
import 'core/providers/pro_access_provider.dart';
import 'core/providers/settings_provider.dart';
import 'shared/widgets/app_shell.dart';
import 'features/dashboard/views/dashboard_view.dart';
import 'features/zen_mode/views/zen_mode_view.dart';
import 'features/zen_mode/providers/zen_mode_provider.dart';
import 'features/habit_tracker/views/habit_tracker_view.dart';
import 'features/todo/views/todo_view.dart';
import 'features/todo/models/task_model.dart';
import 'features/todo/providers/todo_provider.dart';
import 'features/calendar_journal/services/journal_lock_service.dart';
import 'features/calendar_journal/views/calendar_journal_view.dart';
import 'features/pro/views/pro_view.dart';
import 'features/onboarding/views/onboarding_view.dart';
import 'features/more/views/more_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final family in ['Inter', 'Outfit']) {
      final license = await rootBundle.loadString(
        'assets/fonts/$family-OFL.txt',
      );
      yield LicenseEntryWithLineBreaks([family], license);
    }
  });
  if (Platform.isWindows || Platform.isLinux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  if (Platform.isAndroid || Platform.isIOS) {
    await NotificationService.instance.initialize();
    await WidgetBridgeService.initialize();
  }

  runApp(const ProviderScope(child: ZenitApp()));
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    redirect: (context, state) {
      final settingsState = ref.read(settingsProvider);
      if (!settingsState.hasValue) return null;

      final settings = settingsState.value!;
      final isLoggingIn = state.matchedLocation == '/onboarding';

      if (!settings.hasCompletedOnboarding && !isLoggingIn) {
        return '/onboarding';
      }
      if (settings.hasCompletedOnboarding && isLoggingIn) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingView()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          // 0: Today
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/', builder: (_, __) => const DashboardView()),
            ],
          ),
          // 1: Tasks
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/tasks', builder: (_, __) => const TodoView()),
            ],
          ),
          // 2: Focus (Zen Mode)
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/focus', builder: (_, __) => const ZenModeView()),
            ],
          ),
          // 3: Habits
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/habits',
                builder: (_, __) => const HabitTrackerView(),
              ),
            ],
          ),
          // 4: Calendar & Journal
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/calendar',
                builder: (_, __) => const CalendarJournalView(),
              ),
            ],
          ),
        ],
      ),

      GoRoute(
        path: '/more',
        builder: (context, state) => Scaffold(
          appBar: AppBar(
            title: const Text('More'),
            leading: BackButton(onPressed: () => context.pop()),
          ),
          body: const MoreView(),
        ),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => Scaffold(
          appBar: AppBar(
            title: const Text('More'),
            leading: BackButton(
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/');
                }
              },
            ),
          ),
          body: const MoreView(),
        ),
      ),
      GoRoute(
        path: '/pro',
        builder: (context, state) => Scaffold(
          appBar: AppBar(
            title: const Text('ZENiT Pro'),
            leading: BackButton(onPressed: () => context.pop()),
          ),
          body: const ProView(),
        ),
      ),
      GoRoute(
        path: '/upgrade',
        builder: (context, state) => Scaffold(
          appBar: AppBar(
            title: const Text('Pro plan'),
            leading: BackButton(
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/');
                }
              },
            ),
          ),
          body: const ProView(),
        ),
      ),
    ],
  );
});

class ZenitApp extends ConsumerStatefulWidget {
  const ZenitApp({super.key});

  @override
  ConsumerState<ZenitApp> createState() => _ZenitAppState();
}

class _ZenitAppState extends ConsumerState<ZenitApp>
    with WidgetsBindingObserver {
  ProviderSubscription<ZenTimerState>? _focusSubscription;
  ProviderSubscription<AsyncValue<List<Task>>>? _taskSubscription;
  ProviderSubscription<AsyncValue<bool>>? _proSubscription;
  StreamSubscription<Uri?>? _widgetClickSubscription;
  Timer? _playOwnershipTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    if (Platform.isAndroid || Platform.isIOS) {
      unawaited(_reconcileEntitlementAndSyncWidgets());
      if (Platform.isAndroid) _startPlayOwnershipTimer();

      _focusSubscription = ref.listenManual<ZenTimerState>(
        zenTimerProvider,
        (_, __) => _syncWidgets(),
        fireImmediately: true,
      );

      _taskSubscription = ref.listenManual<AsyncValue<List<Task>>>(
        allTaskListProvider,
        (_, __) => _syncWidgets(),
        fireImmediately: true,
      );

      _proSubscription = ref.listenManual<AsyncValue<bool>>(
        proAccessProvider,
        (_, __) => _syncWidgets(),
        fireImmediately: true,
      );

      _widgetClickSubscription = HomeWidget.widgetClicked.listen((uri) {
        _handleWidgetUri(uri);
      });

      unawaited(
        HomeWidget.initiallyLaunchedFromHomeWidget().then((uri) {
          if (uri != null) {
            _handleWidgetUri(uri);
          }
        }),
      );
    }
  }

  void _handleWidgetUri(Uri? uri) {
    if (uri == null) return;
    final path = uri.path.isNotEmpty
        ? uri.path
        : (uri.host.isNotEmpty ? '/${uri.host}' : null);

    if (path != null && path.isNotEmpty) {
      ref.read(routerProvider).go(path);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focusSubscription?.close();
    _taskSubscription?.close();
    _proSubscription?.close();
    _widgetClickSubscription?.cancel();
    _playOwnershipTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final lockNotifier = ref.read(journalLockProvider.notifier);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      lockNotifier.onAppBackgrounded();
    } else if (state == AppLifecycleState.resumed) {
      lockNotifier.onAppResumed();
      unawaited(ref.read(zenTimerProvider.notifier).reconcileIfRunning());
    }

    if (!(Platform.isAndroid || Platform.isIOS)) {
      return;
    }

    if (state == AppLifecycleState.resumed) {
      if (Platform.isAndroid) _startPlayOwnershipTimer();
      unawaited(_reconcileEntitlementAndSyncWidgets());
    } else {
      _playOwnershipTimer?.cancel();
    }
  }

  void _startPlayOwnershipTimer() {
    _playOwnershipTimer?.cancel();
    _playOwnershipTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      unawaited(ref.read(proAccessProvider.notifier).reconcileEntitlement());
    });
  }

  Future<void> _reconcileEntitlementAndSyncWidgets() async {
    await ref.read(proAccessProvider.notifier).reconcileEntitlement();
    await _syncWidgets();
  }

  Future<void> _syncWidgets() async {
    try {
      final focusState = ref.read(zenTimerProvider);
      final taskState = ref.read(allTaskListProvider);
      final tasks = taskState.hasValue ? taskState.value! : <Task>[];
      final widgetGateAllowed = ref
          .read(proAccessProvider.notifier)
          .ambientViewDecision()
          .allowed;

      await WidgetBridgeService.syncFromState(
        canUseWidgets: widgetGateAllowed,
        focusState: focusState,
        tasks: tasks,
      );
    } catch (error, stackTrace) {
      // A transient read/write failure must not revoke Pro in the widget's
      // persisted state. Leave the last successfully published snapshot intact.
      debugPrint('Could not sync widgets: $error\n$stackTrace');
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);

    return settings.when(
      data: (s) {
        return MaterialApp.router(
          debugShowCheckedModeBanner: false,
          title: 'ZENiT',
          theme: AppTheme.premiumLight,
          darkTheme: AppTheme.premiumDark,
          themeMode: s.themeMode.themeMode,
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(
              data: media.copyWith(
                disableAnimations: media.disableAnimations || s.reducedMotion,
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          routerConfig: ref.watch(routerProvider),
        );
      },
      loading: () => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.premiumDark,
        home: const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      error: (e, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.premiumDark,
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline, size: 48, color: Colors.redAccent),
                  SizedBox(height: 16),
                  Text(
                    'ZENiT failed to start',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    '$e',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
