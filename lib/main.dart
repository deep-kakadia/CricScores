import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/app_config.dart';
import 'providers/auth_provider.dart';
import 'screens/auth/auth_gate.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/signup_screen.dart';

import 'providers/match_provider.dart';
import 'providers/tournament_provider.dart';
import 'providers/lan_provider.dart';
import 'providers/live_provider.dart';
import 'screens/live/join_match_screen.dart';
import 'screens/settings/settings_screen.dart';
import 'screens/home/home_screen.dart';
import 'screens/home/match_history_screen.dart';
import 'screens/match_setup/create_team_screen.dart';
import 'screens/match_setup/match_setup_screen.dart';
import 'screens/match_setup/playing_xi_screen.dart';
import 'screens/match_setup/toss_screen.dart';
import 'screens/scoring/scoring_screen.dart';
import 'screens/scorecard/scorecard_screen.dart';
import 'screens/scorecard/player_profile_screen.dart';
import 'screens/home/join_live_screen.dart';
import 'screens/tournament/create_tournament_screen.dart';
import 'screens/tournament/tournament_details_screen.dart';
import 'screens/tournament/points_table_screen.dart';
import 'screens/chatbot/chatbot_screen.dart';
import 'models/match.dart';
import 'models/player.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';
import 'theme/palette_scope.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Only start Supabase when this build was given credentials. Without them
  // the app runs fully local, exactly as it did before accounts existed —
  // missing configuration must never be able to brick the app.
  if (AppConfig.isSupabaseConfigured) {
    try {
      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        anonKey: AppConfig.supabaseAnonKey,
        // Restores the stored session from disk; no network needed.
        authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: true,
        ),
      );
    } catch (e) {
      // A bad URL or no connection at launch must not stop the app from
      // opening — local scoring has to keep working regardless.
      debugPrint('Supabase init failed, continuing offline: $e');
    }
  }

  // Read the saved theme first, so the app never opens in the wrong one.
  final matches = MatchProvider();
  await matches.loadPreferences();
  runApp(CricScoresApp(matches: matches));
}

/// Shown instead of crashing when a route is pushed without the argument it
/// needs (e.g. from a stale deep link or a restored navigation stack).
class _MissingArgumentScreen extends StatelessWidget {
  const _MissingArgumentScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Not available')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            "This screen couldn't be opened because the match or player it "
            'needs is no longer available.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}

class CricScoresApp extends StatelessWidget {
  const CricScoresApp({super.key, this.matches});

  final MatchProvider? matches;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => matches ?? MatchProvider()),
        ChangeNotifierProvider(create: (_) => TournamentProvider()),
        ChangeNotifierProvider(create: (_) => LanProvider()),
        ChangeNotifierProvider(create: (_) => LiveProvider()),
      ],
      child: Consumer<MatchProvider>(
        builder: (context, matchProvider, _) {
          AppColors.isDark = matchProvider.isDarkMode;
          return MaterialApp(
            title: 'CricScores',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode:
                matchProvider.isDarkMode ? ThemeMode.dark : ThemeMode.light,
            themeAnimationDuration: Duration.zero,
            builder: (context, child) => PaletteScope(child: child!),
            home: const AuthGate(),
            routes: {
              '/home': (context) => const HomeScreen(),
              '/login': (context) => const LoginScreen(),
              '/signup': (context) => const SignUpScreen(),
              '/create-team': (context) => const CreateTeamScreen(),
              '/create-tournament': (context) => const CreateTournamentScreen(),
              '/match-setup': (context) => const MatchSetupScreen(),
              '/playing-xi': (context) => const PlayingXIScreen(),
              '/toss': (context) => const TossScreen(),
              '/scoring': (context) => const ScoringScreen(),
              '/chatbot': (context) => const ChatbotScreen(),
              '/match-history': (context) => const MatchHistoryScreen(),
              '/join-live': (context) => const JoinLiveScreen(),
              '/watch-live': (context) => const JoinMatchScreen(),
              '/settings': (context) => const SettingsScreen(),
            },
            onGenerateRoute: (settings) {
              // Screens that require arguments
              if (settings.name == '/scorecard') {
                final match = settings.arguments is CricketMatch
                    ? settings.arguments as CricketMatch
                    : null;
                return MaterialPageRoute(
                  builder: (context) {
                    final resolved = match ??
                        Provider.of<MatchProvider>(context, listen: false)
                            .currentMatch;
                    // Previously `currentMatch!` — navigating here with no
                    // argument and no match in progress crashed the app.
                    if (resolved == null) return const _MissingArgumentScreen();
                    return ScorecardScreen(match: resolved);
                  },
                );
              }
              if (settings.name == '/tournament-details') {
                final tournamentId = settings.arguments as String? ?? '';
                return MaterialPageRoute(
                  builder: (context) => TournamentDetailsScreen(tournamentId: tournamentId),
                );
              }
              if (settings.name == '/points-table') {
                final tournamentId = settings.arguments as String? ?? '';
                return MaterialPageRoute(
                  builder: (context) => PointsTableScreen(tournamentId: tournamentId),
                );
              }
              if (settings.name == '/player-profile') {
                // Unchecked `as Player` used to throw on a missing or wrong
                // argument instead of failing gracefully.
                final player = settings.arguments;
                if (player is! Player) {
                  return MaterialPageRoute(
                    builder: (_) => const _MissingArgumentScreen(),
                  );
                }
                return MaterialPageRoute(
                  builder: (context) => PlayerProfileScreen(player: player),
                );
              }
              return null;
            },
          );
        },
      ),
    );
  }
}
