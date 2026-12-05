import 'dart:async';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/widgets/fade_indexed_stack.dart';
import 'core/widgets/app_tour_overlay.dart';
import 'core/widgets/interactive_haptic_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'core/widgets/app_security_gate.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/sovereign_theme.dart';
import 'core/widgets/vitt_design.dart';
import 'core/widgets/sovereign_app_logo.dart';
import 'core/services/interaction_preferences.dart';
import 'features/plan/plan_screen.dart';
import 'features/profile/profile_screen.dart';
import 'core/providers/locale_provider.dart';
import 'l10n/app_localizations.dart';
import 'core/services/auth_service.dart';

import 'features/auth/auth_wrapper.dart';
import 'features/dashboard/sovereign_home.dart';
import 'features/transactions/sovereign_transactions.dart';
import 'features/ai_advisor/chat_screen.dart';

import 'core/services/notification_transaction_service.dart';
import 'core/services/data_service.dart';
import 'core/services/database_helper.dart';
import 'core/services/app_lock_service.dart';
import 'core/widgets/vitt_splash_screen.dart';
import 'core/utils/responsive_utils.dart';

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
  if (kReleaseMode) debugPrint = (String? message, {int? wrapWidth}) {};

  GoogleFonts.config.allowRuntimeFetching = false;
  await InteractionPreferences.instance.initialize();

  // Initialize auth & app lock service (defaults to biometric/password unlock active)
  authService = AuthService();
  await appLockService.initialize();

  runApp(const VittApp());

  // Schedule non-critical startup work after the first frame.
  _scheduleDeferredServicesInitialization();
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
      unawaited(
        DatabaseHelper().checkpointIfOpen().catchError((Object _) {
          debugPrint('[Database] Background checkpoint deferred');
        }),
      );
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
    debugPrint(
      '[App] Session timed out after ${_sessionTimeout.inMinutes} minutes of inactivity',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        LocaleService.instance,
        InteractionPreferences.instance,
      ]),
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
                return GestureDetector(
                  onTap: _resetInactivityTimer,
                  onPanDown: (_) => _resetInactivityTimer(),
                  child: _BudgetAlertGate(
                    child: MediaQuery(
                      data: mediaQuery.copyWith(
                        disableAnimations:
                            mediaQuery.disableAnimations ||
                            mediaQuery.accessibleNavigation ||
                            InteractionPreferences.instance.reduceMotion,
                      ),
                      child: AppSecurityGate(
                        child: child ?? const SizedBox.shrink(),
                      ),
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
    return Builder(
      builder: (context) => AnimatedSwitcher(
        duration: AppMotion.duration(context, AppMotion.reveal),
        transitionBuilder: (child, animation) =>
            child.key == const ValueKey('splash_screen')
            ? IgnorePointer(
                child: FadeTransition(opacity: animation, child: child),
              )
            : child,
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
      ),
    );
  }
}

/// Main navigation shell with bottom navigation
class MainNavigationShell extends StatefulWidget {
  // ignore: library_private_types_in_public_api
  static final GlobalKey<_MainNavigationShellState> globalKey =
      GlobalKey<_MainNavigationShellState>();
  const MainNavigationShell({super.key});

  static void switchTab(BuildContext context, int index) {
    final state =
        context.findAncestorStateOfType<_MainNavigationShellState>() ??
        globalKey.currentState;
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
      HapticHelper.selection();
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
    PlanScreen(),
    ChatScreen(),
    ProfileScreen(),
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
    final isWideLayout =
        MediaQuery.sizeOf(context).width >= ResponsiveUtils.tabletBreakpoint;
    final language = Localizations.localeOf(context).languageCode;
    final labels = switch (language) {
      'hi' => ['होम', 'लेनदेन', 'योजना', 'सलाहकार', 'सेटिंग्स'],
      'ta' => ['முகப்பு', 'பரிவர்த்தனைகள்', 'திட்டம்', 'ஆலோசகர்', 'அமைப்புகள்'],
      'te' => ['హోమ్', 'లావాదేవీలు', 'ప్రణాళిక', 'సలహాదారు', 'సెట్టింగ్‌లు'],
      _ => ['Home', 'Transactions', 'Plan', 'Advisor', 'Settings'],
    };
    const icons = [
      Icons.home_outlined,
      Icons.receipt_long_outlined,
      Icons.pie_chart_outline,
      Icons.chat_bubble_outline,
      Icons.settings_outlined,
    ];
    final mainShell = Scaffold(
      body: isWideLayout
          ? Row(
              children: [
                SafeArea(
                  child: NavigationRail(
                    leading: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: SovereignAppLogo(size: 44),
                    ),
                    groupAlignment: -0.6,
                    selectedIndex: _selectedIndex,
                    onDestinationSelected: setSelectedIndex,
                    labelType: NavigationRailLabelType.all,
                    destinations: [
                      for (var i = 0; i < labels.length; i++)
                        NavigationRailDestination(
                          icon: Icon(icons[i]),
                          selectedIcon: Icon(icons[i]),
                          label: Text(labels[i]),
                        ),
                    ],
                  ),
                ),
                VerticalDivider(
                  width: 1,
                  color: SovereignTheme.getBorder(context),
                ),
                Expanded(child: _buildAnimatedBody()),
              ],
            )
          : _buildAnimatedBody(),
      bottomNavigationBar: isWideLayout
          ? null
          : VittNavigationBar(
              selectedIndex: _selectedIndex,
              onSelected: setSelectedIndex,
              labels: labels,
              icons: icons,
            ),
    );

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

  Widget _buildAnimatedBody() => FadeIndexedStack(
    index: _selectedIndex,
    children: _screens,
  );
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
