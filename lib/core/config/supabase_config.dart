/// Configuracao de conexao opcional com o Supabase.
///
/// Quando nenhuma chave e informada em compile-time via `--dart-define`,
/// o NutriHub opera em modo 100% offline-first local, mantendo todas as
/// operacoes persistidas no SQLite e enfileiradas na `sync_outbox`.
final class SupabaseConfig {
  const SupabaseConfig({
    required this.url,
    required this.publishableKey,
  });

  /// Carrega configuracao de ambiente via `--dart-define`.
  ///
  /// Aceita `SUPABASE_PUBLISHABLE_KEY` (padrao atual do SDK) ou
  /// `SUPABASE_ANON_KEY` (compatibilidade).
  factory SupabaseConfig.fromEnvironment() {
    const url = String.fromEnvironment('SUPABASE_URL');
    const publishable = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
    const legacyAnon = String.fromEnvironment('SUPABASE_ANON_KEY');
    return SupabaseConfig(
      url: url.trim(),
      publishableKey: publishable.trim().isNotEmpty
          ? publishable.trim()
          : legacyAnon.trim(),
    );
  }

  final String url;
  final String publishableKey;

  bool get isConfigured => url.isNotEmpty && publishableKey.isNotEmpty;
}
