# Integração Supabase (Opcional — Pronta para Conectar)

Por padrão, o NutriHub roda **100% offline-first** usando SQLite (`Drift + FTS5`) e chaves `UUIDv7` geradas no cliente.

Quando você criar seu projeto no Supabase e quiser ativar a sincronização na nuvem:

1. **Aplique a migration inicial** no SQL Editor do Supabase (ou via Supabase CLI):
   - Arquivo: `supabase/migrations/0001_module0_foundation.sql`
   - Isso cria as tabelas `privacy_consents` e `diagnostic_entries` com **Row Level Security (RLS)** estrita (`auth.uid() = user_id`) e a função LGPD `delete_my_account_data()`.

2. **Execute ou compile o app passando as variáveis de ambiente**:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://SEU-PROJETO.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=SUA_CHAVE_PUBLISHABLE
```

> Compatibilidade: `--dart-define=SUPABASE_ANON_KEY=...` também é aceito como fallback caso seu painel exiba o nome legado.

Sem essas variáveis, `SupabaseConfig.fromEnvironment().isConfigured` retorna `false` e o app mantém todas as escritas enfileiradas em `sync_outbox` no SQLite local.
