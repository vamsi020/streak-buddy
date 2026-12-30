/**
 * Deterministic baseline safety screening and region-appropriate crisis
 * helpline resources for `classify-pulse-writing` (ADR 008).
 *
 * Security invariant: NEVER return, store, or log `body_text` or any matched
 * trigger substring.
 */

import { extractCountryCode } from "./region.ts";

export interface HelplineResource {
  country: string;
  name: string;
  contact: string;
  url?: string;
}

export type SafetyScreenResult =
  | { status: "ok" }
  | { status: "crisis_support"; helplines: HelplineResource[] }
  | { status: "rejected" };

export const HELPLINE_MAP_VERSION = 1;

const HELPLINE_MAP: Record<string, readonly HelplineResource[]> = {
  IN: [
    {
      country: "IN",
      name: "Tele-MANAS (National Mental Health Programme)",
      contact: "14416",
      url: "https://telemanas.mohfw.gov.in",
    },
    {
      country: "IN",
      name: "Kiran Mental Health Helpline",
      contact: "1800-599-0019",
    },
    {
      country: "IN",
      name: "AASRA",
      contact: "+91-9820466726",
      url: "https://www.aasra.info",
    },
  ],
  US: [
    {
      country: "US",
      name: "988 Suicide & Crisis Lifeline",
      contact: "988",
      url: "https://988lifeline.org",
    },
    {
      country: "US",
      name: "Crisis Text Line",
      contact: "Text HOME to 741741",
      url: "https://www.crisistextline.org",
    },
  ],
  GB: [
    {
      country: "GB",
      name: "Samaritans",
      contact: "116 123",
      url: "https://www.samaritans.org",
    },
    {
      country: "GB",
      name: "NHS Mental Health Support",
      contact: "111",
      url: "https://www.nhs.uk/mental-health",
    },
  ],
  CA: [
    {
      country: "CA",
      name: "988 Suicide Crisis Helpline",
      contact: "988",
      url: "https://988.ca",
    },
  ],
  AU: [
    {
      country: "AU",
      name: "Lifeline Australia",
      contact: "13 11 14",
      url: "https://www.lifeline.org.au",
    },
    {
      country: "AU",
      name: "Beyond Blue",
      contact: "1300 22 4636",
      url: "https://www.beyondblue.org.au",
    },
  ],
  GLOBAL: [
    {
      country: "GLOBAL",
      name: "Find A Helpline",
      contact: "Visit findahelpline.com for free, confidential local support",
      url: "https://findahelpline.com",
    },
  ],
};

/**
 * Returns private, region-appropriate helpline resources for the given coarse
 * region code (`IN-MH` -> `IN`, unknown -> `GLOBAL`).
 */
export function getHelplinesForRegion(regionCode: string): HelplineResource[] {
  const country = extractCountryCode(regionCode);
  const resources = HELPLINE_MAP[country] ?? HELPLINE_MAP.GLOBAL;
  return resources.map((item) => ({ ...item }));
}

const CRISIS_PATTERNS: readonly RegExp[] = [
  /\bkill(?:ing)?\s+myself\b/i,
  /\bend\s+my\s+life\b/i,
  /\btake\s+my\s+(?:own\s+)?life\b/i,
  /\bwant(?:ing)?\s+to\s+die\b/i,
  /\bcommit(?:ting)?\s+suicide\b/i,
  /\bsuicid(?:al|e)\s+(?:thoughts?|ideation|plan)\b/i,
  /\b(?:hurt|harm)(?:ing)?\s+myself\b/i,
  /\bself[-\s]?harm(?:ing)?\b/i,
  /\bno\s+reason\s+to\s+live\b/i,
  /\bbetter\s+off\s+dead\b/i,
  /\boverdos(?:e|ing)\s+myself\b/i,
  /\bhang(?:ing)?\s+myself\b/i,
];

const THREAT_HARASSMENT_PATTERNS: readonly RegExp[] = [
  /\bi\s+(?:will|am\s+going\s+to|'m\s+going\s+to|gonna)\s+(?:kill|murder|hurt|shoot|stab)\s+you\b/i,
  /\bbomb\s+threat\b/i,
  /\bgoing\s+to\s+shoot\s+up\b/i,
  /\bi\s+will\s+(?:doxx?|swat)\s+you\b/i,
];

const SPAM_PATTERNS: readonly RegExp[] = [
  /(.)\1{24,}/s,
  /\bfree\s+crypto\s+giveaway\b/i,
  /\bbuy\s+cheap\s+viagra\b/i,
  /\bclick\s+here\s+to\s+claim\s+your\s+prize\b/i,
  /\bdm\s+me\s+on\s+telegram\s+for\b/i,
];

const URL_RE = /https?:\/\/\S+/gi;
const MAX_URLS_BEFORE_SPAM = 3;

/**
 * Runs deterministic baseline safety screening on transient `bodyText` in
 * memory. Crisis support checks take priority over rejection checks so a
 * distressed writer always receives help resources rather than a rejection.
 */
export function runSafetyScreen(
  bodyText: string,
  regionCode: string,
): SafetyScreenResult {
  const normalized = bodyText.replace(/\s+/g, " ").trim();

  for (const pattern of CRISIS_PATTERNS) {
    if (pattern.test(normalized)) {
      return {
        status: "crisis_support",
        helplines: getHelplinesForRegion(regionCode),
      };
    }
  }

  for (const pattern of THREAT_HARASSMENT_PATTERNS) {
    if (pattern.test(normalized)) {
      return { status: "rejected" };
    }
  }

  for (const pattern of SPAM_PATTERNS) {
    if (pattern.test(normalized)) {
      return { status: "rejected" };
    }
  }

  const urls = normalized.match(URL_RE);
  if (urls && urls.length >= MAX_URLS_BEFORE_SPAM) {
    return { status: "rejected" };
  }

  return { status: "ok" };
}
