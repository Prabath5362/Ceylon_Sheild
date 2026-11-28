import 'dotenv/config';
import { GoogleGenAI } from '@google/genai';
const ai = new GoogleGenAI({ apiKey: process.env.GEMINI_API_KEY });

const models = [
  'gemini-3.8-flash',
  'gemini-3.5-flash',
  'gemini-2.5-flash-lite',
  'gemini-2.5-flash-lite-preview-06-17',
  'gemini-2.5-flash-8b',
  'gemini-2.5-flash-8b-001',
  'gemini-2.5-pro',
];

for (const m of models) {
  try {
    const r = await ai.models.generateContent({ model: m, contents: 'Say OK in one word.' });
    console.log(m, '→ SUCCESS:', r.text?.slice(0, 40));
  } catch (e) {
    const msg = String(e.message ?? '');
    const codeMatch = msg.match(/"code":(\d+)/);
    const code = codeMatch ? codeMatch[1] : '???';
    console.log(m, `→ FAIL code=${code}:`, msg.slice(0, 120));
  }
}
