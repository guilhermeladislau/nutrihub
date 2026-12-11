# Integração Supabase (Opcional — Pronta para Conectar)

Por padrão, o NutriHub roda **100% offline-first** usando SQLite (`Drift + FTS5`) e chaves `UUIDv7` geradas no cliente.

Quando você criar seu projeto no Supabase e quiser ativar a sincronização na nuvem:

1. **Aplique as migrations em ordem** no SQL Editor do Supabase (ou via Supabase CLI):
   - `supabase/migrations/0001_module0_foundation.sql`: tabelas `privacy_consents` e `diagnostic_entries` com **Row Level Security (RLS)** estrita (`auth.uid() = user_id`) e a função LGPD `delete_my_account_data()`.
   - `supabase/migrations/0002_module1_profile_goals.sql`: tabelas `user_profiles` (perfil fisiológico) e `nutrition_targets_history` (vigências de metas, append-only) com RLS, e atualização de `delete_my_account_data()` para apagá-las também.
   - `supabase/migrations/0003_module3_meal_diary.sql`: diário alimentar — `meal_slots` (refeições do usuário), `meal_entries` (itens com snapshot nutricional), `favorite_foods` e `favorite_meals` (combos), todos com RLS por dono, e nova versão de `delete_my_account_data()`. Também cria `food_products`, cache compartilhado de produtos por código de barras (leitura para autenticados, inserção só da própria contribuição, sem UPDATE: a primeira gravação vale). O catálogo TACO e a frequência de uso (`food_usage`) ficam só no aparelho.
   - `supabase/migrations/0004_module4_voice.sql`: `voice_food_aliases` (memória pessoal do registro por voz: o termo falado e o alimento confirmado), com RLS por dono, e nova versão de `delete_my_account_data()`. O áudio da fala nunca é gravado em tabela ou bucket.
   - `supabase/migrations/0005_module5_body_tracking.sql`: `weight_entries` (uma pesagem por dia), `body_measurements` (circunferências) e `progress_photos` (metadados das fotos com backup ligado), todos com RLS por dono; bucket **privado** `progress-photos` (limite de 5 MB, só JPEG/PNG) com políticas por pasta `auth.uid()/`; nova versão de `delete_my_account_data()`. As fotos só vão para a nuvem se a pessoa ligar o backup no app, e os arquivos são apagados pela API do Storage antes do RPC na exclusão da conta.
   - `supabase/migrations/0006_module6_gamification.sql`: `xp_ledger` (razão imutável: id UUID v5 determinístico, `UNIQUE (user_id, event_type, reference_id)`, gatilho que bloqueia edição e teto de 300 XP por dia) e `user_ranks` (pontuação atual e melhor na escada 1–1000), ambos com RLS por dono; nova versão de `delete_my_account_data()`.
   - `supabase/migrations/0007_module7_custom_foods.sql`: `custom_foods` (alimentos personalizados, id texto `custom-<uuid>`, nutrientes por 100 g com limites de sanidade e medidas em JSONB), com RLS por dono; nova versão de `delete_my_account_data()`.

2. **(Opcional) Registro por voz — Edge Function `parse-voice-meal`**:

```bash
supabase secrets set GEMINI_API_KEY=SUA_CHAVE_DO_GOOGLE_AI_STUDIO
# Opcional: fixa um modelo. Padrão: gemini-flash-latest (alias do Flash mais recente).
supabase secrets set GEMINI_MODEL=gemini-flash-latest
supabase functions deploy parse-voice-meal
```

   - Recebe o áudio WAV 16 kHz mono em base64 (até ~45 s) ou um texto digitado, mais a hora local e as refeições do usuário, e devolve JSON estruturado (`items` com `food_query`, `quantity`, `unit`, `preparation`; `slot_key`; `day_offset`).
   - Exige JWT do usuário e confere em `privacy_consents` o consentimento de processamento efêmero por IA (`403 ai_consent_required` sem ele). O buffer de áudio vive só durante a requisição e não é logado.
   - Sem a função (ou sem internet), o app continua aceitando a refeição **digitada**, interpretada por um parser local em PT-BR.

   **(Opcional) Cadastro por foto do rótulo ou fala — Edge Function `parse-custom-food`** (usa o mesmo `GEMINI_API_KEY`):

```bash
# Opcional: modelo com visão. Padrão: gemini-2.5-flash.
supabase secrets set GEMINI_VISION_MODEL=gemini-2.5-flash
supabase functions deploy parse-custom-food
```

   - `mode: "label"` recebe a foto da tabela nutricional (JPEG/PNG/WebP até 2,5 MB, reduzida no app para 1600 px) e extrai a coluna **por porção** (porção de referência, kcal — nunca kJ —, carboidratos, proteínas, gorduras totais/saturadas, fibras e sódio); `422 no_nutrition_label` quando a foto não mostra uma tabela legível. `mode: "audio"`/`"text"` estrutura a frase ditada.
   - Mesmas garantias da voz: JWT obrigatório, consentimento de IA efêmera conferido no servidor, imagem/áudio só em memória e nunca logados. Sem a função, o formulário continua funcionando à mão e com a frase digitada (parser local).

3. **Execute ou compile o app passando as variáveis de ambiente**:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://SEU-PROJETO.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=SUA_CHAVE_PUBLISHABLE
```

> Compatibilidade: `--dart-define=SUPABASE_ANON_KEY=...` também é aceito como fallback caso seu painel exiba o nome legado.

Sem essas variáveis, `SupabaseConfig.fromEnvironment().isConfigured` retorna `false` e o app mantém todas as escritas enfileiradas em `sync_outbox` no SQLite local.
