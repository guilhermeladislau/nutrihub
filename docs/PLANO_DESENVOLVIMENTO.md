# Plano de Desenvolvimento Módulo a Módulo — NutriHub

Este plano traduz o **Documento de Requisitos v1.0** em um roteiro técnico incremental, pensado primeiro para **uso pessoal rápido ("dogfooding")** e já arquitetado desde a base para receber o **módulo de acompanhamento de treinos estilo Liftoff** sem retrabalho ou refatoração de banco de dados.

---

## 1. Visão Arquitetural e Stack Tecnológica

A escolha de **Flutter + Offline-First (SQLite) + Supabase + Gemini 2.5 Flash Multimodal** resolve os dois maiores motivos de abandono apontados no documento (atrito de registro e perda de motivação) garantindo resposta instantânea (`0ms` local na cozinha ou na academia, mesmo sem sinal) e alta performance gráfica para animações de gamificação e mapas musculares.

| Camada | Tecnologia Recomendada | Papel no NutriHub |
| :--- | :--- | :--- |
| **Frontend Mobile** | **Flutter (Dart 3.x)** | UI multiplataforma a 60/120fps, `CustomPainter` p/ gráficos/bodygraph muscular e animações fluidas. |
| **Estado & Rotas** | `Riverpod` (codegen) + `go_router` | Estado reativo previsível, fácil de testar e desacoplado entre módulos. |
| **Banco Local (Offline-First)** | `Drift` (SQLite tipado + **FTS5**) | Fonte primária de leitura/escrita da UI; busca textual em `<15ms` em milhares de alimentos da TBCA sem internet. |
| **Backend & Sync** | **Supabase** (PostgreSQL, Auth, Storage, RLS) | Backup na nuvem, autenticação, fotos privadas de progresso e futuro suporte social/nutricionista. |
| **Serverless / Segurança IA** | **Supabase Edge Functions** (Deno/TS) | Protege a chave da API de IA no servidor, aplica rate-limit e processa áudio/imagem em memória. |
| **Voz & Visão (IA)** | **Gemini 2.5 Flash** (`responseSchema`) | Recebe áudio comprimido (Opus/AAC) e devolve JSON estruturado em uma única etapa, sem persistir o áudio (LGPD). |
| **Integrações Nativas** | `record`, `mobile_scanner`, `fl_chart`, `flutter_local_notifications` | Captura de voz leve, leitor de código de barras, gráficos de evolução, lembretes e futuro timer de descanso em tela bloqueada. |

> [!IMPORTANT]
> **O Segredo Arquitetural para o Futuro Módulo Liftoff:** Desde o Módulo 0, o sistema de Gamificação (`XP`, `Streaks`, `Quests`, `Ranks`), o Perfil Fisiológico (`peso`, `altura`, `sexo`) e o Barramento de Eventos Local (`DomainEventBus`) serão **agnósticos ao domínio** (`nutrition`, `body`, `workout`). Quando você construir o módulo de treino, ele apenas publicará novos eventos (ex: `WorkoutCompleted`, `PersonalRecordAchieved`) no mesmo motor que a dieta já usa.

### Arquitetura Geral do Sistema

```mermaid
flowchart TB
    subgraph App["App Mobile Flutter (Offline-First)"]
        UI["Camada de UI (Dieta, Gamificação, Futuro Treino)"]
        State["Providers Riverpod + Casos de Uso"]
        EventBus["Barramento de Eventos Local (DomainEventBus)"]
        Matcher["Motor Local de Resolução (FTS5 + Medidas Caseiras)"]
        LocalDB[("SQLite Local (Drift + FTS5)")]
        Sync["Motor de Sincronização (Outbox Queue)"]
    end

    subgraph Cloud["Backend Supabase + IA"]
        Auth["Supabase Auth + RLS"]
        PG[("PostgreSQL Remoto")]
        Storage["Supabase Storage Privado (Fotos)"]
        Edge["Edge Functions ( Voz / OCR Visão )"]
        Gemini["Gemini 2.5 Flash Multimodal"]
    end

    UI --> State
    State --> LocalDB
    State --> EventBus
    EventBus --> LocalDB
    State --> Edge
    Edge --> Gemini
    Edge --> Matcher
    Matcher --> LocalDB
    LocalDB <--> Sync
    Sync <--> PG
    UI --> Auth
    State --> Storage
```

### Estrutura de Pastas Sugerida (`Feature-First`)

```text
lib/
├── core/                  # Tema, roteamento, banco Drift global, SyncEngine, EventBus, erros
├── shared/                # Widgets reutilizáveis, conversores de unidades, constantes
└── features/
    ├── auth_privacy/      # Login, consentimento LGPD, avisos clínicos, exportação/exclusão
    ├── profile_goals/     # Perfil corporal, cálculo TMB/GET, histórico de metas
    ├── food_catalog/      # TBCA, marcas, alimentos customizados, medidas caseiras, FTS5
    ├── meal_diary/        # Diário alimentar, favoritos, recentes, copiar refeição, barcode
    ├── voice_ai/          # Gravação de áudio, integração Edge Function, tela de confirmação
    ├── recipes_plans/     # Receitas (texto/voz), plano alimentar semanal, lista de compras
    ├── body_tracker/      # Peso (média móvel), circunferências, fotos, hidratação
    ├── gamification/      # XP Ledger, Níveis, 9 Tiers de Rank, Streaks, Quests, Medalhas
    └── workout_liftoff/   # [Fase 3] Exercícios, Logger de séries, Ranks 1-1000, Bodygraph SVG
```

---

## 2. Mapa de Dependências e Ordem de Execução

O projeto está dividido em **4 Fases** e **18 Módulos (0 a 17)**. A **Fase 1 (Módulos 0 a 6)** entrega o MVP completo do documento para você instalar no celular e usar diariamente.

```mermaid
flowchart LR
    M0["M0: Fundação & Offline"] --> M1["M1: Perfil & Metas"]
    M0 --> M2["M2: Catálogo TBCA & FTS5"]
    M1 --> M3["M3: Diário & Dashboard"]
    M2 --> M3
    M2 --> M4["M4: Voz em Linguagem Natural"]
    M3 --> M4
    M1 --> M5["M5: Peso & Medidas"]
    M3 --> M6["M6: Gamificação Base"]
    M5 --> M6

    M4 --> M7["M7: Alimentos Custom (Voz/OCR)"]
    M7 --> M8["M8: Receitas (Texto/Voz)"]
    M3 --> M9["M9: Água & Lembretes"]
    M8 --> M10["M10: Plano & Lista de Compras"]

    M5 --> M11["M11: Exercícios & Músculos"]
    M11 --> M12["M12: Logger de Treino & Timer"]
    M12 --> M13["M13: Ranks 1-1000 & Bodygraph"]
    M6 --> M13
    M13 --> M14["M14: Sinergia Dieta + Treino"]
```

---

## 3. Fase 1 — Fundação e MVP Pessoal (Módulos 0 a 6)

*Objetivo da Fase 1: Ter o aplicativo rodando no seu celular com funcionamento offline imediato, base brasileira TBCA, registro por texto e voz, acompanhamento de peso e gamificação essencial.*

---

### Módulo 0 — Fundação, Persistência Offline-First e Conformidade (LGPD)

* **Objetivo:** Criar o alicerce técnico do projeto para que todos os módulos seguintes sejam desenvolvidos rápido, sem travamentos de rede e respeitando privacidade de dados sensíveis de saúde.
* **Escopo de Implementação:**
  * Setup do projeto Flutter com `Riverpod`, `go_router`, lints estritos e Design System inicial (tema escuro/claro pensado para leitura rápida e cores dos 9 Tiers de Rank).
  * Configuração do **Drift (SQLite)** com suporte a `FTS5` (busca textual) e geração de `UUIDv7` no cliente (permite criar qualquer registro offline sem conflito de chave primária).
  * Configuração do projeto **Supabase** (migrations SQL versionadas em `supabase/migrations/`, Row Level Security garantindo `auth.uid() = user_id`).
  * **SyncEngine (Outbox Pattern):** Toda escrita vai direto para o SQLite (`<5ms`) e entra numa fila local `sync_outbox` que sincroniza em background quando houver internet.
  * **Fluxo de Autenticação, LGPD e Saúde Mental (Seção 9):**
    * Login rápido (E-mail/Senha ou Google Auth) + sessão persistente offline.
    * Tela de consentimento explícito para dados de saúde, aviso claro de que o app é informativo e não substitui nutricionista/médico, e função de exportar todos os seus dados (JSON/CSV) ou apagar conta.
  * **DomainEventBus:** Barramento interno onde ações disparam eventos tipados (ex: `AppDomainEvent`) para desacoplar o diário da gamificação.
* **Critério de Pronto (DoD):** App abre em modo avião, autentica sessão salva, grava um registro de teste no SQLite e sincroniza automaticamente com o Supabase ao reconectar o Wi-Fi.

---

### Módulo 1 — Perfil Fisiológico, Metas Personalizadas e Guardrails

* **Objetivo:** Capturar os parâmetros biológicos do usuário e calcular metas diárias seguras e versionadas (Seção 3.3 e Seção 9).
* **Escopo de Implementação:**
  * **Onboarding e Perfil:** Data de nascimento, sexo biológico, altura, peso atual, nível de atividade física (sedentário a muito ativo) e objetivo (`cut` / emagrecer, `maintain` / manter, `bulk` / ganhar massa).
  * **Motor de Cálculo Nutricional:**
    * Taxa Metabólica Basal (TMB) via **Mifflin-St Jeor** (padrão) e **Katch-McArdle** (opcional quando o usuário informar `% de gordura`, excelente para a futura fase de treino).
    * Gasto Energético Total (GET/TDEE) e sugestão de déficit/superávit moderado.
    * Divisão automática (e 100% editável manualmente) de macronutrientes por `g/kg` de peso corporal (ex: Proteína `1.6–2.2g/kg`, Gordura `0.8–1.0g/kg`, Carboidratos completando as calorias), meta de Fibras (`14g / 1000 kcal`) e meta de Água (`35 ml/kg`).
  * **Guardrails de Saúde Mental:** Bloqueio/alerta educativo caso o usuário tente configurar metas abaixo de pisos clínicos seguros ou taxas de perda agressivas, sem usar cores punitivas.
  * **Histórico de Metas (`nutrition_targets_history`):** Cada mudança gera uma nova vigência (`valid_from`), preservando a integridade dos gráficos de semanas passadas.
* **Ponte para o Liftoff:** Este módulo expõe um provider `UserBiometricsProvider` (`sex`, `currentWeightKg`, `heightCm`), que será consumido diretamente pelo cálculo de força relativa (DOTS/Allometric) no Módulo 13.
* **Critério de Pronto (DoD):** Concluir onboarding, visualizar metas sugeridas, editar manualmente um macro vendo o recálculo automático de kcal (`4/4/9 kcal/g`) e validar os alertas de piso calórico.

---

### Módulo 2 — Catálogo Brasileiro de Alimentos (TBCA), Marcas e Medidas Caseiras

* **Objetivo:** Construir uma base de alimentos rápida, rica em preparações brasileiras e capaz de converter linguagem do dia a dia ("2 colheres de arroz") em gramas exatas (Seção 3.2).
* **Escopo de Implementação:**
  * **Pipeline de Dados (Script de Tratamento TBCA + TACO):**
    * Script em Dart/Python para higienizar os dados da **TBCA** (e complementar com itens clássicos da TACO e preparações típicas como *arroz com feijão*, *pão de queijo*, *tapioca*, *cuscuz*, *açaí*).
    * Criação de nomes amigáveis de busca (`search_name`: *"Peito de frango grelhado"* além do nome científico/técnico *"Frango, peito, sem pele, grelhado"*) e palavras-chave regionais (ex: *mandioca / aipim / macaxeira*, *pão francês / cacetinho / pão de sal*).
  * **Tabela de Medidas Caseiras (`food_portions`):**
    * Associação de unidades naturais para cada grupo/alimento: `grama (1g)`, `ml`, `colher de sopa`, `colher de servir`, `concha média`, `escumadeira`, `fatia`, `xícara`, `unidade P/M/G` com seu respectivo peso em gramas (`grams_equivalent`).
  * **Suporte a Marcas e Micronutrientes:**
    * Colunas principais para `kcal`, `protein_g`, `carbs_g`, `fat_g`, `fiber_g`, `sodium_mg` (por `100g`), mais campo JSON estruturado `micronutrients` (cálcio, ferro, potássio, vitaminas) para não poluir a tabela principal mas manter riqueza clínica.
    * Integração sob demanda + cache local com **Open Food Facts (recorte Brasil)** para produtos industrializados com marca.
  * **Busca Local FTS5 Ultrarrápida:**
    * Índice virtual SQLite `FTS5` com tokenizador `unicode61 remove_diacritics 2` (buscar `"pao queijo"` encontra `"Pão de queijo"` instantaneamente) ordenado por relevância + frequência de uso pessoal (`usage_count`).
* **Critério de Pronto (DoD):** Buscar qualquer alimento brasileiro comum sem acento e sem internet em menos de `15ms`, alternando entre gramas e medidas caseiras (ex: `2 fatias -> 50g`) com recálculo imediato de macros.

---

### Módulo 3 — Diário Alimentar de Baixo Atrito e Dashboard Diário

* **Objetivo:** Entregar o coração operacional do app com o mínimo possível de toques na tela (Seções 3.1 e 3.5).
* **Escopo de Implementação:**
  * **Estrutura do Diário:** Slots personalizáveis (Café da Manhã, Almoço, Lanche da Tarde, Jantar, Ceia) com navegação rápida entre datas (swipe lateral ou seletor de semana).
  * **Atalhos de Velocidade:**
    * **Busca unificada** com adição múltipla (selecionar 4 itens do almoço de uma vez sem voltar à tela anterior a cada item).
    * **Aba Recentes Inteligente:** Prioriza o que você costuma comer naquela refeição específica (ex: abrir "Café da Manhã" sugere ovos, pão e café no topo).
    * **Favoritos:** Alimentos isolados ou "Combos/Refeições Favoritas" salvos em 1 toque.
    * **Copiar Refeição / Copiar Dia:** Copiar o almoço de ontem para hoje em 2 toques.
    * **Leitor de Código de Barras (`mobile_scanner`):** Lê EAN-13 -> busca no SQLite -> busca no Supabase -> consulta Open Food Facts -> abre modal de porção.
  * **Dashboard Diário (Home):**
    * Anel central de Calorias (Consumido vs Meta vs Restante) com paleta visual focada em equilíbrio (evitando alarmismo vermelho em oscilações normais de `±5–10%`).
    * Barras de progresso para Proteína, Carboidrato, Gordura e Fibras.
    * Visão resumida semanal/mensal de calorias médias e distribuição percentual de macros.
* **Critério de Pronto (DoD):** Registrar um dia inteiro de alimentação em menos de 45 segundos usando busca múltipla, favoritos, código de barras e cópia de refeição, com atualização instantânea do Dashboard.

---

### Módulo 4 — Registro de Refeições por Voz em Linguagem Natural (Core IA)

* **Objetivo:** Permitir falar naturalmente o que comeu e ter a refeição estruturada, associada à TBCA e pronta para confirmação em poucos segundos (Seção 5).

```mermaid
sequenceDiagram
    participant U as Usuário
    participant App as App Flutter
    participant Edge as Supabase Edge Function
    participant AI as Gemini 2.5 Flash
    participant FTS as SQLite Local (FTS5 + Histórico)

    U->>App: Segura botão e fala a refeição
    App->>App: Grava Opus/AAC 16kHz mono (~30KB)
    App->>Edge: Envia áudio em memória + hora local + slots do usuário
    Edge->>AI: Áudio multimodal + System Prompt PT-BR + JSON Schema
    AI-->>Edge: JSON (data, refeição, itens, qtds, unidades, ambiguidades)
    Edge->>Edge: Descarta buffer de áudio imediatamente (LGPD)
    Edge-->>App: Retorna JSON estruturado (<2.5s)
    App->>FTS: Resolve cada item (Histórico Pessoal > TBCA FTS5) e converte medidas p/ gramas
    App-->>U: Exibe Tela de Confirmação interativa
    U->>App: Ajusta 1 chip (ex: Grelhado) e toca em Confirmar
    App->>FTS: Salva refeição + dispara evento MealLogged p/ Gamificação
```

* **Escopo de Implementação:**
  * **Captura de Áudio Otimizada:** Gravação em `16kHz mono` comprimida (`Opus` ou `AAC/m4a`), gerando arquivos minúsculos (`~20KB–50KB` para 10–15 segundos de fala) para upload quase instantâneo mesmo no 4G.
  * **Supabase Edge Function (`parse-voice-meal`):**
    * Envia o áudio direto ao **Gemini 2.5 Flash** com `responseMimeType: "application/json"` e `responseSchema` rígido, passando o horário atual (`now_local`), dia da semana e nomes das refeições configuradas pelo usuário.
    * Instruções específicas para regionalismos brasileiros, inferência temporal (*"ontem na janta"*, *"hoje cedo"*, *"agora há pouco"* -> mapeado pela hora atual) e extração de método de preparo quando citado.
    * **Garantia LGPD:** Nenhum arquivo de áudio é gravado em bucket ou banco de dados; o buffer vive apenas durante a requisição HTTP na Edge Function.
  * **Motor Local de Associação (`FoodVoiceResolver`):**
    * **Prioridade 1 (Memória do Usuário):** Se você já confirmou antes que *"frango"* pra você é *"Peito de frango grelhado"*, ele seleciona essa opção automaticamente como principal!
    * **Prioridade 2 (Busca Híbrida TBCA):** Busca no FTS5 local e traz até 3 variações prováveis quando houver ambiguidade (*grelhado*, *cozido*, *frito*).
    * **Conversão de Unidades:** Aplica a tabela `food_portions` do Módulo 2. Quando o usuário não falar quantidade (*"comi arroz e dois ovos"*), marca `is_estimated: true` e aplica uma porção padrão sugerida com destaque visual amarelo para revisão.
    * **Itens Não Encontrados:** Exibe badge *"Não encontrado no banco"* com botão rápido de criar alimento (conectado ao Módulo 7) ou buscar manualmente.
  * **Tela Obrigatória de Confirmação:**
    * Cabeçalho editável de **Refeição** + **Data** (ex: `Almoço · Hoje`).
    * Cards limpos por item com: chips rápidos de troca em 1 toque para ambiguidades, ajuste rápido de quantidade/unidade, botão de remover e totalizador de kcal/macros em tempo real antes de salvar.
* **Critério de Pronto (DoD):** Falar a frase de exemplo do documento (*"Hoje no almoço eu comi 100g de arroz, 100g de feijão, 120g de frango e 200g de legumes variados"*), receber a tela de confirmação em `<3–4s`, trocar o preparo do frango em 1 toque e salvar no diário.

---

### Módulo 5 — Acompanhamento de Peso, Medidas e Fotos de Progresso

* **Objetivo:** Acompanhar a resposta real do corpo ao longo das semanas sem gerar ansiedade com flutuações diárias de água (Seção 3.4).
* **Escopo de Implementação:**
  * **Registro de Peso + Linha de Tendência (EMA):** Além do peso bruto na balança, o gráfico plota a **Média Móvel Exponencial de 7 dias**, mostrando a tendência real de perda/ganho e filtrando oscilações hídricas pós-refeição livre ou treino pesado.
  * **Circunferências Corporais:** Registro periódico de cintura, abdômen, quadril, pescoço, tórax/peitoral, braços (contraído/relaxado), coxas e panturrilhas.
  * **Fotos de Progresso (Opcional):** Captura/upload com guia visual de pose (frente, perfil, costas), guardadas criptografadas/privadas localmente e com sincronização opcional em bucket privado do Supabase (URLs temporárias assinadas). Ferramenta de comparação "Antes vs Depois" lado a lado.
  * **Gráficos de Evolução (`fl_chart`):** Filtros de 7d, 30d, 90d, 1 ano e completo.
* **Ponte para o Liftoff:** Toda nova pesagem atualiza automaticamente o `CurrentBodyContext`, recalculando o índice de força relativa do usuário quando o módulo de treino estiver ativo, e as circunferências (braço, peito, coxa, cintura) já servem às métricas estéticas de hipertrofia.
* **Critério de Pronto (DoD):** Lançar pesagens simulando uma semana com variações hídricas, visualizar a linha suavizada de tendência no gráfico e comparar duas fotos/medidas em datas distintas.

---

### Módulo 6 — Motor de Gamificação Saudável (XP, Níveis, Ranks, Streaks e Desafios)

* **Objetivo:** Transformar constância em hábito recompensador através de uma arquitetura orientada a eventos que nunca incentiva restrição alimentar extrema (Seção 4 e Seção 9).

> [!WARNING]
> **Regra de Ouro da Gamificação (Saúde Mental):** O motor de XP jamais pontuará "comer menos calorias que a meta". Bater a meta calórica só gera bônus dentro de uma faixa saudável equilibrada, e a maior fatia de XP vem da **constância de registro**, **hidratação**, **ingestão de fibras/proteínas** e **hábitos regulares**.

* **Escopo de Implementação:**
  * **Razão Imutável de XP (`xp_ledger`):** Cada ganho de XP grava `id`, `source_domain` (`nutrition` | `body` | `workout`), `event_type`, `xp_amount`, `reference_id` e `created_at` (com tetos diários anti-spam para evitar ganhar XP infinito adicionando e apagando itens).
  * **Níveis de Conta e Escada Unificada de 9 Ranks:**
    * Nível numérico contínuo do usuário (1, 2, 3... com curva quadrática suave nos primeiros 14 dias para engajar rápido).
    * **9 Tiers Progressivos** já alinhados ao padrão Liftoff: **Madeira → Bronze → Prata → Ouro → Platina → Diamante → Campeão → Titã → Olímpico** (com sub-divisões I, II, III). No MVP, alimenta o **Rank de Constância Nutricional**; na Fase 3, a mesma escada visual vestirá os **Ranks de Força e Grupos Musculares**.
  * **Sequências (Streaks) + Escudo de Constância:**
    * Contagem de dias consecutivos com diário registrado.
    * **Escudo de Constância (Streak Freeze):** Ao completar 7 dias seguidos, você ganha 1 escudo (acumulável até 2) que protege sua sequência se um dia imprevisto impedir o registro — evita a frustração do "tudo ou nada".
  * **Sistema de Desafios (Quests) e Conquistas Iniciais:**
    * 3 Desafios Diários leves (ex: *"Registre o café da manhã"*, *"Use o registro por voz 1x"*, *"Atinja 80% da meta de fibras"*) + 2 Desafios Semanais (ex: *"Registre todas as refeições em 6 dos 7 dias"*, *"Registre seu peso na semana"*).
    * Feedback visual tátil (`HapticFeedback` + animação de barra de XP subindo e modal celebratório em *Level Up / Rank Up*).
* **Critério de Pronto (DoD):** Ao salvar a última refeição do dia ou registrar peso, ver a barra de XP animar, incrementar o Streak, concluir uma Quest diária e subir de nível sem depender de internet.

---

## 4. Fase 2 — Expansão Nutricional V2 (Módulos 7 a 10)

*Objetivo da Fase 2: Dar autonomia total para cadastrar qualquer alimento/receita por voz ou foto de rótulo, controlar hidratação, receber lembretes inteligentes e planejar a semana.*

---

### Módulo 7 — Alimentos Personalizados (Formulário, Voz e OCR de Rótulo)

* **Objetivo:** Resolver de vez itens de padaria, restaurantes locais ou marcas novas ausentes no banco (Seção 6.1).
* **Escopo de Implementação:**
  * **Cadastro por Voz:** Frases como *"Cadastrar pão artesanal da padaria, 50 gramas, 130 calorias, 25 de carboidrato, 4 de proteína e 1 de gordura"* processadas pelo Gemini e exibidas em formulário pré-preenchido para confirmação (com validação automática de consistência entre `4*C + 4*P + 9*G` e as calorias informadas!).
  * **Scanner de Rótulo Nutricional por Foto (Vision OCR):** Tira foto da tabela nutricional padrão ANVISA -> Edge Function com Gemini 2.5 Flash Vision extrai porção de referência, kcal, carboidratos, proteínas, gorduras totais/saturadas, fibras e sódio -> preenche o formulário automaticamente.
  * **Indexação Imediata:** Assim que salvo, o alimento personalizado entra no índice `FTS5` local e passa a ser reconhecido tanto na busca por texto quanto no registro de refeições por voz do próprio usuário.
* **Critério de Pronto (DoD):** Fotografar o rótulo de um produto na despensa (ou ditar os macros por voz), confirmar e imediatamente conseguir registrá-lo falando *"comi 2 fatias do pão artesanal da padaria"*.

---

### Módulo 8 — Criador de Receitas Inteligente (Texto e Voz)

* **Objetivo:** Permitir cadastrar preparações caseiras complexas calculando calorias e macros totais e por porção (Seção 6.2).
* **Escopo de Implementação:**
  * **Montagem por Texto ou Voz:** Ex: *"Criar receita de panqueca de banana: 2 bananas, 2 ovos, 40 gramas de aveia, rende 4 unidades"*. O mesmo motor do Módulo 4 resolve cada ingrediente na TBCA/alimentos do usuário e abre a tela de revisão da receita.
  * **Rendimento Duplo (Unidades + Peso Pronto):** Suporta rendimento em porções/unidades (`rende 4 unidades`) **e** peso final opcional depois de pronto (ex: panela inteira de estrogonofe pesou `850g` depois de cozido -> permite lançar `"180g do meu estrogonofe"` na balança com precisão cirúrgica!).
  * **Snapshot em Registros:** Editar uma receita hoje não altera retroativamente os macros dos dias passados em que a versão antiga da receita foi consumida.
* **Critério de Pronto (DoD):** Criar uma receita por voz, editar um ingrediente na revisão, salvar e lançá-la no café da manhã informando `"2 unidades"` ou `"150g"`.

---

### Módulo 9 — Controle Dedicado de Água e Lembretes Inteligentes

* **Objetivo:** Facilitar o hábito de hidratação e criar gatilhos gentis de constância (Seções 3.6 e 7).
* **Escopo de Implementação:**
  * **Tracker de Água Rápido:** Card interativo na Home com botões de 1 toque personalizáveis (ex: `+200ml copo`, `+500ml squeeze`, `+350ml`) e animação fluida de preenchimento + integração com Quests de hidratação.
  * **Lembretes Contextuais (`flutter_local_notifications`):**
    * Em vez de notificações irritantes fixas, se você já registrou o almoço às 12h15, o lembrete das 13h00 daquele dia é **cancelado automaticamente** localmente!
    * Janela de silêncio configurável (horário de sono), lembretes espaçados de água e lembrete semanal de pesagem (ex: toda sexta em jejum).
* **Critério de Pronto (DoD):** Bater meta de água com 3 toques na Home disparando XP, e validar que registrar uma refeição antecipadamente suprime a notificação daquele slot.

---

### Módulo 10 — Plano Alimentar Semanal e Lista de Compras Automática

* **Objetivo:** Conectar o planejamento da dieta à execução prática e às compras de mercado (Seção 7).
* **Escopo de Implementação:**
  * **Construtor de Cardápio:** Criação de templates de dia (ex: *"Dia Padrão"*, *"Dia Corrido"*, ou dias de Segunda a Domingo) contendo alimentos e receitas com metas pré-calculadas.
  * **Registro em 1 Toque ("Segui o Plano"):** No diário do dia, opção de visualizar os itens planejados como "fantasmas" na refeição e confirmar tudo com 1 toque (ou trocar apenas o item que mudou).
  * **Gerador de Lista de Compras:** Seleciona um intervalo de dias do plano -> explode automaticamente as receitas nos seus ingredientes crus -> soma quantidades iguais (ex: `14 ovos + 700g de peito de frango + 280g de aveia`) -> agrupa por corredor do mercado com checklist offline.
* **Critério de Pronto (DoD):** Montar um plano para 5 dias usando uma receita criada no Módulo 8, gerar a lista de compras consolidada e registrar um café da manhã planejado com 1 toque.

---

## 5. Fase 3 — Módulo de Treino Estilo Liftoff e Sinergia (Módulos 11 a 14)

*Objetivo da Fase 3: Transformar o NutriHub em um ecossistema completo de Dieta + Treino Ranqueado, aproveitando toda a base offline, perfil biológico, voz e gamificação já construídos.*

### Modelo de Dados Integrado (Dieta + Gamificação + Treino Liftoff)

```mermaid
erDiagram
    USERS ||--o{ BIOMETRICS_LOG : registra
    USERS ||--o{ MEAL_LOGS : consome
    USERS ||--o{ WORKOUT_SESSIONS : treina
    USERS ||--o{ XP_LEDGER : acumula
    USERS ||--o{ USER_RANKS : conquista

    MEAL_LOGS ||--|{ MEAL_ITEMS : contem
    FOODS ||--o{ MEAL_ITEMS : referencia

    WORKOUT_SESSIONS ||--|{ WORKOUT_SETS : contem
    EXERCISES ||--o{ WORKOUT_SETS : referencia
    EXERCISES ||--|{ EXERCISE_MUSCLE_MAP : ativa
    MUSCLE_GROUPS ||--|{ EXERCISE_MUSCLE_MAP : compoe
    MUSCLE_GROUPS ||--o{ USER_RANKS : ranqueia
```

---

### Módulo 11 — Catálogo de Exercícios e Matriz Anatômica Muscular

* **Objetivo:** Estruturar a biblioteca biomecânica necessária para pontuar exercícios e colorir o mapa muscular.
* **Escopo de Implementação:**
  * **Base de Exercícios Offline:** Exercícios clássicos em português (Supino Reto com Barra, Agachamento Livre, Puxada Frontal, Rosca Direta, Elevação Lateral, Leg Press 45°, etc.), categorizados por equipamento (`barbell`, `dumbbell`, `machine`, `cable`, `bodyweight`, `cardio`) e tipo de métrica (`weight_reps`, `bodyweight_plus_load`, `duration_distance`).
  * **Matriz de Ativação Muscular (`exercise_muscle_map`):** Cada exercício mapeia músculos primários (peso `1.0`) e secundários/sinergistas (peso `0.3` a `0.6`) entre ~15 regiões anatômicas (Peitoral Superior/Médio, Dorsal, Trapézio, Deltoide Anterior/Lateral/Posterior, Bíceps, Tríceps, Antebraço, Abdômen/Core, Quadríceps, Isquiotibiais, Glúteos, Panturrilhas).
  * Suporte a criação de exercícios personalizados pelo usuário escolhendo equipamento e músculos-alvo.
* **Critério de Pronto (DoD):** Consultar exercícios offline filtrando por grupo muscular ou equipamento e inspecionar os pesos primários/secundários de ativação.

---

### Módulo 12 — Logger de Treino Offline-First, Fichas e Voz na Academia

* **Objetivo:** Oferecer uma experiência de anotação de séries na academia tão rápida quanto Hevy/Strong/Liftoff, potencializada pelo motor de voz do NutriHub.
* **Escopo de Implementação:**
  * **Rotinas e Fichas (`workout_templates`):** Criação de treinos (ex: Treino A/B/C, Upper/Lower, Push/Pull/Legs) com número de séries, faixa alvo de repetições e tempo de descanso padrão por exercício.
  * **Tela de Sessão Ativa (100% Offline):**
    * Mostra automaticamente na coluna ao lado a carga e repetições feitas na última sessão (`Anterior: 80kg × 8`) para induzir sobrecarga progressiva.
    * Marcação rápida de tipo de série: Aquecimento (`W` — ignorado na fadiga de falha mas salvo no histórico), Série de Trabalho (`1, 2, 3`), Falha (`F`), Drop-set (`D`), além de RPE/RIR opcional e agrupamento em Bi-set/Superset.
  * **Timer de Descanso em Tela Bloqueada:** Ao marcar o checkbox de série concluída, inicia o cronômetro automaticamente com botões `+15s / -15s / Pular`, alerta sonoro que não pausa a música do Spotify e notificação persistente na tela bloqueada.
  * **Diferencial NutriHub — Registro de Série por Voz:** Reaproveita o pipeline do Gemini 2.5 Flash para quem quiser ditar *"Fiz 85 quilos para 9 repetições no supino inclinado"* e preencher a linha automaticamente!
* **Critério de Pronto (DoD):** Iniciar uma ficha em modo avião na academia, concluir séries vendo o histórico anterior, acionar o timer de descanso com tela bloqueada e finalizar o treino gerando resumo de volume total e PRs batidos.

---

### Módulo 13 — Sistema de Ranks de Força (1–1000) e Bodygraph Anatômico (Core Liftoff)

* **Objetivo:** Implementar a mecânica central estilo Liftoff onde cada exercício, músculo e o físico geral possuem pontuação e Rank evolutivo.
* **Escopo de Implementação:**
  * **Cálculo de 1RM Estimado e Recordes (PRs):** Estimativa confiável de 1 Repetição Máxima (fórmulas de Epley/Brzycki aplicadas a séries válidas até ~12–15 reps) + detecção instantânea de PR de Carga, PR de 1RM Estimado e PR de Volume.
  * **Score Padronizado `1–1000` e 9 Ranks de Força:**
    * Cruza o `1RM estimado` do exercício com o **peso corporal atual** (Módulo 5), **sexo biológico** (Módulo 1) e uma curva de referência biomecânica daquele exercício (ex: coeficientes alométricos/DOTS adaptados por movimento).
    * Mapeia a nota `1–1000` nos mesmos **9 Tiers** do app (*Madeira, Bronze, Prata, Ouro, Platina, Diamante, Campeão, Titã, Olímpico*).
  * **Agregação Muscular e Rank Geral:**
    * O Rank de cada grupo muscular é calculado pelos melhores exercícios compostos/isoladores recentes daquele músculo (com decaimento suave de inatividade após semanas sem treinar, incentivando constância).
    * O **Score Geral de Força** consolida os grandes grupamentos musculares (empurrar, puxar, membros inferiores, core) de forma equilibrada — pular treino de perna limita o Rank Geral!
  * **Bodygraph Anatômico Interativo (`CustomPainter` Flutter):**
    * Ilustração vetorial frontal e posterior do corpo humano dividida em polígonos clicáveis por músculo.
    * **Modo Rank:** Colore cada músculo com a cor metálica/vibrante do seu Tier atual (Bronze, Ouro, Diamante...). Tocar no músculo abre os exercícios que compõem aquele score e quantos quilos/reps faltam para o próximo Rank!
    * **Modo Volume/Fadiga Semanal:** Mapa de calor mostrando séries efetivas acumuladas na semana por grupamento muscular.
* **Critério de Pronto (DoD):** Concluir um treino batendo um novo recorde no Supino ou Agachamento, assistir à animação de *Rank Up* do exercício e ver a região correspondente mudar de cor no Bodygraph anatômico.

---

### Módulo 14 — Sinergia Dieta + Treino ("Ecossistema Completo")

* **Objetivo:** Unir nutrição e musculação de um jeito que aplicativos separados não conseguem fazer.
* **Escopo de Implementação:**
  * **Metas Dinâmicas por Dia de Treino (Opcional):** Possibilidade de configurar uma meta ligeiramente maior de carboidratos/calorias para dias de treino intenso vs dias de descanso, ativada automaticamente ao registrar ou agendar um treino.
  * **Gamificação Cruzada:** Quests e Conquistas integradas no Módulo 6 (ex: *"Combustível Completo: Treine e bata a meta diária de proteína no mesmo dia"*, *"Tríade da Constância: Dieta + Água + Treino na semana"*).
  * **Dashboard de Recomposição Corporal:** Gráfico cruzado comparando **Tendência de Peso Corporal (Módulo 5)** × **Score Geral de Força (Módulo 13)** × **Média Calórica/Proteica (Módulo 3)** — permite enxergar claramente ganhos de força mesmo durante um *cutting* (emagrecimento)!
* **Critério de Pronto (DoD):** Visualizar no painel unificado a correlação entre ingestão proteica/calórica, peso corporal e evolução do Score de Força ao longo do mês.

---

## 6. Fase 4 — Diferenciais Futuros, Social e B2B (Módulos 15 a 17 — Versão 3)

*Objetivo da Fase 4: Evoluir o produto validado para recursos avançados de IA visual, competição opcional entre amigos e integração clínica (Seções 8 e 10).*

* **Módulo 15 — Reconhecimento de Prato por Foto (IA Vision) e Restrições Alimentares:**
  * Estimativa de itens e porções via foto do prato no Gemini Vision levando para a mesma **Tela de Confirmação** do Módulo 4.
  * Filtros e alertas de perfil alimentar no catálogo e nas receitas (intolerância à lactose, doença celíaca/glúten, vegetarianismo/veganismo, foco em carga glicêmica/diabetes).
* **Módulo 16 — Comunidade Opcional, Amigos e Rankings Compartilhados:**
  * Perfil social opt-in (código de amigo), comparativo saudável de **Ranks de Constância / Força** (sem expor peso corporal ou calorias privadas caso o usuário não queira!) e desafios cooperativos ou competitivos entre amigos (ex: *"Quem mantém 14 dias de registro completo e meta de água"*).
* **Módulo 17 — Relatórios em PDF, Wearables e Modo Nutricionista/Treinador:**
  * Geração nativa de relatório limpo em PDF (`pdf` package no Dart) com médias semanais de macros, adesão, evolução de peso/medidas e resumo de treinos para levar à consulta.
  * Integração com **Health Connect (Android)** e **Apple HealthKit (iOS)** para leitura de passos diários, sono e sincronização automática de peso de balanças inteligentes.
  * Portal Web / Modo Profissional (RLS multi-tenant no Supabase) onde o nutricionista envia o Plano Alimentar direto para o Módulo 10 do paciente e acompanha adesão em tempo real.

---

## 7. Recomendação Prática de Ritmo para Desenvolver para Você

> [!TIP]
> **Estratégia de "Uso Real Precoce":** Não espere concluir os 17 módulos para usar o app! Assim que finalizar o **Módulo 4** (mesmo antes da gamificação completa do Módulo 6), gere uma build de desenvolvimento no seu próprio celular e passe a registrar suas refeições reais nele todos os dias. Usar o app na sua própria rotina revelará em 48 horas quais botões precisam ficar mais perto do polegar e quais alimentos você mais fala no microfone.

### Resumo das Entregas por Marco Pessoal
1. **Marco 1 (Módulos 0 → 3):** App funcional offline no bolso com TBCA, metas calculadas e registro manual rápido.
2. **Marco 2 (Módulo 4):** Registro por voz funcionando na sua rotina diária em poucos segundos.
3. **Marco 3 (Módulos 5 → 6):** MVP 1.0 completo com evolução de peso suavizada, XP, Streaks, Escudo de Constância e os 9 Ranks base.
4. **Marco 4 (Módulos 7 → 10):** Autonomia total com alimentos/receitas por voz, OCR de rótulo, água, lembretes inteligentes e cardápio/compras.
5. **Marco 5 (Módulos 11 → 14):** Expansão Liftoff integrada — treinos ranqueados, Bodygraph muscular colorido e sinergia completa entre dieta e hipertrofia/força.
