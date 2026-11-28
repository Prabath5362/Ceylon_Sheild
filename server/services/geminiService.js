/**
 * services/geminiService.js
 * Ceylon Shield – Gemini 2.5 Flash Analysis Service
 *
 * Exports:
 *   analyzeMessage(text, sender, urlForensics)  → GeminiResult
 *   analyzeScreenshot(buffer, mimeType)          → GeminiResult
 *
 * GeminiResult JSON schema (Section 4.2):
 * {
 *   "is_scam":               boolean,
 *   "risk_score":            number,   // 0–100
 *   "scam_type":             string,   // e.g. "phishing", "lottery", "impersonation", "safe"
 *   "reasons_en":            string[], // bullet-point reasons in English
 *   "reasons_si":            string[], // same reasons in Sinhala (Unicode)
 *   "suggested_action_en":   string,   // one clear action sentence in English
 *   "suggested_action_si":   string    // same action in Sinhala (Unicode)
 * }
 *
 * Privacy: NO message content is stored or logged anywhere in this file.
 */

import { GoogleGenAI } from '@google/genai';

const genai = new GoogleGenAI({ apiKey: process.env.GEMINI_API_KEY });

const MODEL = 'gemini-3.5-flash';
// Fallback model chain: if the primary is overloaded (503), try the next one
const MODEL_FALLBACKS = ['gemini-3.8-flash', 'gemini-3.5-flash'];

// ─── Shared generation config ─────────────────────────────────────────────────
const GENERATION_CONFIG = {
  responseMimeType: 'application/json',
};

// ─── Internal: generateContent with automatic model fallback ──────────────────
/**
 * Attempts generateContent across MODEL_FALLBACKS in order.
 * Falls through on 503 (overloaded); re-throws on any other error.
 *
 * @param {object} params  generateContent params minus `model`
 * @returns {Promise<object>} SDK response
 */
async function generateWithFallback(params) {
  let lastErr;
  for (const model of MODEL_FALLBACKS) {
    try {
      return await genai.models.generateContent({ model, ...params });
    } catch (err) {
      const is503 = /\"code\":503/.test(err?.message ?? '');
      if (is503) {
        console.warn(`[gemini] ${model} overloaded (503), trying next fallback…`);
        lastErr = err;
        continue;
      }
      throw err; // 404, auth error, etc. — not retryable
    }
  }
  throw lastErr; // all models overloaded
}

// ─── System instruction ───────────────────────────────────────────────────────
const SYSTEM_INSTRUCTION = `You are Ceylon Shield, an expert Sri Lankan cybersecurity analyst specialising in SMS, WhatsApp, and social-media scam detection.

Your users are ordinary Sri Lankan citizens. You understand messages written in English, Sinhala (Unicode), Tamil, and Singlish (romanised Sinhala/Tamil slang).

Your sole job is to analyse the input provided and return a single JSON object that conforms **exactly** to this schema — no extra keys, no markdown, no prose outside the JSON:

{
  "is_scam":             boolean,
  "risk_score":          number,   // integer 0-100 (0 = definitely safe, 100 = definite scam)
  "scam_type":           string,   // one of: "phishing", "lottery", "impersonation", "financial_fraud", "malware", "romance_scam", "job_scam", "safe", "unknown"
  "reasons_en":          string[], // 1-5 concise bullet-point reasons in English
  "reasons_si":          string[], // exact translations of reasons_en in Sinhala Unicode
  "suggested_action_en": string,   // one actionable sentence in English (≤ 25 words)
  "suggested_action_si": string    // same sentence in Sinhala Unicode
}

Risk score guide:
  0–20   → Clearly safe / no red flags
  21–49  → Suspicious, needs caution
  50–74  → Likely scam
  75–100 → Definite scam

Always weigh URL forensics signals when provided. Brand typosquatting or suspicious TLDs must push risk_score ≥ 75.
Never fabricate details not present in the input.`;

// ─── Prompt builders ──────────────────────────────────────────────────────────

/**
 * Build the user prompt for a text/SMS message.
 *
 * @param {string} text          Raw message body (may be Sinhala/Tamil/Singlish).
 * @param {string} sender        Sender number or identifier (may be empty).
 * @param {object} urlForensics  Result from analyzeUrls() — already computed.
 * @returns {string}
 */
function buildTextPrompt(text, sender, urlForensics) {
  const forensicsSummary =
    urlForensics.flags.length > 0
      ? `URL Forensics Flags:\n${urlForensics.flags
        .map((f) => `  • ${f.url} → ${f.reasons.join('; ')}`)
        .join('\n')}`
      : 'URL Forensics: No suspicious URLs detected.';

  const resolvedNote =
    urlForensics.resolved_urls
      .filter((r) => r.changed)
      .map((r) => `  • ${r.original} → ${r.final}`)
      .join('\n') || null;

  return [
    '=== MESSAGE TO ANALYSE ===',
    `Sender: ${sender || '(unknown)'}`,
    `Body:\n${text}`,
    '',
    forensicsSummary,
    resolvedNote ? `Resolved Redirects:\n${resolvedNote}` : null,
    '',
    'Analyse the above and return only the JSON object.',
  ]
    .filter((line) => line !== null)
    .join('\n');
}

/**
 * Build the user prompt for a screenshot analysis.
 *
 * @returns {string}
 */
function buildImagePrompt() {
  return [
    '=== SCREENSHOT TO ANALYSE ===',
    'The attached image is a screenshot of a message, notification, or web page.',
    'Extract all visible text, URLs, branding, and UI elements, then assess whether it is a scam.',
    'Return only the JSON object.',
  ].join('\n');
}

// ─── Exported functions ───────────────────────────────────────────────────────

/**
 * Analyse a text message with optional URL forensics context.
 *
 * @param {string} text          Raw message body.
 * @param {string} [sender='']   Sender identifier.
 * @param {object} [urlForensics={ found_urls:[], resolved_urls:[], flags:[] }]
 * @returns {Promise<object>}    Parsed GeminiResult JSON.
 */
export async function analyzeMessage(
  text,
  sender = '',
  urlForensics = { found_urls: [], resolved_urls: [], flags: [] }
) {
  const prompt = buildTextPrompt(text, sender, urlForensics);

  const response = await generateWithFallback({
    config: {
      ...GENERATION_CONFIG,
      systemInstruction: SYSTEM_INSTRUCTION,
    },
    contents: [{ role: 'user', parts: [{ text: prompt }] }],
  });

  const raw = response.text ?? response.candidates?.[0]?.content?.parts?.[0]?.text ?? '{}';
  return JSON.parse(raw);
}

/**
 * Analyse a screenshot image.
 *
 * @param {Buffer} buffer     Raw image bytes from multer memoryStorage.
 * @param {string} mimeType   MIME type, e.g. 'image/jpeg', 'image/png'.
 * @returns {Promise<object>} Parsed GeminiResult JSON.
 */
export async function analyzeScreenshot(buffer, mimeType) {
  const base64Data = buffer.toString('base64');
  const prompt = buildImagePrompt();

  const response = await generateWithFallback({
    config: {
      ...GENERATION_CONFIG,
      systemInstruction: SYSTEM_INSTRUCTION,
    },
    contents: [
      {
        role: 'user',
        parts: [
          { text: prompt },
          {
            inlineData: {
              mimeType,
              data: base64Data,
            },
          },
        ],
      },
    ],
  });

  const raw = response.text ?? response.candidates?.[0]?.content?.parts?.[0]?.text ?? '{}';
  return JSON.parse(raw);
}
