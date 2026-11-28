import 'dotenv/config';
import { analyzeUrls } from '../services/urlForensics.js';
import { analyzeMessage } from '../services/geminiService.js';

console.time('total');
const text = 'Your parcel is held. Pay Rs.250 at http://slpost-track.xyz';
const url_forensics = await analyzeUrls(text);
const gemini_analysis = await analyzeMessage(text, 'SLPost-Info', url_forensics);
console.timeEnd('total');
console.log(JSON.stringify({ url_forensics, gemini_analysis }, null, 2));
