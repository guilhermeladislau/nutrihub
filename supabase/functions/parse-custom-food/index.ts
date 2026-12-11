// Supabase Edge Function: parse-custom-food (Modulo 7)
//
// Cadastro de alimento personalizado por IA:
// - mode "text"/"audio": frase ditada ("Cadastrar pao artesanal, 50 gramas,
//   130 calorias, 25 de carboidrato...") -> valores da porcao;
// - mode "label": foto da tabela nutricional padrao ANVISA -> porcao de
//   referencia, kcal, carboidratos, proteinas, gorduras totais/saturadas,
//   fibras e sodio.
//
// LGPD: audio e imagem vivem so nesta requisicao (nada vai para bucket,
// tabela ou log) e so seguem para o Gemini com consentimento de IA efemera.
//
// Segredos: GEMINI_API_KEY (obrigatorio), GEMINI_VISION_MODEL (opcional).
import { createClient } from "jsr:@supabase/supabase-js@2";

const GEMINI_API_KEY = Deno.env.get("GEMINI_API_KEY") ?? "";
const GEMINI_MODEL = Deno.env.get("GEMINI_VISION_MODEL") ??
  Deno.env.get("GEMINI_MODEL") ?? "gemini-2.5-flash";
const GEMINI_TIMEOUT_MS = 16_000;

const MAX_AUDIO_BYTES = 1_500_000;
// Foto de rotulo ja reduzida no app (1600 px, JPEG 85).
const MAX_IMAGE_BYTES = 2_500_000;
const MAX_TEXT_CHARS = 600;

const ALLOWED_AUDIO_MIME = new Set(["audio/wav", "audio/x-wav", "audio/mpeg"]);
const ALLOWED_IMAGE_MIME = new Set(["image/jpeg", "image/png", "image/webp"]);

const SERVING_UNITS = [
  "porcao", "fatia", "unidade", "pacote", "pote", "colher_sopa",
  "copo_americano", "lata", "pedaco",
];

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

type ParseRequest = {
  mode?: "text" | "audio" | "label";
  text?: string;
  audio_base64?: string;
  audio_mime?: string;
  image_base64?: string;
  image_mime?: string;
};

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
  });
}

const number = (description: string) => ({
  type: "NUMBER",
  nullable: true,
  description,
});

const RESPONSE_SCHEMA = {
  type: "OBJECT",
  properties: {
    found: {
      type: "BOOLEAN",
      description: "false se nao ha alimento/tabela nutricional legivel.",
    },
    name: { type: "STRING", nullable: true },
    brand: { type: "STRING", nullable: true },
    serving_unit: { type: "STRING", enum: SERVING_UNITS },
    serving_grams: number("Tamanho da porcao em g (ou ml se liquido)."),
    is_liquid: { type: "BOOLEAN" },
    kcal: number("Valor energetico da porcao em kcal (nao kJ)."),
    carbs_g: number("Carboidratos totais da porcao em g."),
    protein_g: number("Proteinas da porcao em g."),
    fat_g: number("Gorduras totais da porcao em g."),
    saturated_fat_g: number("Gorduras saturadas da porcao em g."),
    fiber_g: number("Fibra alimentar da porcao em g."),
    sodium_mg: number("Sodio da porcao em mg."),
  },
  required: ["found", "serving_unit", "is_liquid"],
};

const TEXT_PROMPT = `Voce extrai os dados de um alimento que um brasileiro
quer cadastrar num diario alimentar, a partir do que ele disse.
Regras:
- Responda SOMENTE com o JSON do schema. Nao invente valores: o que nao foi
  dito fica null.
- Valores sao POR PORCAO, como ditos. "50 gramas" = serving_grams 50.
- "uma fatia de 30 g" = serving_unit fatia, serving_grams 30.
- Numeros por extenso viram numeros ("cento e trinta" = 130, "meio" = 0.5).
- name: nome do alimento com a origem ("pao artesanal da padaria"), sem
  verbos como "cadastrar"; brand so se a marca foi dita.`;

const LABEL_PROMPT = `Voce le tabelas de informacao nutricional de rotulos
brasileiros (padrao ANVISA, RDC 429/2020 e anteriores).
Regras:
- Responda SOMENTE com o JSON do schema. Se a foto nao mostra uma tabela
  nutricional legivel, found = false.
- Use a coluna POR PORCAO (nao a de 100 g e nao o %VD). Se so houver a
  coluna de 100 g, use serving_grams 100 com esses valores.
- serving_grams: a porcao em g ou ml ("Porcao de 30 g (1 1/2 fatia)" = 30,
  serving_unit fatia). Liquidos em ml: is_liquid true.
- kcal: use kcal, nunca kJ. "Gorduras totais" -> fat_g;
  "Gorduras saturadas" -> saturated_fat_g; "Fibra alimentar" -> fiber_g;
  "Sodio" em mg. "0" ou "nao contem quantidade significativa" = 0.
- name/brand: so se aparecerem na foto; senao null.`;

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
    return json(503, { error: "ai_not_configured" });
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

  let inputPart: Record<string, unknown>;
  let prompt = TEXT_PROMPT;
  switch (body.mode) {
    case "label": {
      const image = body.image_base64 ?? "";
      const mime = (body.image_mime ?? "image/jpeg").toLowerCase();
      if (!image) return json(400, { error: "empty_input" });
      if (!ALLOWED_IMAGE_MIME.has(mime)) {
        return json(415, { error: "unsupported_image" });
      }
      if (decodeBase64Size(image) > MAX_IMAGE_BYTES) {
        return json(413, { error: "image_too_large" });
      }
      inputPart = { inlineData: { mimeType: mime, data: image } };
      prompt = LABEL_PROMPT;
      break;
    }
    case "audio": {
      const audio = body.audio_base64 ?? "";
      const mime = (body.audio_mime ?? "audio/wav").toLowerCase();
      if (!audio) return json(400, { error: "empty_input" });
      if (!ALLOWED_AUDIO_MIME.has(mime)) {
        return json(415, { error: "unsupported_audio" });
      }
      if (decodeBase64Size(audio) > MAX_AUDIO_BYTES) {
        return json(413, { error: "audio_too_long" });
      }
      inputPart = { inlineData: { mimeType: mime, data: audio } };
      break;
    }
    default: {
      const text = (body.text ?? "").trim();
      if (!text) return json(400, { error: "empty_input" });
      if (text.length > MAX_TEXT_CHARS) {
        return json(413, { error: "text_too_long" });
      }
      inputPart = { text: `Frase do usuario: "${text}"` };
    }
  }

  const started = Date.now();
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
          systemInstruction: { parts: [{ text: prompt }] },
          contents: [
            {
              role: "user",
              parts: [inputPart, { text: "Extraia os dados do alimento." }],
            },
          ],
          generationConfig: {
            responseMimeType: "application/json",
            responseSchema: RESPONSE_SCHEMA,
            temperature: 0,
          },
        }),
        signal: AbortSignal.timeout(GEMINI_TIMEOUT_MS),
      },
    );
  } catch (_) {
    return json(504, { error: "ai_timeout" });
  }

  if (!geminiResponse.ok) {
    console.error("gemini_error", geminiResponse.status);
    return json(502, { error: "ai_error" });
  }

  const result = await geminiResponse.json();
  const raw = (result?.candidates?.[0]?.content?.parts ?? [])
    .map((p: { text?: string }) => p.text ?? "")
    .join("");
  let food: Record<string, unknown>;
  try {
    food = JSON.parse(raw);
  } catch {
    return json(502, { error: "ai_invalid_json" });
  }
  if (food.found === false) {
    return json(422, { error: "no_nutrition_label" });
  }

  return json(200, {
    food,
    model: GEMINI_MODEL,
    latency_ms: Date.now() - started,
  });
});
