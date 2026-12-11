// Supabase Edge Function: parse-voice-meal (Modulo 4)
//
// Recebe a fala da refeicao (audio WAV em base64, so em memoria) ou um texto
// digitado, mais o contexto local (hora, dia da semana, refeicoes do usuario),
// e devolve a refeicao estruturada pelo Gemini em JSON com schema rigido.
//
// LGPD: o audio nunca e gravado em bucket, tabela ou log. O buffer vive apenas
// durante esta requisicao e so segue para o Gemini se o usuario consentiu com
// o processamento efemero por IA (privacy_consents).
//
// Segredos: GEMINI_API_KEY (obrigatorio), GEMINI_MODEL (opcional).
import { createClient } from "jsr:@supabase/supabase-js@2";

const GEMINI_API_KEY = Deno.env.get("GEMINI_API_KEY") ?? "";
// Alias que acompanha o Flash mais recente; fixe uma versao se precisar.
const GEMINI_MODEL = Deno.env.get("GEMINI_MODEL") ?? "gemini-flash-latest";
const GEMINI_TIMEOUT_MS = 12_000;

// ~45 s de WAV 16 kHz mono 16 bits.
const MAX_AUDIO_BYTES = 1_500_000;
const MAX_TEXT_CHARS = 600;

const ALLOWED_AUDIO_MIME = new Set([
  "audio/wav",
  "audio/x-wav",
  "audio/mp3",
  "audio/mpeg",
  "audio/aac",
  "audio/ogg",
  "audio/flac",
]);

const UNITS = [
  "g", "kg", "ml", "l", "unidade", "fatia", "colher_sopa", "colher_cha",
  "colher_servir", "concha", "escumadeira", "xicara_cha", "copo_americano",
  "copo_grande", "prato", "pedaco", "bife", "file", "porcao", "lata", "pacote",
  "pote", "gomo", "folha",
];

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

type Slot = { key: string; name: string; default_time?: string | null };

type ParseRequest = {
  audio_base64?: string;
  audio_mime?: string;
  text?: string;
  now_local?: string;
  weekday?: string;
  slots?: Slot[];
};

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
  });
}

function responseSchema(slotKeys: string[]) {
  return {
    type: "OBJECT",
    properties: {
      transcript: {
        type: "STRING",
        description: "O que a pessoa disse, transcrito em portugues.",
      },
      day_offset: {
        type: "INTEGER",
        description: "0 = hoje, -1 = ontem, -2 = anteontem.",
      },
      slot_key: {
        type: "STRING",
        nullable: true,
        enum: slotKeys,
        description: "Refeicao citada ou inferida pelo horario.",
      },
      items: {
        type: "ARRAY",
        items: {
          type: "OBJECT",
          properties: {
            spoken_name: {
              type: "STRING",
              description: "Trecho falado do item, ex.: '120 g de frango'.",
            },
            food_query: {
              type: "STRING",
              description:
                "Nome curto para buscar na tabela TACO, com preparo quando " +
                "dito, ex.: 'peito de frango grelhado', 'feijao carioca'.",
            },
            quantity: {
              type: "NUMBER",
              nullable: true,
              description: "Quantidade dita. null quando nao foi dita.",
            },
            unit: {
              type: "STRING",
              nullable: true,
              enum: UNITS,
              description: "Medida dita; null para contagem simples.",
            },
            preparation: {
              type: "STRING",
              nullable: true,
              description: "Preparo citado (grelhado, cozido, frito...).",
            },
          },
          required: ["spoken_name", "food_query"],
        },
      },
      ambiguities: {
        type: "ARRAY",
        items: { type: "STRING" },
        description: "Duvidas curtas para a tela de confirmacao.",
      },
    },
    required: ["transcript", "day_offset", "items"],
  };
}

function systemPrompt(req: ParseRequest): string {
  const slots = (req.slots ?? [])
    .map((s) => `- ${s.key}: "${s.name}"${s.default_time ? ` (~${s.default_time})` : ""}`)
    .join("\n");
  return `Voce estrutura refeicoes ditas por brasileiros para um diario alimentar.
Agora (horario local do usuario): ${req.now_local ?? "desconhecido"}, ${req.weekday ?? ""}.
Refeicoes configuradas pelo usuario:
${slots || "- (nenhuma informada)"}

Regras:
- Responda SOMENTE com o JSON do schema. Nao invente alimentos.
- Separe cada alimento em um item. "arroz com feijao" pode ser um item so.
- quantity/unit: use exatamente o que foi dito. Se a pessoa nao disse a
  quantidade, quantity = null (o app vai estimar e destacar para revisao).
  "dois ovos" = quantity 2, unit null. "100g"/"cem gramas" = 100 g.
  "uma concha" = concha; "colher" sem tipo = colher_sopa; "copo" = copo_americano;
  "xicara" = xicara_cha; "meio" = 0.5; "uma e meia" = 1.5.
- Regionalismos: aipim/macaxeira = mandioca; cacetinho/pao de sal = pao frances;
  mexerica/bergamota = tangerina; jerimum = abobora; janta = jantar.
- Tempo: "ontem" = day_offset -1; "hoje cedo" = cafe da manha; "agora ha pouco"
  ou sem refeicao citada = refeicao configurada mais proxima do horario atual.
- slot_key deve ser uma das chaves acima.
- food_query em portugues simples, no singular, sem quantidade.`;
}

function decodeBase64Size(b64: string): number {
  const padding = b64.endsWith("==") ? 2 : b64.endsWith("=") ? 1 : 0;
  return Math.floor((b64.length * 3) / 4) - padding;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }
  if (req.method !== "POST") {
    return json(405, { error: "method_not_allowed" });
  }
  if (!GEMINI_API_KEY) {
    return json(503, { error: "voice_not_configured" });
  }

  const authorization = req.headers.get("Authorization") ?? "";
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_ANON_KEY") ?? "",
    { global: { headers: { Authorization: authorization } } },
  );
  const { data: userData } = await supabase.auth.getUser();
  const user = userData?.user;
  if (!user) {
    return json(401, { error: "unauthorized" });
  }

  // Defesa em profundidade: o app ja checa, mas o servidor tambem confere.
  const { data: consent } = await supabase
    .from("privacy_consents")
    .select("ai_ephemeral_processing_consent")
    .eq("user_id", user.id)
    .is("revoked_at", null)
    .order("consented_at", { ascending: false })
    .limit(1)
    .maybeSingle();
  if (!consent?.ai_ephemeral_processing_consent) {
    return json(403, { error: "ai_consent_required" });
  }

  let body: ParseRequest;
  try {
    body = await req.json();
  } catch {
    return json(400, { error: "invalid_body" });
  }

  const text = (body.text ?? "").trim();
  const audio = body.audio_base64 ?? "";
  if (!text && !audio) {
    return json(400, { error: "empty_input" });
  }
  if (text.length > MAX_TEXT_CHARS) {
    return json(413, { error: "text_too_long" });
  }
  const mime = (body.audio_mime ?? "audio/wav").toLowerCase();
  if (audio) {
    if (!ALLOWED_AUDIO_MIME.has(mime)) {
      return json(415, { error: "unsupported_audio" });
    }
    if (decodeBase64Size(audio) > MAX_AUDIO_BYTES) {
      return json(413, { error: "audio_too_long" });
    }
  }

  const slotKeys = (body.slots ?? []).map((s) => s.key).filter(Boolean);
  const started = Date.now();
  const userPart = audio
    ? { inlineData: { mimeType: mime, data: audio } }
    : { text: `Texto digitado pelo usuario: "${text}"` };

  let geminiResponse: Response;
  try {
    geminiResponse = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${GEMINI_MODEL}:generateContent`,
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-goog-api-key": GEMINI_API_KEY,
        },
        body: JSON.stringify({
          systemInstruction: { parts: [{ text: systemPrompt(body) }] },
          contents: [
            {
              role: "user",
              parts: [userPart, { text: "Estruture esta refeicao." }],
            },
          ],
          generationConfig: {
            responseMimeType: "application/json",
            responseSchema: responseSchema(
              slotKeys.length ? slotKeys : ["breakfast", "lunch", "dinner"],
            ),
            temperature: 0.1,
          },
        }),
        signal: AbortSignal.timeout(GEMINI_TIMEOUT_MS),
      },
    );
  } catch (_) {
    return json(504, { error: "ai_timeout" });
  }

  if (!geminiResponse.ok) {
    // Nao repassa o corpo (pode conter trechos da requisicao).
    console.error("gemini_error", geminiResponse.status);
    return json(502, { error: "ai_error" });
  }

  const result = await geminiResponse.json();
  const raw = (result?.candidates?.[0]?.content?.parts ?? [])
    .map((p: { text?: string }) => p.text ?? "")
    .join("");
  let meal: unknown;
  try {
    meal = JSON.parse(raw);
  } catch {
    return json(502, { error: "ai_invalid_json" });
  }

  return json(200, {
    meal,
    model: GEMINI_MODEL,
    latency_ms: Date.now() - started,
  });
});
