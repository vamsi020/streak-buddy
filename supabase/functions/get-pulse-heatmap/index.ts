/**
 * Edge Function: `GET /functions/v1/get-pulse-heatmap`
 *
 * Public aggregate heatmap over canonical topics x coarse regions x windows,
 * with optional topic drill-down (complete-week trend + top regions). All
 * `k >= 20` suppression, rollup, and nearest-5 rounding is already enforced by
 * `public_pulse_heatmap` / `public_pulse_heatmap_trend` and re-validated here
 * defensively before emission (ADR 010, ADR 011).
 *
 * Wire contract:
 *   - Auth: Bearer Supabase JWT (`verify_jwt = true`); `401 token_missing` /
 *     `401 invalid_token`.
 *   - Query: `window=7d|30d|all` (default `7d`), optional `topic_id` (retired
 *     aliases resolve to canonical; unknown/cycle/dangling -> `invalid_topic`).
 *   - Coarse caller region comes only from geo headers; raw IP headers are
 *     never read, stored, logged, or echoed.
 */

import {
  createSupabaseServiceClient,
  createSupabaseTokenVerifier,
  type PulseHeatmapCellRow,
  type PulseHeatmapTrendRow,
  type PulseTopicCatalogRow,
  readSupabaseEnvConfig,
  requireAuthUser,
  type TokenVerifier,
} from "../_shared/auth.ts";
import {
  errorResponse,
  jsonResponse,
  logSafeEvent,
  requireGetMethod,
  resolveRequestId,
} from "../_shared/http.ts";
import {
  formatUtcIsoWeekKey,
  formatUtcTimestamp,
  isValidUtcIsoWeekKey,
} from "../_shared/iso_week.ts";
import { deriveRegionCode, extractCountryCode } from "../_shared/region.ts";
import { resolveCanonicalTopicId } from "../_shared/taxonomy.ts";

export const PULSE_HEATMAP_MIN_K = 20;
export const PULSE_HEATMAP_ROUNDING_STEP = 5;
export const PULSE_HEATMAP_ROLLUP_ORDER = ["region", "country", "omit"] as const;
export const PULSE_HEATMAP_MAX_TREND_WEEKS = 12;
export const PULSE_HEATMAP_MAX_TOP_REGIONS = 5;
export const PULSE_HEATMAP_WINDOW_VALUES = ["7d", "30d", "all"] as const;

export type PulseHeatmapWindow = (typeof PULSE_HEATMAP_WINDOW_VALUES)[number];

export interface GetPulseHeatmapDeps {
  verifyToken: TokenVerifier;
  listTopics: () => Promise<readonly PulseTopicCatalogRow[]>;
  listHeatmapCells: (
    window: PulseHeatmapWindow,
    canonicalTopicId: string | null,
  ) => Promise<readonly PulseHeatmapCellRow[]>;
  listTrend: (
    canonicalTopicId: string,
    beforeIsoWeekKey: string,
  ) => Promise<readonly PulseHeatmapTrendRow[]>;
  now?: () => Date;
}

interface WireTrendPoint {
  period_key: string;
  contributors_rounded: number;
  writings_rounded: number;
}

interface WireTopRegion {
  region_code: string;
  region_level: string;
  contributors_rounded: number;
  writings_rounded: number;
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function isCommittedString(value: unknown): value is string {
  return typeof value === "string" &&
    value.length > 0 &&
    value.trim() === value;
}

function isRoundedCountAtLeastMinK(value: unknown): value is number {
  return typeof value === "number" &&
    Number.isSafeInteger(value) &&
    value >= PULSE_HEATMAP_MIN_K &&
    value % PULSE_HEATMAP_ROUNDING_STEP === 0;
}

function isWindow(value: string): value is PulseHeatmapWindow {
  return (PULSE_HEATMAP_WINDOW_VALUES as readonly string[]).includes(value);
}

function compareStrings(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

function regionLevelRank(level: string): number {
  return level === "region" ? 0 : 1;
}

function isInCallerCountry(
  regionCode: string,
  callerCountry: string,
): boolean {
  if (callerCountry === "ZZ") {
    return false;
  }
  return regionCode === callerCountry ||
    regionCode.startsWith(`${callerCountry}-`);
}

function validateCellRow(
  raw: unknown,
  window: PulseHeatmapWindow,
): PulseHeatmapCellRow {
  if (!isRecord(raw)) {
    throw new Error("malformed heatmap cell");
  }
  const topicId = raw.topic_id;
  const regionCode = raw.region_code;
  const regionLevel = raw.region_level;
  const periodKey = raw.period_key;
  const contributorsRounded = raw.contributors_rounded;
  const writingsRounded = raw.writings_rounded;

  if (!isCommittedString(topicId) || !isCommittedString(regionCode)) {
    throw new Error("malformed heatmap cell identifiers");
  }
  if (regionLevel !== "region" && regionLevel !== "country") {
    throw new Error("malformed heatmap region_level");
  }
  if (!isCommittedString(periodKey) || periodKey !== window) {
    throw new Error("malformed heatmap period_key");
  }
  if (
    !isRoundedCountAtLeastMinK(contributorsRounded) ||
    !isRoundedCountAtLeastMinK(writingsRounded) ||
    writingsRounded < contributorsRounded
  ) {
    throw new Error("malformed heatmap rounded counts");
  }

  return {
    topic_id: topicId,
    region_code: regionCode,
    region_level: regionLevel,
    period_key: periodKey,
    contributors_rounded: contributorsRounded,
    writings_rounded: writingsRounded,
  };
}

function validateTrendRow(raw: unknown): WireTrendPoint {
  if (!isRecord(raw)) {
    throw new Error("malformed heatmap trend row");
  }
  const periodKey = raw.period_key;
  const contributorsRounded = raw.contributors_rounded;
  const writingsRounded = raw.writings_rounded;

  if (
    typeof periodKey !== "string" || !isValidUtcIsoWeekKey(periodKey)
  ) {
    throw new Error("malformed heatmap trend period_key");
  }
  if (
    !isRoundedCountAtLeastMinK(contributorsRounded) ||
    !isRoundedCountAtLeastMinK(writingsRounded) ||
    writingsRounded < contributorsRounded
  ) {
    throw new Error("malformed heatmap trend rounded counts");
  }

  return {
    period_key: periodKey,
    contributors_rounded: contributorsRounded,
    writings_rounded: writingsRounded,
  };
}

function sortCells(
  cells: PulseHeatmapCellRow[],
  callerCountry: string,
): PulseHeatmapCellRow[] {
  return [...cells].sort((a, b) => {
    const aGroup = isInCallerCountry(a.region_code, callerCountry) ? 0 : 1;
    const bGroup = isInCallerCountry(b.region_code, callerCountry) ? 0 : 1;
    if (aGroup !== bGroup) {
      return aGroup - bGroup;
    }
    const topicCmp = compareStrings(a.topic_id, b.topic_id);
    if (topicCmp !== 0) {
      return topicCmp;
    }
    const levelCmp = regionLevelRank(a.region_level) -
      regionLevelRank(b.region_level);
    if (levelCmp !== 0) {
      return levelCmp;
    }
    return compareStrings(a.region_code, b.region_code);
  });
}

function buildTopRegions(cells: readonly PulseHeatmapCellRow[]): WireTopRegion[] {
  return [...cells]
    .sort((a, b) => {
      if (b.contributors_rounded !== a.contributors_rounded) {
        return b.contributors_rounded - a.contributors_rounded;
      }
      const levelCmp = regionLevelRank(a.region_level) -
        regionLevelRank(b.region_level);
      if (levelCmp !== 0) {
        return levelCmp;
      }
      return compareStrings(a.region_code, b.region_code);
    })
    .slice(0, PULSE_HEATMAP_MAX_TOP_REGIONS)
    .map((cell) => ({
      region_code: cell.region_code,
      region_level: cell.region_level,
      contributors_rounded: cell.contributors_rounded,
      writings_rounded: cell.writings_rounded,
    }));
}

function buildTrend(
  rows: readonly PulseHeatmapTrendRow[],
  currentIsoWeekKey: string,
): WireTrendPoint[] {
  const validated = (rows ?? []).map(validateTrendRow);
  const complete = validated.filter((point) =>
    point.period_key < currentIsoWeekKey
  );
  complete.sort((a, b) => compareStrings(a.period_key, b.period_key));
  for (let i = 1; i < complete.length; i++) {
    if (complete[i].period_key === complete[i - 1].period_key) {
      throw new Error("duplicate heatmap trend period_key");
    }
  }
  return complete.slice(-PULSE_HEATMAP_MAX_TREND_WEEKS);
}

function logInternalError(requestId: string): Response {
  logSafeEvent("error", "pulse_heatmap_internal_error", {
    requestId,
    status: 500,
    code: "internal_error",
  });
  return errorResponse(
    500,
    "internal_error",
    "Unable to load pulse heatmap right now.",
  );
}

export async function handleGetPulseHeatmap(
  req: Request,
  deps: GetPulseHeatmapDeps,
): Promise<Response> {
  const methodError = requireGetMethod(req);
  if (methodError) {
    return methodError;
  }

  const requestId = resolveRequestId(req);
  const auth = await requireAuthUser(req, deps.verifyToken);
  if (!auth.ok) {
    logSafeEvent("warn", "pulse_heatmap_auth_failed", {
      requestId,
      status: auth.response.status,
    });
    return auth.response;
  }

  const url = new URL(req.url);
  const rawWindow = url.searchParams.get("window");
  const windowValue = rawWindow === null ? "7d" : rawWindow;
  if (!isWindow(windowValue)) {
    logSafeEvent("warn", "pulse_heatmap_invalid_window", {
      requestId,
      status: 400,
      code: "invalid_window",
    });
    return errorResponse(
      400,
      "invalid_window",
      "window must be one of 7d, 30d, or all.",
    );
  }

  const rawTopicId = url.searchParams.get("topic_id");
  let canonicalTopicId: string | null = null;
  if (rawTopicId !== null) {
    if (rawTopicId.trim().length === 0) {
      logSafeEvent("warn", "pulse_heatmap_invalid_topic", {
        requestId,
        status: 400,
        code: "invalid_topic",
      });
      return errorResponse(
        400,
        "invalid_topic",
        "topic_id must be a known canonical or retired alias topic ID.",
      );
    }

    try {
      const topics = await deps.listTopics();
      canonicalTopicId = resolveCanonicalTopicId(rawTopicId, topics);
    } catch {
      return logInternalError(requestId);
    }

    if (canonicalTopicId === null) {
      logSafeEvent("warn", "pulse_heatmap_invalid_topic", {
        requestId,
        status: 400,
        code: "invalid_topic",
      });
      return errorResponse(
        400,
        "invalid_topic",
        "topic_id must be a known canonical or retired alias topic ID.",
      );
    }
  }

  try {
    const nowDate = (deps.now ?? (() => new Date()))();
    const generatedAt = formatUtcTimestamp(nowDate);

    const rawCells = await deps.listHeatmapCells(windowValue, canonicalTopicId);
    let cells = (rawCells ?? []).map((row) => validateCellRow(row, windowValue));
    if (canonicalTopicId !== null) {
      cells = cells.filter((cell) => cell.topic_id === canonicalTopicId);
    }

    const callerCountry = extractCountryCode(deriveRegionCode(req.headers));
    const sortedCells = sortCells(cells, callerCountry);
    const suppressedNotice = !sortedCells.some((cell) =>
      isInCallerCountry(cell.region_code, callerCountry)
    );

    let trend: WireTrendPoint[] | null = null;
    let topRegions: WireTopRegion[] | null = null;
    if (canonicalTopicId !== null) {
      const currentIsoWeekKey = formatUtcIsoWeekKey(nowDate);
      const rawTrend = await deps.listTrend(
        canonicalTopicId,
        currentIsoWeekKey,
      );
      trend = buildTrend(rawTrend, currentIsoWeekKey);
      topRegions = buildTopRegions(sortedCells);
    }

    const response: Record<string, unknown> = {
      window: windowValue,
      min_k: PULSE_HEATMAP_MIN_K,
      rounding_step: PULSE_HEATMAP_ROUNDING_STEP,
      rollup_order: [...PULSE_HEATMAP_ROLLUP_ORDER],
      approximate_location_disclaimer: true,
      generated_at: generatedAt,
      cells: sortedCells.map((cell) => ({
        topic_id: cell.topic_id,
        region_code: cell.region_code,
        region_level: cell.region_level,
        period_key: cell.period_key,
        contributors_rounded: cell.contributors_rounded,
        writings_rounded: cell.writings_rounded,
      })),
      suppressed_notice: suppressedNotice,
    };
    if (canonicalTopicId !== null) {
      response.trend = trend;
      response.top_regions = topRegions;
    }

    logSafeEvent("info", "pulse_heatmap_ok", { requestId, status: 200 });
    return jsonResponse(200, response);
  } catch {
    return logInternalError(requestId);
  }
}

if (import.meta.main) {
  const env = readSupabaseEnvConfig();
  const verifyToken = createSupabaseTokenVerifier(env);
  const client = createSupabaseServiceClient(env);

  Deno.serve((req) =>
    handleGetPulseHeatmap(req, {
      verifyToken,
      listTopics: client.listPulseTopics,
      listHeatmapCells: client.listHeatmapCells,
      listTrend: client.listHeatmapTrend,
    })
  );
}
