/**
 * server.js
 * Ceylon Shield – Express API Server
 *
 * Routes:
 *   GET  /health           → liveness probe
 *   POST /api/analyze-text → returns { url_forensics }
 *
 * NOTE: Gemini API integration is intentionally omitted in this iteration.
 */

import 'dotenv/config';
import express from 'express';
import cors from 'cors';
import { analyzeUrls } from './services/urlForensics.js';

const app = express();
const PORT = process.env.PORT ?? 3000;

// ─── Middleware ───────────────────────────────────────────────────────────────
app.use(cors());
app.use(express.json());

// ─── Routes ──────────────────────────────────────────────────────────────────

/**
 * GET /health
 * Simple liveness / readiness probe used by CI and the Flutter app.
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
 *   { "text": "<raw SMS or WhatsApp message body>" }
 *
 * Response (JSON):
 *   { "url_forensics": { found_urls, resolved_urls, flags } }
 */
app.post('/api/analyze-text', async (req, res) => {
  const { text } = req.body ?? {};

  if (typeof text !== 'string' || text.trim() === '') {
    return res.status(400).json({
      error: 'Request body must contain a non-empty "text" string field.',
    });
  }

  try {
    const url_forensics = await analyzeUrls(text);
    return res.json({ url_forensics });
  } catch (err) {
    console.error('[analyze-text] Unexpected error:', err);
    return res.status(500).json({ error: 'Internal server error.' });
  }
});

// ─── Start ────────────────────────────────────────────────────────────────────
app.listen(PORT, () => {
  console.log(`🛡️  Ceylon Shield API listening on http://localhost:${PORT}`);
  console.log(`   Health check → GET  http://localhost:${PORT}/health`);
  console.log(`   Analyze text → POST http://localhost:${PORT}/api/analyze-text`);
});
