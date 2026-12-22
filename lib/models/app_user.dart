/// A signed-in CricScores account.
///
/// Deliberately holds no credential of any kind. The password is sent straight
/// to Supabase at sign-in and never stored, logged or kept in memory by the
/// app.
class AppUser {
  /// Supabase auth user id (uuid).
  final String id;

  /// Lowercase handle the user signs in with.
  final String username;

  /// What to show in the UI. Falls back to [username].
  final String displayName;

  const AppUser({
    required this.id,
    required this.username,
    String? displayName,
  }) : displayName = displayName ?? username;

  factory AppUser.fromProfileRow(Map<String, dynamic> row) {
    final username = (row['username'] as String?)?.trim() ?? '';
    final display = (row['display_name'] as String?)?.trim();
    return AppUser(
      id: row['id'] as String,
      username: username,
      displayName: (display == null || display.isEmpty) ? username : display,
    );
  }

  AppUser copyWith({String? username, String? displayName}) => AppUser(
        id: id,
        username: username ?? this.username,
        displayName: displayName ?? this.displayName,
      );

  @override
  String toString() => 'AppUser($username)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is AppUser && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
