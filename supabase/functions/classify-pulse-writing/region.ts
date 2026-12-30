/**
 * Backwards-compatible re-export of the shared coarse region derivation
 * (ADR 011, D5). Existing `classify-pulse-writing` imports keep working.
 */

export { deriveRegionCode, extractCountryCode } from "../_shared/region.ts";
