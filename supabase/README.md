# Integração Supabase (Opcional — Pronta para Conectar)

Por padrão, o NutriHub roda **100% offline-first** usando SQLite (`Drift + FTS5`) e chaves `UUIDv7` geradas no cliente.

Quando você criar seu projeto no Supabase e quiser ativar a sincronização na nuvem:

1. **Aplique as migrations em ordem** no SQL Editor do Supabase (ou via Supabase CLI):
   - `supabase/migrations/0001_module0_foundation.sql`: tabelas `privacy_consents` e `diagnostic_entries` com **Row Level Security (RLS)** estrita (`auth.uid() = user_id`) e a função LGPD `delete_my_account_data()`.
   - `supabase/migrations/0002_module1_profile_goals.sql`: tabelas `user_profiles` (perfil fisiológico) e `nutrition_targets_history` (vigências de metas, append-only) com RLS, e atualização de `delete_my_account_data()` para apagá-las também.
   - `supabase/migrations/0003_module3_meal_diary.sql`: diário alimentar — `meal_slots` (refeições do usuário), `meal_entries` (itens com snapshot nutricional), `favorite_foods` e `favorite_meals` (combos), todos com RLS por dono, e nova versão de `delete_my_account_data()`. Também cria `food_products`, cache compartilhado de produtos por código de barras (leitura para autenticados, inserção só da própria contribuição, sem UPDATE: a primeira gravação vale). O catálogo TACO e a frequência de uso (`food_usage`) ficam só no aparelho.

2. **Execute ou compile o app passando as variáveis de ambiente**:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://SEU-PROJETO.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=SUA_CHAVE_PUBLISHABLE
```

> Compatibilidade: `--dart-define=SUPABASE_ANON_KEY=...` também é aceito como fallback caso seu painel exiba o nome legado.

Sem essas variáveis, `SupabaseConfig.fromEnvironment().isConfigured` retorna `false` e o app mantém todas as escritas enfileiradas em `sync_outbox` no SQLite local.
