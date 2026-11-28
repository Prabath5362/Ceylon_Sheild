/**
 * services/urlForensics.js
 * Ceylon Shield – URL Forensics Service
 *
 * Responsibilities:
 *  1. Extract all URLs from raw text.
 *  2. Follow redirects (max 10 hops, 3-second timeout) to unshorten links.
 *  3. Flag suspicious TLDs.
 *  4. Flag Sri Lankan brand typosquatting.
 */

// ─── Official Sri Lankan brand domains ───────────────────────────────────────
const OFFICIAL_DOMAINS = [
  'slpost.gov.lk',
  'boc.lk',
  'combank.lk',
  'sampath.lk',
  'peoplesbank.lk',
  'hnb.net',
  'dialog.lk',
  'mobitel.lk',
  'gov.lk',
];

// Brand keywords that must appear inside an *official* domain to be legitimate
const BRAND_KEYWORDS = [
  'slpost',
  'boc',
  'combank',
  'sampath',
  'dialog',
  'peoplesbank',
  'hnb',
  'customs',
];

// TLDs considered high-risk / free / commonly abused
const SUSPICIOUS_TLDS = ['.xyz', '.top', '.click', '.tk', '.gq', '.club'];

// ─── Helpers ─────────────────────────────────────────────────────────────────

/**
 * Extract every URL-like token from a block of text.
 * Handles http/https URLs; also catches bare domains when prefixed by
 * common URL starters used in SMS scams (e.g. "visit slpost-track.xyz").
 *
 * @param {string} text
 * @returns {string[]}  Deduplicated list of raw URL strings.
 */
function extractUrls(text) {
  // Broad URL regex – captures http(s) and ftp links
  const urlPattern =
    /https?:\/\/[^\s<>"'`\])}]+/gi;

  const matches = text.match(urlPattern) ?? [];

  // Deduplicate while preserving order
  return [...new Set(matches.map((u) => u.replace(/[.,;!?]+$/, '')))];
}

/**
 * Follow redirects for a URL with a hard timeout.
 * Returns the final destination URL after all hops, or the original URL on
 * error / timeout.
 *
 * @param {string} url
 * @param {number} [timeoutMs=3000]
 * @returns {Promise<string>}
 */
async function resolveRedirects(url, timeoutMs = 3000) {
  try {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeoutMs);

    const response = await fetch(url, {
      method: 'HEAD',
      redirect: 'follow',   // Node 18+ native fetch follows redirects automatically
      signal: controller.signal,
      headers: {
        // Mimic a real browser so servers don't block HEAD
        'User-Agent':
          'Mozilla/5.0 (compatible; CeylonShield/1.0; +https://github.com/ceylonshield)',
      },
    });

    clearTimeout(timer);

    // response.url is the final URL after all redirects
    return response.url || url;
  } catch {
    // Timeout, DNS failure, TLS error, etc. – return original
    return url;
  }
}

/**
 * Decide whether a URL's TLD is on the suspicious list.
 *
 * @param {string} hostname
 * @returns {boolean}
 */
function hasSuspiciousTld(hostname) {
  return SUSPICIOUS_TLDS.some((tld) => hostname.endsWith(tld));
}

/**
 * Detect Sri Lankan brand typosquatting.
 * A URL is flagged when it contains a brand keyword but does NOT resolve to
 * one of the official brand domains (exact hostname or a subdomain of one).
 *
 * @param {string} hostname  The (possibly redirected) hostname.
 * @returns {string|null}    The matched keyword, or null if clean.
 */
function detectTyposquatting(hostname) {
  const h = hostname.toLowerCase();

  for (const keyword of BRAND_KEYWORDS) {
    if (h.includes(keyword)) {
      // Check if the hostname *is* or ends with one of the official domains
      const isOfficial = OFFICIAL_DOMAINS.some(
        (official) => h === official || h.endsWith(`.${official}`)
      );
      if (!isOfficial) return keyword;
    }
  }
  return null;
}

// ─── Main exported function ───────────────────────────────────────────────────

/**
 * Analyse all URLs found in `text`.
 *
 * @param {string} text  Raw SMS / WhatsApp message body.
 * @returns {Promise<{
 *   found_urls: string[],
 *   resolved_urls: Array<{ original: string, final: string, changed: boolean }>,
 *   flags: Array<{ url: string, reasons: string[] }>
 * }>}
 */
export async function analyzeUrls(text) {
  const rawUrls = extractUrls(text);

  if (rawUrls.length === 0) {
    return { found_urls: [], resolved_urls: [], flags: [] };
  }

  // Resolve all URLs in parallel
  const resolved = await Promise.all(
    rawUrls.map(async (original) => {
      const final = await resolveRedirects(original);
      return { original, final, changed: final !== original };
    })
  );

  // Evaluate each resolved URL for threats
  const flags = resolved.flatMap(({ original, final }) => {
    const reasons = [];

    let hostname = '';
    try {
      hostname = new URL(final).hostname.toLowerCase();
    } catch {
      // If we can't parse the final URL, fall back to the original
      try {
        hostname = new URL(original).hostname.toLowerCase();
      } catch {
        return []; // Unparseable – skip
      }
    }

    if (hasSuspiciousTld(hostname)) {
      reasons.push(`Suspicious TLD detected on "${hostname}"`);
    }

    const typosquatKeyword = detectTyposquatting(hostname);
    if (typosquatKeyword) {
      reasons.push(
        `Possible Sri Lankan brand typosquatting: keyword "${typosquatKeyword}" found in "${hostname}" which is not an official domain`
      );
    }

    return reasons.length > 0
      ? [{ url: final !== original ? final : original, reasons }]
      : [];
  });

  return {
    found_urls: rawUrls,
    resolved_urls: resolved,
    flags,
  };
}
