/// Sessao autenticada localmente (com ou sem conexao com a internet).
final class AuthSession {
  const AuthSession({
    required this.userId,
    required this.email,
    required this.displayName,
    required this.authProvider,
    required this.createdAt,
  });

  final String userId;
  final String email;
  final String displayName;
  final String authProvider;
  final DateTime createdAt;

  bool get isOfflineLocal => authProvider == 'local_offline';
}
