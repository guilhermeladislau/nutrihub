# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Users

Brasileiros acompanhando alimentação diária, composição corporal e evolução física na rotina real — na cozinha pesando ou servindo refeições com uma mão e na academia entre séries — começando por uso pessoal diário (*dogfooding*).

## Product Purpose

Diário nutricional offline-first e futuro companheiro de treinos estilo Liftoff que elimina o atrito de registro (`0ms` local) e sustenta constância nutricional e física de longo prazo sem culpa alimentar.

## Positioning

Ecossistema brasileiro offline-first (SQLite + busca FTS5 sem acentos + alimentos brasileiros TBCA/TACO e medidas caseiras reais como *colher de arroz, concha, pão de queijo, açaí*) integrado a uma escada unificada de 9 Ranks (`1–1000`, `Madeira → Olímpico`) agnóstica ao domínio (nutrição e futuro treino de força) com feedback estritamente não-punitivo.

## Operating Context

Uso rápido várias vezes ao dia em pé no balcão da cozinha (luz natural/fria) e na academia ou à noite (luz intensa ou ambiente escuro), muitas vezes offline ou com pressa. Exige leitura imediata à distância de um braço, hierarquia numérica tabular clara e alvos de toque confortáveis para uma mão em Android, iOS e visualização Web.

## Capabilities and Constraints

- Aplicativo Flutter (`Dart ^3.14`, `material_ui`, `flutter_riverpod`, `go_router`, `drift` SQLite + FTS5 + fila `sync_outbox` com `UUIDv7`, `supabase_flutter`), com suporte a Android, iOS, Linux e Flutter Web (via Drift WASM para inspeção e testes com Playwright).
- Escopo funcional atual (Módulos 0 a 7):
  - `/auth`: criação/login de conta offline-first no SQLite + preenchimento rápido pessoal.
  - `/consent`: consentimento explícito LGPD para dados de saúde, aviso clínico e IA efêmera (a IA começa desmarcada — opt-in; a voz pede a autorização na hora de usar e grava um novo registro de consentimento).
  - `/onboarding`: perfil fisiológico (nascimento, sexo biológico, altura, peso, % de gordura opcional, atividade, objetivo) → metas sugeridas (Mifflin-St Jeor ou Katch-McArdle, GET, macros por g/kg, fibras 14 g/1000 kcal, água 35 ml/kg), editáveis com recálculo 4/4/9 e guardrails educativos (piso calórico bloqueia o salvamento; demais avisos só informam).
  - `/home` (aba **Hoje**): dashboard do dia lido do diário — anel de calorias (consumido × meta × restante; ciano em andamento, esmeralda equilibrado, âmbar acima da meta, nunca vermelho), quadro SplitFlap de macros, refeições de hoje com atalho de registro, médias de 7/30 dias (só dias com registro) com divisão de energia por macro; o diagnóstico técnico offline/sync/eventos fica recolhido no fim da tela.
  - `/diary` (aba **Diário**): semana com marcação dos dias registrados, swipe entre dias, refeições configuráveis (Café da manhã, Almoço, Lanche da tarde, Jantar, Ceia — renomear/ocultar), copiar refeição ou dia anterior em 2 toques, salvar refeição como combo, editar/mover/remover item.
  - **Registro por voz** (microfone no Diário e botão "Falar" na Home): segurar para falar (ou tocar para começar/parar), áudio WAV 16 kHz mono só em memória → Edge Function `parse-voice-meal` (Gemini, JSON com schema) → associação local (memória pessoal "o que você chama de frango" > busca FTS5, até 3 opções priorizando outros preparos do mesmo alimento) → `/voice-confirm`, tela obrigatória com refeição + dia editáveis, troca de preparo em 1 toque, ±/medida, remover, itens não encontrados com busca manual e totais em tempo real. Sem servidor/internet, a mesma frase **digitada** é interpretada por um parser local em PT-BR. Quantidade não dita vira porção padrão marcada como estimada (âmbar).
  - `/log-food?date=&slot=`: adição múltipla numa bandeja (busca, recentes por refeição, favoritos e combos, leitor de código de barras com câmera ou código digitado) salva de uma vez; cada registro guarda um snapshot dos nutrientes, então editar o catálogo não muda o passado. Códigos de barras consultam o cache local, depois o cache compartilhado `food_products` (Supabase) e só então o Open Food Facts.
  - `/foods` (aberta pela Home): catálogo offline com 596 alimentos (TACO 4ª ed. NEPA/UNICAMP + leites USDA + preparações NutriHub), busca FTS5 sem acento com sinônimos regionais (aipim/macaxeira, cacetinho/pão de sal) ranqueada por relevância, popularidade e uso pessoal; folha de porção que alterna gramas ↔ medidas caseiras aproximadas (`2 fatias → 50 g`) recalculando kcal/macros/micronutrientes na hora; consulta de código de barras no Open Food Facts com cache local.
  - `/goals` (aba **Metas**): edição de perfil e metas; cada mudança cria uma nova vigência em `nutrition_targets_history` e o histórico fica visível.
  - `/body` (aba **Corpo**): pesagem diária (uma por dia; pesar de novo corrige) com % de gordura opcional, gráfico `fl_chart` com pontos da balança + linha de tendência (média móvel exponencial de 7 dias que respeita os dias sem pesagem) e filtros 7d/30d/90d/1 ano/Tudo, ritmo semanal pela tendência lido contra o objetivo (rápido demais vira aviso âmbar), circunferências (pescoço, tórax, cintura, abdômen, quadril, braço relaxado/contraído, coxa, panturrilha) com comparação entre duas datas, e fotos de progresso com guia de pose (frente/perfil/costas) guardadas só no SQLite do aparelho, com comparação antes/depois lado a lado e backup opcional num bucket privado. A pesagem mais recente atualiza o peso do perfil (`CurrentBodyContext`); as metas só mudam quando a pessoa recalcula.
  - **Gamificação saudável (Módulo 6):** um motor local escuta os eventos do diário e do corpo e grava XP numa razão imutável (`xp_ledger`) com referência única por recompensa (adicionar e apagar itens não rende XP de novo) e teto de 300 XP por dia; registro retroativo vale até 7 dias. XP vem de registrar refeições (+10 cada, +20 no dia com 3+), proteína ≥ 90% e fibras ≥ 80% da meta (+15), energia entre 90% e 110% da meta com o dia registrado (+10), voz, pesagem, medidas/foto semanais, desafios e marcos de sequência — **comer menos que a meta nunca pontua**. Nível contínuo com custo `60 + 40·(N−1)` XP por nível; sequência de dias com **Escudo de Constância** (1 a cada 7 dias seguidos, até 2, usado sozinho num dia sem registro); 3 desafios diários (registro, qualidade, hábito, rotacionando) e 2 semanais; **Rank de Constância Nutricional** (60% regularidade em 90 dias + 40% dias registrados até 1 ano) na escada de 9 tiers, guardando o melhor já alcançado. Ganho de XP aparece numa faixa animada acima da barra de navegação; subir de nível ou de rank abre um modal comemorativo com vibração. Tudo funciona offline e sincroniza pela outbox.
  - `/progress` (pela Home ou tocando a faixa de XP): nível e XP do dia, sequência e escudos, rank com progresso no tier, desafios do dia e da semana, tabela "Como ganhar XP" com a regra de ouro e o XP recente.
  - **Alimentos personalizados (Módulo 7):** `/custom-food` cadastra um alimento por porção (como no rótulo: medida caseira + peso em g/ml, energia, carboidratos, proteínas, gorduras totais/saturadas, fibras e sódio). Preenchimento rápido por **foto da tabela nutricional ANVISA** ou **fala** (Edge Function `parse-custom-food`, Gemini, imagem/áudio só em memória, exige o consentimento de IA efêmera) ou por **frase digitada** lida offline (`"pão artesanal, fatia de 50 g, 130 kcal, 25 de carboidrato, 4 de proteína e 1 de gordura"`). Conferência automática `4·C + 4·P + 9·G` contra a energia informada (lâmpada esmeralda/âmbar, botão "Usar N" e confirmação antes de salvar valores incoerentes, ex.: kJ no lugar de kcal) e prévia por 100 g. Salvo na tabela `foods` com `user_id`, entra no índice FTS5 na hora: aparece na busca, na aba **Meus** do registro e é reconhecido pela voz (`"comi 2 fatias do pão artesanal da padaria"` usa a medida cadastrada). A busca sempre oferece "Não achou? Cadastrar…" e o código de barras sem cadastro abre o formulário com o código. `/my-foods` (pelo catálogo) lista, edita e exclui; registros antigos mantêm o snapshot. Sincroniza pela outbox (`custom_foods`) e entra na exportação LGPD.
  - `/ranks` (aberta pela Home): escada progressiva unificada dos 9 Tiers (`1–1000`, subdivisões `I • II • III`).
  - `/privacy`: central LGPD (sessão, consentimentos, exportação real JSON/CSV, logout mantendo dados locais e exclusão irreversível da conta).
- As `Key(...)` de widgets usadas pela suíte de testes (`auth_*`, `consent_*`, `insert_sample_button`, `simulated_airplane_switch`, `simulate_remote_switch`, `export_json_button`, `export_csv_button`, `sign_out_button`, `delete_account_button`, `profile_*`, `activity_level_*`, `onboarding_*`, `targets_*`, `guardrail_*`, `goals_*`, `food_*`, `portion_*`, `barcode_lookup_*`, `open_food_catalog_button`, `diary_*`, `slot_*`, `add_food_*`, `quick_*`, `combo_*`, `tray_item_*`, `entry_*`, `calorie_ring_panel`, `ring_*`, `home_*`, `period_*`, `diagnostics_drawer`, `diagnostic_write_latency`, `manual_barcode_field`, `voice_*`, `home_voice_button`, `diary_voice_button`, `open_ranks_button`, `body_*`, `weight_*`, `weigh_in_*`, `trend_range_*`, `measure_*`, `measurements_*`, `photo_*`, `pose_*`, `compare_*`, `add_photo_button`, `progress_photos_panel`, `gamification_panel`, `level_*`, `streak_*`, `quest_*`, `daily_quests_done`, `xp_*`, `rank_up_*`, `home_rank_badge`, `open_progress_button`, `progress_*`, `custom_food_*`, `custom_foods_empty`, `add_food_create_custom`, `barcode_create_custom`, `label_from_*`, `open_my_foods_button`) devem ser preservadas.

## Brand Commitments

- Nome e idioma: **NutriHub**, toda a interface em Português do Brasil (`pt-BR`).
- **Comunicação não-punitiva:** nunca usar vermelho de erro nem linguagem punitiva/culpa para metas calóricas ou desvios alimentares; vermelho é reservado exclusivamente para ações destrutivas irreversíveis (ex.: apagar conta e dados).
- **Escada unificada de 9 Ranks (`1–1000`):** Madeira (`1–99`), Bronze (`100–199`), Prata (`200–299`), Ouro (`300–449`), Platina (`450–599`), Diamante (`600–749`), Campeão (`750–849`), Titã (`850–949`) e Olímpico (`950–1000`), cada um com subdivisões `I`, `II` e `III`.

## Evidence on Hand

- Código funcional do Módulo 0 em `lib/` e suíte de testes em `test/`.
- Roteiro técnico em `docs/PLANO_DESENVOLVIMENTO.md`.
- Registros reais locais de alimentos brasileiros (`Pão de queijo e Açaí com banana`), latência real de gravação/busca SQLite FTS5 em milissegundos, fila `sync_outbox` e `DomainEventBus`.
- Ausências que não devem ser inventadas: depoimentos, preços/planos comerciais ou captura de voz/IA ativa antes dos respectivos módulos (a Home só rotula valores como "Ref." enquanto as metas do perfil ainda não carregaram; depois exibe "Meta" vinda do Módulo 1).

## Product Principles

1. **Resposta local instantânea:** toda interação grava e lê primeiro do banco local, sem depender de rede.
2. **Constância sem culpa:** desvios diários são tratados como informação neutra de ajuste, nunca como falha.
3. **Progressão unificada com dignidade:** a régua `1–1000` conecta nutrição diária e futura evolução de força numa linguagem sóbria e motivadora, sem estética de cassino.
4. **Clareza brasileira no balcão e no treino:** vocabulário alimentar real do Brasil, leitura rápida e controle transparente de privacidade (LGPD).
