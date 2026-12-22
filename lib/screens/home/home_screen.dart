import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';

import '../../models/match.dart';
import '../../providers/auth_provider.dart';
import '../../providers/match_provider.dart';
import '../../providers/tournament_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<MatchProvider>().loadAllMatches();
      context.read<TournamentProvider>().loadAllTournaments();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final matchProvider = context.watch<MatchProvider>();
    final tournamentProvider = context.watch<TournamentProvider>();

    final allMatches = matchProvider.matches;
    final incompleteMatches =
        allMatches.where((m) => !m.isMatchComplete).toList();
    final completedMatches =
        allMatches.where((m) => m.isMatchComplete).take(5).toList();
    final activeTournaments =
        tournamentProvider.tournaments.where((t) => !t.isComplete).toList();

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(
              Icons.sports_cricket_rounded,
              color: theme.brightness == Brightness.dark
                  ? AppColors.accent
                  : Colors.white,
              size: 28,
            ),
            const SizedBox(width: 10),
            const Text('CricScores'),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(
              matchProvider.isDarkMode
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
            ),
            tooltip: matchProvider.isDarkMode
                ? 'Switch to Light Mode'
                : 'Switch to Dark Mode',
            onPressed: () => matchProvider.toggleTheme(),
          ),
          IconButton(
            icon: const Icon(Icons.settings_rounded),
            tooltip: 'Settings',
            onPressed: () => Navigator.pushNamed(context, '/settings'),
          ),
          const _AccountButton(),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // -- Action Grid --
            _buildActionGrid(context),
            const SizedBox(height: 24),

            // -- Resume Match Section --
            if (incompleteMatches.isNotEmpty) ...[
              _buildSectionHeader(
                context,
                title: 'Resume Match',
                icon: Icons.play_circle_outline_rounded,
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 140,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: incompleteMatches.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    return _ResumeMatchCard(match: incompleteMatches[index]);
                  },
                ),
              ),
              const SizedBox(height: 24),
            ],

            // -- Recent Matches --
            if (completedMatches.isNotEmpty) ...[
              _buildSectionHeader(
                context,
                title: 'Recent Matches',
                icon: Icons.history_rounded,
                onSeeAll: () =>
                    Navigator.pushNamed(context, '/match-history'),
              ),
              const SizedBox(height: 8),
              ...completedMatches.map(
                (match) => _RecentMatchCard(match: match),
              ),
              const SizedBox(height: 24),
            ],

            // -- Active Tournaments --
            if (activeTournaments.isNotEmpty) ...[
              _buildSectionHeader(
                context,
                title: 'Active Tournaments',
                icon: Icons.emoji_events_rounded,
                onSeeAll: () =>
                    Navigator.pushNamed(context, '/create-tournament'),
              ),
              const SizedBox(height: 8),
              ...activeTournaments.map(
                (tournament) => Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          colorScheme.primary.withValues(alpha: 0.15),
                      child: Icon(
                        Icons.emoji_events_rounded,
                        color: colorScheme.primary,
                      ),
                    ),
                    title: Text(
                      tournament.name,
                      style: theme.textTheme.titleSmall,
                    ),
                    subtitle: Text(
                      '${tournament.teams.length} teams  |  '
                      '${tournament.matches.where((m) => m.isMatchComplete).length}'
                      '/${tournament.matches.length} matches played',
                      style: theme.textTheme.bodySmall,
                    ),
                    trailing:
                        const Icon(Icons.chevron_right_rounded, size: 20),
                    onTap: () => Navigator.pushNamed(
                      context,
                      '/tournament-details',
                      arguments: tournament.id,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],

            // -- Empty state --
            if (allMatches.isEmpty && activeTournaments.isEmpty)
              _buildEmptyState(context),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.pushNamed(context, '/match-setup'),
        backgroundColor: AppColors.accent,
        foregroundColor: Colors.black87,
        icon: const Icon(Icons.sports_cricket_rounded),
        label: const Text('New Match'),
      ),
    );
  }

  Widget _buildActionGrid(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    // Three columns on a tablet; two on a phone. The aspect ratio is relaxed
    // on narrow screens so a long label like "Join on Wi-Fi" has room instead
    // of being clipped.
    final columns = width >= 600 ? 3 : 2;
    final ratio = width < 340
        ? 1.15
        : width < 400
            ? 1.30
            : 1.45;

    return GridView.count(
      crossAxisCount: columns,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: ratio,
      children: [
        _ActionCard(
          icon: Icons.sports_cricket_rounded,
          label: 'New Match',
          gradient: const [AppColors.primary, AppColors.primaryLight],
          onTap: () => Navigator.pushNamed(context, '/match-setup'),
        ),
        _ActionCard(
          icon: Icons.emoji_events_rounded,
          label: 'Tournament',
          gradient: const [Color(0xFFC7A500), Color(0xFFFFD600)],
          iconColor: Colors.black87,
          labelColor: Colors.black87,
          onTap: () => Navigator.pushNamed(context, '/create-tournament'),
        ),
        _ActionCard(
          icon: Icons.history_rounded,
          label: 'Match History',
          gradient: const [Color(0xFF1565C0), Color(0xFF2196F3)],
          onTap: () => Navigator.pushNamed(context, '/match-history'),
        ),
        _ActionCard(
          icon: Icons.smart_toy_rounded,
          label: 'Chatbot',
          gradient: const [Color(0xFF7B1FA2), Color(0xFF9C27B0)],
          onTap: () => Navigator.pushNamed(context, '/chatbot'),
        ),
        // Internet viewing: join with the match key from anywhere.
        _ActionCard(
          icon: Icons.podcasts_rounded,
          label: 'Watch Live',
          gradient: const [Color(0xFFE65100), Color(0xFFFF9800)],
          onTap: () => Navigator.pushNamed(context, '/watch-live'),
        ),
        // Same-Wi-Fi viewing, kept for grounds with no mobile signal.
        _ActionCard(
          icon: Icons.wifi_rounded,
          label: 'Join on Wi-Fi',
          gradient: const [Color(0xFF455A64), Color(0xFF78909C)],
          onTap: () => Navigator.pushNamed(context, '/join-live'),
        ),
        _ActionCard(
          icon: Icons.groups_rounded,
          label: 'Teams',
          gradient: const [Color(0xFF00695C), Color(0xFF009688)],
          onTap: () => Navigator.pushNamed(context, '/create-team'),
        ),
      ],
    );
  }

  Widget _buildSectionHeader(
    BuildContext context, {
    required String title,
    required IconData icon,
    VoidCallback? onSeeAll,
  }) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Text(title, style: theme.textTheme.titleMedium),
        const Spacer(),
        if (onSeeAll != null)
          TextButton(
            onPressed: onSeeAll,
            child: const Text('See All'),
          ),
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Column(
          children: [
            Icon(
              Icons.sports_cricket_rounded,
              size: 72,
              color: theme.colorScheme.primary.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              'No matches yet',
              style: theme.textTheme.titleLarge?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tap "New Match" to start scoring your first game!',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Action Card Widget
// ---------------------------------------------------------------------------

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final List<Color> gradient;
  final Color iconColor;
  final Color labelColor;
  final VoidCallback onTap;

  const _ActionCard({
    required this.icon,
    required this.label,
    required this.gradient,
    this.iconColor = Colors.white,
    this.labelColor = Colors.white,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: AppTheme.cardBorderRadius,
      clipBehavior: Clip.antiAlias,
      elevation: 2,
      shadowColor: Colors.black26,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: gradient,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 32, color: iconColor),
                const SizedBox(height: 10),
                // Flexible + ellipsis so a long label on a narrow phone wraps
                // to a second line rather than overflowing the card.
                Flexible(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: labelColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Resume Match Card Widget (horizontal scroll)
// ---------------------------------------------------------------------------

class _ResumeMatchCard extends StatelessWidget {
  final CricketMatch match;

  const _ResumeMatchCard({required this.match});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final String team1Name = match.team1.name;
    final String team2Name = match.team2.name;

    final int runs = match.currentInnings == 1
        ? match.innings1Runs
        : match.innings2Runs;
    final int wickets = match.currentInnings == 1
        ? match.innings1Wickets
        : match.innings2Wickets;
    final int ballCount = match.currentInnings == 1
        ? match.innings1Overs
        : match.innings2Overs;
    final overs = ballCount ~/ 6;
    final balls = ballCount % 6;
    final scoreText = '$runs/$wickets ($overs.$balls ov)';

    final battingTeamName =
        match.battingTeam?.id == match.team1.id ? team1Name : team2Name;

    return SizedBox(
      width: 220,
      child: Material(
        borderRadius: AppTheme.cardBorderRadius,
        clipBehavior: Clip.antiAlias,
        elevation: 2,
        shadowColor: Colors.black26,
        color: isDark ? AppColors.cardDarkElevated : AppColors.cardLight,
        child: InkWell(
          onTap: () {
            context.read<MatchProvider>().loadMatch(match.id);
            Navigator.pushNamed(context, '/scoring', arguments: match.id);
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Innings indicator
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Innings ${match.currentInnings}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.warning,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '$team1Name vs $team2Name',
                  style: theme.textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '$battingTeamName: $scoreText',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  height: 32,
                  child: ElevatedButton(
                    onPressed: () {
                      context.read<MatchProvider>().loadMatch(match.id);
                      Navigator.pushNamed(
                          context, '/scoring', arguments: match.id);
                    },
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('Resume'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Recent Match Card Widget
// ---------------------------------------------------------------------------

class _RecentMatchCard extends StatelessWidget {
  final CricketMatch match;

  const _RecentMatchCard({required this.match});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dateStr = DateFormat('dd MMM yyyy').format(match.createdAt);

    final String team1Score = _formatScore(
      match.innings1Runs,
      match.innings1Wickets,
      match.innings1Overs,
    );
    final String team2Score = _formatScore(
      match.innings2Runs,
      match.innings2Wickets,
      match.innings2Overs,
    );

    // Determine which team batted first
    final String firstBatName = match.battingTeam?.id == match.team1.id
        ? match.team1.name
        : match.team2.name;
    final String secondBatName = match.battingTeam?.id == match.team1.id
        ? match.team2.name
        : match.team1.name;
    final String firstBatScore =
        match.battingTeam?.id == match.team1.id ? team1Score : team2Score;
    final String secondBatScore =
        match.battingTeam?.id == match.team1.id ? team2Score : team1Score;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: AppTheme.cardBorderRadius,
        onTap: () => Navigator.pushNamed(
          context,
          '/scorecard',
          arguments: match,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row: date + status
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(dateStr, style: theme.textTheme.labelSmall),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Completed',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.success,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Team scores
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          firstBatName,
                          style: theme.textTheme.titleSmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          firstBatScore,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      'vs',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          secondBatName,
                          style: theme.textTheme.titleSmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          secondBatScore,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // Result
              if (match.result != null && match.result!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  match.result!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _formatScore(int runs, int wickets, int ballCount) {
    final overs = ballCount ~/ 6;
    final balls = ballCount % 6;
    return '$runs/$wickets ($overs.$balls ov)';
  }
}


/// Account menu in the home app bar.
///
/// Hidden entirely when this build has no backend configured, so a local-only
/// build shows no sign of an account system that cannot work.
class _AccountButton extends StatelessWidget {
  const _AccountButton();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.status != AuthStatus.signedIn) return const SizedBox.shrink();

    final initial = auth.greetingName.isNotEmpty
        ? auth.greetingName.characters.first.toUpperCase()
        : '?';

    return PopupMenuButton<String>(
      tooltip: 'Account',
      offset: const Offset(0, 48),
      icon: CircleAvatar(
        radius: 14,
        backgroundColor: AppColors.accent,
        child: Text(
          initial,
          style: const TextStyle(
            color: AppColors.primaryDark,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                auth.greetingName,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (auth.user != null)
                Text(
                  '@${auth.user!.username}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: 'signout',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.logout_rounded),
            title: Text('Sign out'),
          ),
        ),
      ],
      onSelected: (value) async {
        if (value != 'signout') return;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Sign out?'),
            content: const Text(
              'Your matches stay saved on this phone. You will need your '
              'username and password to sign back in.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Sign out'),
              ),
            ],
          ),
        );
        if (confirmed != true || !context.mounted) return;
        await context.read<AuthProvider>().signOut();
      },
    );
  }
}
