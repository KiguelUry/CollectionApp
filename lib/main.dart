import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'screens/login_screen.dart';
import 'screens/reset_password_screen.dart';
import 'screens/category_selection_screen.dart';
import 'screens/friends_screen.dart';
import 'screens/friend_collection_screen.dart';
import 'services/profile_cache_service.dart';
import 'services/social_directory_cache.dart';
import 'screens/settings_screen.dart';
import 'screens/splash_screen.dart';
import 'config/app_env.dart';
import 'config/app_brand.dart';
import 'package:flutter/services.dart';
import 'services/discogs_token_store.dart';
import 'services/parties_v2_test_store.dart';
import 'services/image_resume_service.dart';
import 'services/settings_service.dart';
import 'services/web_update_checker.dart';
import 'navigation/app_route_observer.dart';
import 'navigation/paloma_web_back.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  PalomaWebBack.install();
  if (kIsWeb) {
    final cache = PaintingBinding.instance.imageCache;
    cache.maximumSize = 2500;
    cache.maximumSizeBytes = 256 << 20;
  }
  // Barre système (heure / batterie) : plus de mauve Material par défaut.
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Color(0xFF121212),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  ImageResumeService.instance.start();

  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {
    // Web : assets/.env parfois absent ; repli AppEnv.
  }

  // Avant runApp : évite LocaleDataException sur DateFormat('…', 'fr_FR')
  // dès le 1er écran post-login (notifications, historique, etc.).
  await initializeDateFormatting('fr_FR');

  // Seul await bloquant restant avant le 1er frame : Supabase (auth session).
  await Supabase.initialize(
    url: AppEnv.supabaseUrl,
    publishableKey: AppEnv.supabaseAnonKey,
  );

  // UI immédiate (splash) — le reste en arrière-plan.
  runApp(const MyApp());

  // Prefs + cache profil hors du chemin critique du 1er rendu.
  unawaited(Future(() async {
    await DiscogsTokenStore.load();
    await PartiesV2TestStore.load();
    await SettingsService.instance.load();
    if (Supabase.instance.client.auth.currentUser != null) {
      unawaited(SocialDirectoryCache.instance.warm());
    }
  }));
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _settings = SettingsService.instance;
  final _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    _settings.addListener(_rebuild);
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (data.session != null) {
        unawaited(SocialDirectoryCache.instance.warm());
        // Pas de MetadataPurgeService au login : upsert 403 + DB déjà propre.
      }
      if (data.event == AuthChangeEvent.passwordRecovery) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _navigatorKey.currentState?.pushNamedAndRemoveUntil(
            '/reset-password',
            (_) => false,
          );
        });
      }
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _settings.removeListener(_rebuild);
    if (kIsWeb) WebUpdateChecker.instance.dispose();
    super.dispose();
  }

  void _rebuild() => setState(() {});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      title: kAppDisplayName,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: _settings.themeMode,
      locale: const Locale('fr', 'FR'),
      supportedLocales: const [
        Locale('fr', 'FR'),
        Locale('en'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      navigatorObservers: [appRouteObserver, PalomaWebBack.observer],
      builder: (context, child) {
        if (kIsWeb) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            WebUpdateChecker.instance.start(context);
          });
        }
        return child ?? const SizedBox.shrink();
      },
      home: const SplashScreen(),
      routes: {
        '/categories': (context) => const CategorySelectionScreen(),
        '/groups': (context) => const FriendsScreen(initialTab: 1),
        '/friends': (context) => const FriendsScreen(),
        '/profile': (context) => const _OwnProfileRoute(),
        '/settings': (context) => const SettingsScreen(),
        '/login': (context) => const LoginScreen(),
        '/reset-password': (context) => const ResetPasswordScreen(),
      },
    );
  }
}

class _OwnProfileRoute extends StatelessWidget {
  const _OwnProfileRoute();

  @override
  Widget build(BuildContext context) {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    final profile = ProfileCacheService.instance.profile;
    if (uid == null) return const LoginScreen();
    return FriendCollectionScreen(
      profileId: uid,
      username: profile?.username ?? 'Moi',
      avatarUrl: profile?.avatarUrl,
      accentColor: profile?.accentColor,
      shareCollections: true,
    );
  }
}
