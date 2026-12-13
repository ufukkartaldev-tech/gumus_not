import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:connected_notebook/features/notes/di/note_dependency_injection.dart';
import 'package:connected_notebook/core/theme/theme_provider.dart';
import 'package:connected_notebook/core/utils/shortcut_manager.dart';
import 'package:connected_notebook/features/tools/widgets/command_palette.dart';
import 'package:connected_notebook/features/notes/presentation/note_list_screen.dart';
import 'package:connected_notebook/features/graph/presentation/graph_view_screen.dart';
import 'package:connected_notebook/features/settings/presentation/settings_screen.dart';
import 'package:connected_notebook/features/splash/presentation/splash_screen.dart';
import 'package:connected_notebook/features/notes/presentation/main_screen.dart';
import 'package:connected_notebook/features/home_widget/presentation/widget_screen.dart';
import 'package:connected_notebook/features/notes/widgets/markdown_editor.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/calendar/presentation/calendar_screen.dart';
import 'package:connected_notebook/features/security/presentation/lock_screen.dart';
import 'package:connected_notebook/features/security/services/biometric_service.dart';
import 'package:connected_notebook/core/security/note_encryption_service.dart';
import 'package:connected_notebook/features/ai/providers/ai_provider.dart';
import 'package:connected_notebook/features/legal/services/terms_service.dart';
import 'package:connected_notebook/features/legal/presentation/terms_screen.dart';
import 'package:connected_notebook/features/legal/presentation/privacy_screen.dart';
import 'package:connected_notebook/features/legal/presentation/terms_acceptance_screen.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// Tracks active route to ensure security-critical screens (like /lock or /splash)
/// are not bypassed via global application shortcuts or actions.
class AppLockRouteObserver extends NavigatorObserver {
  static String? currentRoute;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    currentRoute = route.settings.name;
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    currentRoute = newRoute?.settings.name;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    currentRoute = previousRoute?.settings.name;
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('FlutterError: ${details.exceptionAsString()}');
    debugPrintStack(stackTrace: details.stack);
  };

  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 64,
                  color: Colors.red,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Uygulama başlatılırken hata oluştu',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  details.exceptionAsString(),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  };

  // Initialize Turkish locale date formatting for Calendar & date pickers
  await initializeDateFormatting('tr', null);

  // Initialize theme provider BEFORE app starts to prevent white flash
  final themeProvider = ThemeProvider();
  await themeProvider.loadTheme();
  
  final shortcutManager = AppShortcutManager();

  runApp(ConnectedNotebookApp(themeProvider: themeProvider, shortcutManager: shortcutManager));
}

class ConnectedNotebookApp extends StatefulWidget {
  final ThemeProvider themeProvider;
  final AppShortcutManager shortcutManager;

  const ConnectedNotebookApp({
    super.key,
    required this.themeProvider,
    required this.shortcutManager,
  });

  @override
  State<ConnectedNotebookApp> createState() => _ConnectedNotebookAppState();
}

class _ConnectedNotebookAppState extends State<ConnectedNotebookApp>
    with WidgetsBindingObserver {
  DateTime? _backgroundedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Only lock when actually backgrounded/hidden — NOT on transient `inactive`
    // (which fires on Windows alt-tab, FilePicker dialogs, and biometric prompts).
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgroundedAt ??= DateTime.now();
      _handleAppBackgrounded();
    } else if (state == AppLifecycleState.resumed) {
      _handleAppResumed();
    }
  }

  Future<void> _handleAppBackgrounded() async {
    final biometricService = BiometricService();
    final isLockEnabled = await biometricService.isAppLockEnabled();
    if (!isLockEnabled) return;
    final timeoutSeconds = await biometricService.getLockTimeoutSeconds();
    if (timeoutSeconds <= 0) {
      await _lockAppAndVault();
    }
  }

  Future<void> _handleAppResumed() async {
    final backgroundedAt = _backgroundedAt;
    _backgroundedAt = null;
    if (backgroundedAt == null) return;

    final biometricService = BiometricService();
    final isLockEnabled = await biometricService.isAppLockEnabled();
    if (!isLockEnabled) return;

    final timeoutSeconds = await biometricService.getLockTimeoutSeconds();
    if (timeoutSeconds > 0 &&
        DateTime.now().difference(backgroundedAt).inSeconds >= timeoutSeconds) {
      await _lockAppAndVault();
    }
  }

  Future<void> _lockAppAndVault() async {
    BiometricService.setSessionUnlocked(false);
    final navContext = navigatorKey.currentContext;
    if (navContext != null && navContext.mounted) {
      try {
        await navContext
            .read<NoteEncryptionService>()
            .lockVault(purgePersistedIfRecoverable: true);
      } catch (_) {}
    }
    final route = AppLockRouteObserver.currentRoute;
    if (route != '/lock' &&
        route != '/splash' &&
        route != '/terms-acceptance') {
      navigatorKey.currentState?.pushNamed(
        '/lock',
        arguments: const {'popOnUnlock': true},
      );
    }
  }

  LogicalKeySet _parseShortcut(String shortcutStr) {
    final parts = shortcutStr.split('+');
    bool isMeta = false;
    bool isShift = false;
    bool isAlt = false;
    bool isCtrl = false;
    LogicalKeyboardKey? mainKey;

    for (final part in parts) {
      if (part == 'meta' || part == 'cmd') {
        isMeta = true;
      } else if (part == 'ctrl') {
        isCtrl = true;
      } else if (part == 'shift') {
        isShift = true;
      } else if (part == 'alt') {
        isAlt = true;
      } else {
        // Basic mapping for alphabet keys
        if (part.length == 1) {
          final code = part.toLowerCase().codeUnitAt(0);
          mainKey = LogicalKeyboardKey(code);
        }
      }
    }

    if (mainKey == null) return LogicalKeySet(LogicalKeyboardKey.meta, LogicalKeyboardKey.keyK); // fallback

    List<LogicalKeyboardKey> keys = [];
    if (isMeta || isCtrl) {
      // In flutter, meta and ctrl are platform specific. We can just use control on windows/linux and meta on mac
      keys.add(defaultTargetPlatform == TargetPlatform.macOS ? LogicalKeyboardKey.meta : LogicalKeyboardKey.control);
    }
    if (isShift) keys.add(LogicalKeyboardKey.shift);
    if (isAlt) keys.add(LogicalKeyboardKey.alt);
    keys.add(mainKey);
    
    if (keys.length == 1) return LogicalKeySet(keys[0]);
    if (keys.length == 2) return LogicalKeySet(keys[0], keys[1]);
    if (keys.length == 3) return LogicalKeySet(keys[0], keys[1], keys[2]);
    if (keys.length == 4) return LogicalKeySet(keys[0], keys[1], keys[2], keys[3]);
    
    return LogicalKeySet(LogicalKeyboardKey.meta, LogicalKeyboardKey.keyK);
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: widget.themeProvider),
        ChangeNotifierProvider.value(value: widget.shortcutManager),
        ChangeNotifierProvider(create: (_) => AiProvider()..loadConfig()),
        ...NoteDependencyInjection.getProviders(),
      ],
      child: Consumer2<ThemeProvider, AppShortcutManager>(
        builder: (context, themeProvider, shortcutManager, child) {
          
          final Map<ShortcutActivator, Intent> shortcuts = {
            _parseShortcut(shortcutManager.customShortcuts['command_palette'] ?? 'ctrl+k'): const CommandPaletteIntent(),
            _parseShortcut(shortcutManager.customShortcuts['new_note'] ?? 'ctrl+n'): const NewNoteIntent(),
          };

          return Shortcuts(
            shortcuts: shortcuts,
            child: Actions(
              actions: {
                CommandPaletteIntent: CallbackAction<CommandPaletteIntent>(
                  onInvoke: (intent) {
                    if (!BiometricService.isSessionUnlocked) {
                      return null;
                    }
                    final route = AppLockRouteObserver.currentRoute;
                    if (route == '/lock' || route == '/splash' || route == '/terms-acceptance') {
                      return null;
                    }
                    final context = navigatorKey.currentContext;
                    if (context != null) {
                      CommandPalette.show(context);
                    }
                    return null;
                  },
                ),
                NewNoteIntent: CallbackAction<NewNoteIntent>(
                  onInvoke: (intent) {
                    if (!BiometricService.isSessionUnlocked) {
                      return null;
                    }
                    final route = AppLockRouteObserver.currentRoute;
                    if (route == '/lock' || route == '/splash' || route == '/terms-acceptance') {
                      return null;
                    }
                    final context = navigatorKey.currentContext;
                    if (context != null) {
                      if (!NoteListScreen.tryCreateNoteInDesktopWorkbench(context)) {
                        Navigator.of(context).pushNamed('/note-editor');
                      }
                    }
                    return null;
                  },
                ),
              },
              child: MaterialApp(
                title: 'GümüşNot',
                navigatorKey: navigatorKey,
                navigatorObservers: [AppLockRouteObserver()],
                debugShowCheckedModeBanner: false,
                theme: themeProvider.lightTheme,
                darkTheme: themeProvider.darkTheme,
                themeMode: themeProvider.themeMode,
                initialRoute: '/splash',
                routes: {
                  '/splash': (context) => SplashScreen(
                    onInitialized: () async {
                      final hasAccepted = await TermsService.hasAcceptedTerms();
                      if (!hasAccepted) {
                        if (context.mounted) {
                          Navigator.of(context).pushReplacementNamed('/terms-acceptance');
                        }
                        return;
                      }
                      final biometricService = BiometricService();
                      final isLockEnabled = await biometricService.isAppLockEnabled();
                      BiometricService.setSessionUnlocked(!isLockEnabled);
                      if (context.mounted) {
                        Navigator.of(context).pushReplacementNamed(isLockEnabled ? '/lock' : '/');
                      }
                    },
                  ),
                  '/terms-acceptance': (context) => const TermsAcceptanceScreen(),
                  '/terms': (context) => const TermsScreen(),
                  '/privacy': (context) => const PrivacyScreen(),
                  '/lock': (context) => const LockScreen(),
                  '/': (context) => const MainScreen(),
                  '/notes': (context) => const NoteListScreen(),
                  '/graph': (context) => const GraphViewScreen(),
                  '/settings': (context) => const SettingsScreen(),
                  '/widgets': (context) => const WidgetScreen(),
                  '/calendar': (context) => const CalendarScreen(),
                },
                onGenerateRoute: (settings) {
                  if (settings.name == '/note-editor') {
                    final note = settings.arguments as Note?;
                    return PageRouteBuilder(
                      transitionDuration: const Duration(milliseconds: 400),
                      pageBuilder: (context, animation, secondaryAnimation) =>
                          Scaffold(
                            body: MarkdownEditor(
                              note: note,
                              onSave: (savedNote) {
                                Navigator.of(context).pop();
                              },
                              onCancel: () {
                                Navigator.of(context).pop();
                              },
                            ),
                          ),
                      transitionsBuilder:
                          (context, animation, secondaryAnimation, child) {
                            return FadeTransition(opacity: animation, child: child);
                          },
                    );
                  }
                  return null;
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

