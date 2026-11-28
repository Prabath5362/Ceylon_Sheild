/**
 * server.js
 * Ceylon Shield – Express API Server
 *
 * Routes:
 *   GET  /health              → liveness probe
 *   POST /api/analyze-text   → { url_forensics, gemini_analysis }
 *   POST /api/analyze-image  → { gemini_analysis }
 *
 * Design:
 *   - Stateless, zero message logging.
 *   - URL forensics + Gemini run in parallel on analyze-text.
 *   - If Gemini is unreachable, url_forensics is still returned (graceful degradation).
 */

import 'dotenv/config';
import express from 'express';
import cors from 'cors';
import multer from 'multer';

import { analyzeUrls } from './services/urlForensics.js';
import { analyzeMessage, analyzeScreenshot } from './services/geminiService.js';

// ─── App setup ────────────────────────────────────────────────────────────────
const app = express();
const PORT = process.env.PORT ?? 3000;

// In-memory storage only – never touch disk, never persist user data
const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 10 * 1024 * 1024 }, // 10 MB guard
  fileFilter(_req, file, cb) {
    const allowed = ['image/jpeg', 'image/png', 'image/webp', 'image/gif'];
    if (allowed.includes(file.mimetype)) {
      cb(null, true);
    } else {
      cb(new Error(`Unsupported file type: ${file.mimetype}`));
    }
  },
});

// ─── Helpers ─────────────────────────────────────────────────────────────────

/**
 * Classify whether a thrown error is a network-layer failure
 * (Gemini API endpoint unreachable, firewall block, DNS failure, etc.)
 */
function isNetworkError(err) {
  const causeCode = err?.cause?.code ?? '';
  return (
    err?.message === 'fetch failed' ||
    causeCode === 'UND_ERR_CONNECT_TIMEOUT' ||
    causeCode === 'UND_ERR_SOCKET' ||
    causeCode.startsWith('ECONNREFUSED') ||
    causeCode.startsWith('ENOTFOUND') ||
    causeCode.startsWith('ETIMEDOUT') ||
    causeCode.startsWith('ENETUNREACH')
  );
}

// ─── Middleware ───────────────────────────────────────────────────────────────
app.use(cors());
app.use(express.json());

// ─── Routes ──────────────────────────────────────────────────────────────────

/**
 * GET /health
 */
app.get('/health', (_req, res) => {
  res.json({
    status: 'ok',
    service: 'Ceylon Shield API',
    timestamp: new Date().toISOString(),
  });
});

/**
 * POST /api/analyze-text
 *
 * Body (JSON):
 *   { "text": "<message>", "sender": "<optional>" }
 *
 * Response:
 *   {
 *     "url_forensics":    { found_urls, resolved_urls, flags },
 *     "gemini_analysis":  { is_scam, risk_score, scam_type,
 *                           reasons_en, reasons_si,
 *                           suggested_action_en, suggested_action_si }
 *                         | null   ← when Gemini is unreachable
 *     "gemini_error":     string | undefined
 *   }
 *
 * url_forensics is ALWAYS returned even when Gemini is down.
 */
app.post('/api/analyze-text', async (req, res) => {
  const { text, sender = '' } = req.body ?? {};

  if (typeof text !== 'string' || text.trim() === '') {
    return res.status(400).json({
      error: 'Request body must contain a non-empty "text" string field.',
    });
  }

  // ── Run URL forensics and a first-pass Gemini prompt in parallel ──────────
  // Forensics result is needed as context for Gemini, so we await it first,
  // then fire Gemini. Both share the same wall-clock window because forensics
  // is I/O-bound (fetch with 3 s timeout) and Gemini is a separate API call.
  let url_forensics;
  try {
    url_forensics = await analyzeUrls(text);
  } catch (err) {
    console.error('[analyze-text] URL forensics error:', err?.message ?? err);
    url_forensics = { found_urls: [], resolved_urls: [], flags: [] };
  }

  // ── Gemini analysis ───────────────────────────────────────────────────────
  let gemini_analysis = null;
  let gemini_error;

  try {
    gemini_analysis = await analyzeMessage(text, sender, url_forensics);
  } catch (err) {
    if (isNetworkError(err)) {
      console.error(
        '[analyze-text] Gemini unreachable:',
        err.cause?.code ?? err.message
      );
      gemini_error =
        'Gemini API is unreachable. Check network connectivity or set GEMINI_API_BASE_URL in .env.';
    } else {
      console.error('[analyze-text] Gemini error:', err?.message ?? err);
      gemini_error = 'Gemini analysis failed: ' + (err?.message ?? 'unknown error');
    }
  }

  const body = { url_forensics, gemini_analysis };
  if (gemini_error) body.gemini_error = gemini_error;

  return res.json(body);
});

/**
 * POST /api/analyze-image
 *
 * Multipart field: image (JPEG / PNG / WEBP / GIF, ≤ 10 MB)
 *
 * Response:
 *   { "gemini_analysis": {...} | null, "gemini_error"?: string }
 */
app.post('/api/analyze-image', upload.single('image'), async (req, res) => {
  if (!req.file) {
    return res.status(400).json({
      error: 'Multipart field "image" is required (JPEG, PNG, WEBP, or GIF).',
    });
  }

  let gemini_analysis = null;
  let gemini_error;

  try {
    gemini_analysis = await analyzeScreenshot(req.file.buffer, req.file.mimetype);
  } catch (err) {
    if (isNetworkError(err)) {
      console.error(
        '[analyze-image] Gemini unreachable:',
        err.cause?.code ?? err.message
      );
      gemini_error =
        'Gemini API is unreachable. Check network connectivity or set GEMINI_API_BASE_URL in .env.';
    } else {
      console.error('[analyze-image] Gemini error:', err?.message ?? err);
      gemini_error = 'Gemini analysis failed: ' + (err?.message ?? 'unknown error');
    }
  }

  const body = { gemini_analysis };
  if (gemini_error) body.gemini_error = gemini_error;
  return res.json(body);
});

// ─── Multer error handler ─────────────────────────────────────────────────────
// eslint-disable-next-line no-unused-vars
app.use((err, _req, res, _next) => {
  if (err instanceof multer.MulterError || err?.message?.startsWith('Unsupported')) {
    return res.status(400).json({ error: err.message });
  }
  console.error('[unhandled]', err?.message ?? err);
  return res.status(500).json({ error: 'Internal server error.' });
});

// ─── Start ────────────────────────────────────────────────────────────────────
app.listen(PORT, () => {
  console.log(`🛡️  Ceylon Shield API  →  http://localhost:${PORT}`);
  console.log(`   GET  /health`);
  console.log(`   POST /api/analyze-text`);
  console.log(`   POST /api/analyze-image`);
});
