import 'dart:async';
import 'dart:ui';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/widgets/fade_indexed_stack.dart';
import 'core/widgets/app_tour_overlay.dart';
import 'core/widgets/interactive_haptic_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';

import 'core/theme/app_theme.dart';
import 'core/providers/locale_provider.dart';
import 'l10n/app_localizations.dart';
import 'core/services/auth_service.dart';

import 'features/auth/auth_wrapper.dart';
import 'features/dashboard/sovereign_home.dart';
import 'features/transactions/sovereign_transactions.dart';
import 'features/ai_advisor/chat_screen.dart';
import 'features/analytics/sovereign_analytics.dart';
import 'features/split/sovereign_split_lend.dart';
import 'core/theme/sovereign_theme.dart';

import 'core/services/notification_transaction_service.dart';
import 'core/services/ai_agent_service.dart';
import 'core/services/data_service.dart';
import 'core/services/core_orchestrator.dart';
import 'core/services/database_helper.dart';
import 'core/services/app_lock_service.dart';
import 'core/widgets/vitt_splash_screen.dart';
import 'core/utils/responsive_utils.dart';

import 'core/widgets/rangoli_background.dart';

/// Global auth service for Firebase authentication
late final AuthService authService;

/// Global theme mode notifier
final ValueNotifier<ThemeMode> themeModeNotifier = ValueNotifier(
  ThemeMode.light,
);

/// Global data service for convenience
final dataService = DataService();
const Duration _deferredStartupDelay = Duration(milliseconds: 1200);
bool _hasInitializedDeferredServices = false;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await _initializeFirebase();

  // Setup Crashlytics error handlers (after Firebase init)
  FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };

  // Preload fonts to avoid jank during first scroll
  await _preloadFonts();

  // Initialize auth & app lock service (defaults to biometric/password unlock active)
  authService = AuthService();
  await appLockService.initialize();

  runApp(const VittApp());

  // Schedule non-critical startup work after the first frame.
  _scheduleDeferredServicesInitialization();
}

/// Preload all Google Fonts used in the app to avoid network requests during builds.
Future<void> _preloadFonts() async {
  try {
    await Future.wait([
      GoogleFonts.pendingFonts([
        GoogleFonts.lora(),
        GoogleFonts.plusJakartaSans(),
        GoogleFonts.jetBrainsMono(),
      ]),
    ]);
    debugPrint('[App] [OK] Viksit Sovereign fonts preloaded (Lora + Plus Jakarta Sans + JetBrains Mono)');
  } catch (e) {
    debugPrint('[App] [WARN] Font preload failed: $e');
  }
}

void _scheduleDeferredServicesInitialization() {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(
      Future<void>.delayed(_deferredStartupDelay, () async {
        if (_hasInitializedDeferredServices) return;
        _hasInitializedDeferredServices = true;
        await _initializeDeferredServices();
      }),
    );
  });
}

Future<void> _initializeFirebase() async {
  try {
    await Firebase.initializeApp().timeout(const Duration(seconds: 8));
    debugPrint('[App] [OK] Firebase initialized');
  } on TimeoutException {
    debugPrint('[App] [WARN] Firebase initialization timed out.');
  } catch (error, stackTrace) {
    debugPrint('[App] [WARN] Firebase initialization failed: $error');
    debugPrint('$stackTrace');
  }
}

Future<void> _initializeDeferredServices() async {
  final dataTasks = Future.wait<void>([
    _runStartupTask('credits', () async {
      await dataService.initCredits();
      debugPrint(
        '[App] User Credits Initialized: ${dataService.userCredits.value}',
      );
    }),
    _runStartupTask('daily streak', () async {
      final streakData = await dataService.initStreak();
      debugPrint('[App] Daily Streak: ${streakData['current_streak']} days');
    }),
  ]);
  await dataTasks;

  // Initialize core services in correct order via orchestrator
  await _runStartupTask('core services orchestrator', () async {
    await CoreServicesOrchestrator().initialize();
  });

  await _runStartupTask('AI agent service', () async {
    await aiAgentService.initialize();
  });

  await _runStartupTask('notification transaction service', () async {
    final notifService = NotificationTransactionService();
    if (await notifService.isListenerEnabled()) {
      await notifService.startListening();
      debugPrint('[App] Notification transaction listener auto-started');
    }
  });

  debugPrint('[App] [OK] All startup services initialized');
}

Future<void> _runStartupTask(
  String taskName,
  Future<void> Function() task, {
  Duration timeout = const Duration(seconds: 8),
}) async {
  try {
    await task().timeout(timeout);
  } on TimeoutException {
    debugPrint('[App] [WARN] Startup task timed out: $taskName');
  } catch (error, stackTrace) {
    debugPrint('[App] [WARN] Startup task failed: $taskName ($error)');
    debugPrint('$stackTrace');
  }
}

class VittApp extends StatefulWidget {
  const VittApp({super.key});

  @override
  State<VittApp> createState() => _VittAppState();
}

class _VittAppState extends State<VittApp> with WidgetsBindingObserver {
  Timer? _inactivityTimer;
  static const Duration _sessionTimeout = Duration(minutes: 3);
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startInactivityTimer();
  }


  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _inactivityTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _startInactivityTimer();
    } else if (state == AppLifecycleState.resumed) {
      _resetInactivityTimer();
      // Auto-start notification listener & flush buffered transactions if access is enabled
      final notifService = NotificationTransactionService();
      notifService.isListenerEnabled().then((enabled) {
        if (enabled) {
          notifService.startListening();
          notifService.syncBufferedNotifications();
        }
      });
    }
  }

  void _startInactivityTimer() {
    _inactivityTimer?.cancel();
    _inactivityTimer = Timer(_sessionTimeout, _onSessionTimeout);
  }

  void _resetInactivityTimer() {
    _inactivityTimer?.cancel();
    _startInactivityTimer();
  }

  void _onSessionTimeout() {
    if (!mounted) return;
    debugPrint('[App] Session timed out after ${_sessionTimeout.inMinutes} minutes of inactivity');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: LocaleService.instance,
      builder: (context, _) {
        return ValueListenableBuilder<ThemeMode>(
          valueListenable: themeModeNotifier,
          builder: (context, themeMode, child) {
            return MaterialApp(
              title: 'VITT',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: themeMode,
              locale: LocaleService.instance.locale,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (context, child) {
                final mediaQuery = MediaQuery.of(context);
                final currentScale = mediaQuery.textScaler.scale(1.0);
                final clampedScale = currentScale.clamp(0.85, 2.0).toDouble();
                return GestureDetector(
                  onTap: _resetInactivityTimer,
                  onPanDown: (_) => _resetInactivityTimer(),
                  child: _BudgetAlertGate(
                    child: MediaQuery(
                      data: mediaQuery.copyWith(
                        textScaler: TextScaler.linear(clampedScale),
                      ),
                      child: child ?? const SizedBox.shrink(),
                    ),
                  ),
                );
              },
              home: _buildHome(),
            );
          },
        );
      },
    );
  }

  Widget _buildHome() {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 550),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: _showSplash
          ? VittSplashScreen(
              key: const ValueKey('splash_screen'),
              onInitializationComplete: () {
                if (mounted) {
                  setState(() {
                    _showSplash = false;
                  });
                }
              },
            )
          : const AuthWrapper(
              key: ValueKey('main_auth_wrapper'),
              child: MainNavigationShell(),
            ),
    );
  }

}

/// Main navigation shell with bottom navigation
class MainNavigationShell extends StatefulWidget {
  // ignore: library_private_types_in_public_api
  static final GlobalKey<_MainNavigationShellState> globalKey = GlobalKey<_MainNavigationShellState>();
  const MainNavigationShell({super.key});

  static void switchTab(BuildContext context, int index) {
    final state = context.findAncestorStateOfType<_MainNavigationShellState>() ?? globalKey.currentState;
    if (state != null) {
      state.setSelectedIndex(index);
    }
  }

  static void startTour(BuildContext context) {
    final state = context.findAncestorStateOfType<_MainNavigationShellState>();
    if (state != null) {
      state.startAppTour();
    }
  }

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _selectedIndex = 0;
  bool _showAppTour = false;

  void setSelectedIndex(int index) {
    if (_selectedIndex != index) {
      HapticFeedback.selectionClick();
    }
    setState(() {
      _selectedIndex = index;
    });
  }


  void startAppTour() {
    setState(() {
      _selectedIndex = 0;
      _showAppTour = true;
    });
  }

  final List<Widget> _screens = const [
    SovereignHome(),
    SovereignTransactions(),
    SovereignSplitLend(),
    ChatScreen(),
    SovereignAnalyticsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    _checkAppTour();
  }

  Future<void> _checkAppTour() async {
    final prefs = await SharedPreferences.getInstance();
    final tourCompleted = prefs.getBool('app_tour_completed') ?? false;
    if (!tourCompleted) {
      if (mounted) {
        setState(() {
          _showAppTour = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isWideLayout =
        MediaQuery.of(context).size.width >= ResponsiveUtils.tabletBreakpoint;

    Widget mainShell;
    if (isWideLayout) {
      mainShell = Scaffold(
        body: Row(
          children: [
            SafeArea(
              child: NavigationRail(
                selectedIndex: _selectedIndex.clamp(0, 4),
                onDestinationSelected: (index) =>
                    setState(() => _selectedIndex = index),
                labelType: NavigationRailLabelType.all,
                destinations: const [
                  NavigationRailDestination(
                    icon: Icon(Icons.dashboard_outlined),
                    selectedIcon: Icon(Icons.dashboard_rounded),
                    label: Text('Home'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.receipt_long_outlined),
                    selectedIcon: Icon(Icons.receipt_long_rounded),
                    label: Text('Transactions'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.call_split_outlined),
                    selectedIcon: Icon(Icons.call_split_rounded),
                    label: Text('Split & Khata'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.auto_awesome_outlined),
                    selectedIcon: Icon(Icons.auto_awesome_rounded),
                    label: Text('AI Advisor'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.insights_outlined),
                    selectedIcon: Icon(Icons.insights_rounded),
                    label: Text('Analysis'),
                  ),
                ],
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: _buildBodyWithDownloadBanner(_buildAnimatedBody())),
          ],
        ),
      );
    } else {
      mainShell = Scaffold(
        body: _buildBodyWithDownloadBanner(_buildAnimatedBody()),
        bottomNavigationBar: Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          height: 64,
          decoration: BoxDecoration(
            color: SovereignTheme.getCardBg(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: SovereignTheme.getBorder(context), width: 0.8),
            boxShadow: [
              BoxShadow(
                color: SovereignTheme.deepForest.withValues(alpha: 0.06),
                blurRadius: 20,
                spreadRadius: -2,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildNavItem(0, Icons.dashboard_outlined, Icons.dashboard_rounded, 'Home', isDark),
              _buildNavItem(1, Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Transact', isDark),
              _buildNavItem(2, Icons.call_split_outlined, Icons.call_split_rounded, 'Split', isDark),
              _buildNavItem(3, Icons.auto_awesome_outlined, Icons.auto_awesome_rounded, 'AI', isDark),
              _buildNavItem(4, Icons.insights_outlined, Icons.insights_rounded, 'Analysis', isDark),
            ],
          ),
        ),
      );
    }

    return Stack(
      children: [
        mainShell,
        if (_showAppTour)
          AppTourOverlay(
            currentTabIndex: _selectedIndex,
            onTabChanged: setSelectedIndex,
            onTourDismissed: () {
              setState(() {
                _showAppTour = false;
              });
            },
          ),
      ],
    );
  }


  Widget _buildBodyWithDownloadBanner(Widget body) {
    return body;
  }

  Widget _buildAnimatedBody() {
    return AnimatedRangoliBackground(
      opacity: 0.038,
      child: FadeIndexedStack(
        index: _selectedIndex,
        children: _screens,
      ),
    );
  }

  Widget _buildNavItem(
    int index,
    IconData icon,
    IconData selectedIcon,
    String label,
    bool isDark,
  ) {
    final isSelected = _selectedIndex == index;
    final activeColor = SovereignTheme.deepForest;
    final inactiveColor = SovereignTheme.ashGrey;

    return Expanded(
      child: InteractiveBounce(
        scaleFactor: 0.92,
        onTap: () => setSelectedIndex(index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isSelected
                    ? activeColor.withValues(alpha: isDark ? 0.12 : 0.10)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: AnimatedScale(
                scale: isSelected ? 1.10 : 1.0,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                child: Icon(
                  isSelected ? selectedIcon : icon,
                  color: isSelected ? activeColor : inactiveColor,
                  size: 21,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 10,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                color: isSelected ? activeColor : inactiveColor,
              ),
            ),
            const SizedBox(height: 2),
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutBack,
              width: isSelected ? 4 : 0,
              height: isSelected ? 4 : 0,
              decoration: BoxDecoration(
                color: activeColor,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Listens for budget threshold alerts and shows them as SnackBars
class _BudgetAlertGate extends StatefulWidget {
  final Widget child;
  const _BudgetAlertGate({required this.child});

  @override
  State<_BudgetAlertGate> createState() => _BudgetAlertGateState();
}

class _BudgetAlertGateState extends State<_BudgetAlertGate> {
  StreamSubscription<Map<String, dynamic>>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = budgetAlertController.stream.listen((alert) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(alert['message'] as String? ?? 'Budget alert'),
          backgroundColor: Colors.orange.shade800,
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'View',
            textColor: Colors.white,
            onPressed: () {
              MainNavigationShell.switchTab(context, 1);
            },
          ),
        ),
      );
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
