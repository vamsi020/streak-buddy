/**
 * Coarse region derivation from standard Edge geo headers (ADR 011, D5).
 *
 * Security invariant: raw IP headers (`x-forwarded-for`, `cf-connecting-ip`,
 * `x-real-ip`, `true-client-ip`, `forwarded`, etc.) are NEVER read, stored,
 * logged, or echoed. Only coarse geo headers are consulted.
 */

const COUNTRY_RE = /^[A-Z]{2}$/;
const SUBDIVISION_RE = /^[A-Z0-9]{1,3}$/;
const ISO_3166_2_RE = /^([A-Z]{2})-([A-Z0-9]{1,3})$/;

// Special sentinel codes emitted by CDN/proxy layers for unknown or Tor traffic.
const UNKNOWN_COUNTRY_CODES = new Set(["XX", "T1", "ZZ"]);

function normalizeCountry(raw: string | null): string | null {
  if (!raw) {
    return null;
  }
  const code = raw.trim().toUpperCase();
  if (!COUNTRY_RE.test(code) || UNKNOWN_COUNTRY_CODES.has(code)) {
    return null;
  }
  return code;
}

function normalizeSubdivision(raw: string | null): string | null {
  if (!raw) {
    return null;
  }
  const code = raw.trim().toUpperCase();
  if (!SUBDIVISION_RE.test(code)) {
    return null;
  }
  return code;
}

function combineRegion(
  rawCountry: string | null,
  rawSubdivision: string | null,
): string | null {
  const country = normalizeCountry(rawCountry);
  if (!country) {
    return null;
  }
  const subdivision = normalizeSubdivision(rawSubdivision);
  return subdivision ? `${country}-${subdivision}` : country;
}

/**
 * Derives a coarse ISO 3166-2 region code (e.g., `IN-MH`, `US-CA`), or a
 * 2-letter ISO 3166-1 country code (`IN`, `US`) when subdivision is absent, or
 * `ZZ` as the safe local/unknown fallback.
 */
export function deriveRegionCode(headers: Headers): string {
  // 1. Cloudflare geo headers
  const cf = combineRegion(
    headers.get("cf-ipcountry"),
    headers.get("cf-region-code"),
  );
  if (cf) {
    return cf;
  }

  // 2. Vercel Edge geo headers
  const vercel = combineRegion(
    headers.get("x-vercel-ip-country"),
    headers.get("x-vercel-ip-country-region"),
  );
  if (vercel) {
    return vercel;
  }

  // 3. Generic edge geo headers
  const generic = combineRegion(
    headers.get("x-geo-country"),
    headers.get("x-geo-region"),
  );
  if (generic) {
    return generic;
  }

  // 4. Fly.io client region header (only accepted when formatted as ISO code,
  // ignoring 3-letter airport POP codes like `iad`).
  const flyRaw = headers.get("fly-client-region")?.trim().toUpperCase() ?? null;
  if (flyRaw) {
    const match = ISO_3166_2_RE.exec(flyRaw);
    if (match && !UNKNOWN_COUNTRY_CODES.has(match[1])) {
      return `${match[1]}-${match[2]}`;
    }
    const country = normalizeCountry(flyRaw);
    if (country) {
      return country;
    }
  }

  return "ZZ";
}

/**
 * Extracts the 2-letter country prefix from a coarse region code (`IN-MH` -> `IN`).
 */
export function extractCountryCode(regionCode: string): string {
  const upper = regionCode.trim().toUpperCase();
  const match = ISO_3166_2_RE.exec(upper);
  if (match && !UNKNOWN_COUNTRY_CODES.has(match[1])) {
    return match[1];
  }
  const country = normalizeCountry(upper);
  return country ?? "ZZ";
}
