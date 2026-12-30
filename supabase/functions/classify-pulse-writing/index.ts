/**
 * Edge Function: `POST /functions/v1/classify-pulse-writing`
 *
 * Classifies a Social Pulse writing transiently in memory without persisting or
 * logging plaintext `body_text` or raw IP addresses (ADR 008, ADR 010, ADR 011).
 *
 * Wire contract:
 *   - Auth: Bearer Supabase JWT + Ed25519 `SignedPayload` (`purpose: "pulse_classify"`)
 *   - Rate limit: 20 requests / 10-minute window per authenticated user
 *   - Ownership & revision check against `public.pulse_writings`
 *   - Deterministic safety pass (`ok`, `crisis_support`, `rejected`)
 *   - Deterministic weighted keyword/phrase classifier over active `pulse_topics`
 *   - Idempotent upsert into `public.pulse_classifications` keyed by `(writing_id, revision)`
 */

import {
  createSupabaseServiceClient,
  createSupabaseTokenVerifier,
  type DeviceIdentityRow,
  type PulseTopicCatalogRow,
  type PulseWritingAuthRow,
  readSupabaseEnvConfig,
  requireAuthUser,
  RestError,
  type TokenVerifier,
} from "../_shared/auth.ts";
import { isPlainObject } from "../_shared/canonical.ts";
import {
  errorResponse,
  jsonResponse,
  logSafeEvent,
  readJsonBody,
  requirePostMethod,
} from "../_shared/http.ts";
import { validateSignedPayload } from "../_shared/signed_payload.ts";
import { classifyText } from "./classifier.ts";
import { deriveRegionCode } from "./region.ts";
import { runSafetyScreen } from "./safety.ts";

export const MAX_BODY_CHARS = 10_000;
export const RATE_LIMIT_MAX_REQUESTS = 20;
export const RATE_LIMIT_WINDOW_MS = 10 * 60 * 1000;

const MS_PER_HOUR = 60 * 60 * 1000;
const MS_PER_DAY = 24 * MS_PER_HOUR;
const PLAUSIBILITY_OFFSET_MS = 14 * MS_PER_HOUR;

const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const WEEK_KEY_RE = /^(\d{4})-(\d{2})-(\d{2})$/;
const UTC_ISO_RE =
  /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,6}))?Z$/;

export interface ClassifyPulseWritingDeps {
  verifyToken: TokenVerifier;
  getDeviceIdentity: (publicKeyB64: string) => Promise<DeviceIdentityRow | null>;
  getPulseWriting: (writingId: string) => Promise<PulseWritingAuthRow | null>;
  listPulseTopics: () => Promise<PulseTopicCatalogRow[]>;
  upsertPulseClassification: (input: {
    writing_id: string;
    revision: number;
    topic_ids: string[];
    region_code: string;
    classified_at: string;
    deleted_flag: boolean;
  }) => Promise<void>;
  incrementPulseRateLimit: (
    userId: string,
    windowStartIso: string,
  ) => Promise<number>;
  now?: () => Date;
}

/**
 * Parses a strict ISO-8601 UTC timestamp and round-trip validates calendar
 * date and clock components so impossible dates like `2026-02-30T12:00:00Z`
 * are rejected rather than rolled over by `Date.parse()`.
 */
export function parseStrictUtcIsoMs(raw: string): number | null {
  const match = UTC_ISO_RE.exec(raw);
  if (!match) {
    return null;
  }
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const hour = Number(match[4]);
  const minute = Number(match[5]);
  const second = Number(match[6]);
  const frac = match[7] ?? "";
  const millis = frac.length > 0 ? Number(frac.slice(0, 3).padEnd(3, "0")) : 0;

  const ms = Date.UTC(year, month - 1, day, hour, minute, second, millis);
  if (!Number.isFinite(ms)) {
    return null;
  }
  const dt = new Date(ms);
  if (
    dt.getUTCFullYear() !== year ||
    dt.getUTCMonth() !== month - 1 ||
    dt.getUTCDate() !== day ||
    dt.getUTCHours() !== hour ||
    dt.getUTCMinutes() !== minute ||
    dt.getUTCSeconds() !== second
  ) {
    return null;
  }
  return ms;
}

/**
 * Parses a `YYYY-MM-DD` string into UTC midnight epoch ms if and only if it is
 * a real Gregorian calendar date that falls on a Monday.
 */
export function parseMondayWeekKeyUtcMs(weekKey: string): number | null {
  const match = WEEK_KEY_RE.exec(weekKey);
  if (!match) {
    return null;
  }
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  if (month < 1 || month > 12 || day < 1 || day > 31) {
    return null;
  }
  const ms = Date.UTC(year, month - 1, day);
  const date = new Date(ms);
  if (
    date.getUTCFullYear() !== year ||
    date.getUTCMonth() !== month - 1 ||
    date.getUTCDate() !== day
  ) {
    return null;
  }
  // getUTCDay(): 0 = Sunday, 1 = Monday, ..., 6 = Saturday
  if (date.getUTCDay() !== 1) {
    return null;
  }
  return ms;
}

/**
 * Checks whether `weekKey` is a valid Monday `YYYY-MM-DD` whose local calendar
 * week can contain `createdAtMs` under any timezone in `[-14h, +14h]` (D4).
 *
 * Parity rule with `test/fixtures/pulse_quota_vectors.json`:
 *   weekStart - 14h <= createdAt < weekStart + 7d + 14h
 */
export function isWeekKeyPlausible(
  weekKey: string,
  createdAtMs: number,
): boolean {
  const weekStartMs = parseMondayWeekKeyUtcMs(weekKey);
  if (weekStartMs === null || !Number.isFinite(createdAtMs)) {
    return false;
  }
  const minMs = weekStartMs - PLAUSIBILITY_OFFSET_MS;
  const maxExclusiveMs = weekStartMs + 7 * MS_PER_DAY + PLAUSIBILITY_OFFSET_MS;
  return createdAtMs >= minMs && createdAtMs < maxExclusiveMs;
}

function getRateLimitWindowStartIso(nowMs: number): string {
  const floored =
    Math.floor(nowMs / RATE_LIMIT_WINDOW_MS) * RATE_LIMIT_WINDOW_MS;
  return new Date(floored).toISOString();
}

export async function handleClassifyPulseWriting(
  req: Request,
  deps: ClassifyPulseWritingDeps,
): Promise<Response> {
  const methodError = requirePostMethod(req);
  if (methodError) {
    return methodError;
  }

  const requestId = req.headers.get("x-request-id") ?? crypto.randomUUID();
  const auth = await requireAuthUser(req, deps.verifyToken);
  if (!auth.ok) {
    logSafeEvent("warn", "pulse_classify_auth_failed", {
      requestId,
      status: auth.response.status,
    });
    return auth.response;
  }

  const bodyResult = await readJsonBody(req);
  if (!bodyResult.ok) {
    logSafeEvent("warn", "pulse_classify_body_rejected", {
      requestId,
      status: bodyResult.response.status,
      code: "invalid_payload",
    });
    return bodyResult.response;
  }
  if (!isPlainObject(bodyResult.value)) {
    return errorResponse(
      400,
      "invalid_payload",
      "Request body must be a JSON object.",
    );
  }

  const nowDate = (deps.now ?? (() => new Date()))();
  const nowMs = nowDate.getTime();
  const signedResult = await validateSignedPayload(bodyResult.value.signed, {
    expectedPurpose: "pulse_classify",
    nowMs,
  });
  if (!signedResult.ok) {
    logSafeEvent("warn", "pulse_classify_signature_rejected", {
      requestId,
      status: signedResult.status,
      code: signedResult.code,
    });
    return errorResponse(
      signedResult.status,
      signedResult.code,
      signedResult.message,
    );
  }

  const payload = signedResult.payload;

  const writingId = payload.writing_id;
  if (typeof writingId !== "string" || !UUID_RE.test(writingId)) {
    return errorResponse(
      400,
      "invalid_payload",
      "Signed payload requires a valid UUID writing_id.",
    );
  }

  const revision = payload.revision;
  if (
    typeof revision !== "number" ||
    !Number.isSafeInteger(revision) ||
    revision < 1
  ) {
    return errorResponse(
      400,
      "invalid_payload",
      "Signed payload requires an integer revision >= 1.",
    );
  }

  if (typeof payload.is_new !== "boolean") {
    return errorResponse(
      400,
      "invalid_payload",
      "Signed payload requires a boolean is_new field.",
    );
  }

  const questionId = payload.question_id;
  if (
    questionId !== null &&
    (typeof questionId !== "string" || questionId.trim().length === 0)
  ) {
    return errorResponse(
      400,
      "invalid_payload",
      "Signed payload question_id must be null or a non-empty string.",
    );
  }

  const createdAt = payload.created_at;
  const createdAtMs = typeof createdAt === "string"
    ? parseStrictUtcIsoMs(createdAt)
    : null;
  if (createdAtMs === null) {
    return errorResponse(
      400,
      "invalid_payload",
      "Signed payload requires a valid ISO-8601 UTC created_at timestamp.",
    );
  }

  const weekKey = payload.week_key;
  if (
    typeof weekKey !== "string" ||
    !isWeekKeyPlausible(weekKey, createdAtMs)
  ) {
    logSafeEvent("warn", "pulse_classify_invalid_week_key", {
      requestId,
      status: 422,
      code: "invalid_week_key",
    });
    return errorResponse(
      422,
      "invalid_week_key",
      "week_key must be a valid Monday YYYY-MM-DD matching created_at within UTC±14h.",
    );
  }

  // Transient plaintext — NEVER logged, persisted, or echoed in any response.
  const bodyText = payload.body_text;
  if (
    typeof bodyText !== "string" ||
    bodyText.trim().length === 0 ||
    bodyText.length > MAX_BODY_CHARS
  ) {
    logSafeEvent("warn", "pulse_classify_invalid_body_text", {
      requestId,
      status: 400,
      code: "invalid_payload",
    });
    return errorResponse(
      400,
      "invalid_payload",
      `body_text must be a non-empty string up to ${MAX_BODY_CHARS} characters.`,
    );
  }

  try {
    // Verify the signing device key is actively bound to the caller's account.
    const device = await deps.getDeviceIdentity(
      signedResult.envelope.public_key_b64,
    );
    if (
      !device ||
      device.user_id !== auth.user.id ||
      device.revoked_at !== null
    ) {
      logSafeEvent("warn", "pulse_classify_device_not_bound", {
        requestId,
        status: 403,
        code: "device_key_not_bound",
      });
      return errorResponse(
        403,
        "device_key_not_bound",
        "Device key is not actively bound to this account.",
      );
    }

    // Atomic per-user rate limit: 20 requests / 10 min.
    const windowStartIso = getRateLimitWindowStartIso(nowMs);
    const requestCount = await deps.incrementPulseRateLimit(
      auth.user.id,
      windowStartIso,
    );
    if (requestCount > RATE_LIMIT_MAX_REQUESTS) {
      logSafeEvent("warn", "pulse_classify_rate_limited", {
        requestId,
        status: 429,
        code: "rate_limited",
      });
      return errorResponse(
        429,
        "rate_limited",
        "Too many classification requests. Please try again later.",
      );
    }

    // Ownership and non-deleted check (never leak existence of another user's row).
    const writing = await deps.getPulseWriting(writingId);
    if (
      !writing ||
      writing.author_id !== auth.user.id ||
      writing.deleted_at !== null
    ) {
      logSafeEvent("warn", "pulse_classify_writing_not_found", {
        requestId,
        status: 404,
        code: "writing_not_found",
      });
      return errorResponse(
        404,
        "writing_not_found",
        "Writing was not found.",
      );
    }

    if (writing.revision !== revision) {
      logSafeEvent("warn", "pulse_classify_stale_revision", {
        requestId,
        status: 409,
        code: "stale_revision",
      });
      return errorResponse(
        409,
        "stale_revision",
        "Writing revision does not match the current stored revision.",
      );
    }

    // Derive coarse region from geo headers; raw IP headers are never read.
    const regionCode = deriveRegionCode(req.headers);
    const classifiedAtIso = nowDate.toISOString();

    // Deterministic safety pass on transient plaintext.
    const safety = runSafetyScreen(bodyText, regionCode);
    if (safety.status === "crisis_support") {
      logSafeEvent("info", "pulse_classify_crisis_support", {
        requestId,
        status: 200,
      });
      return jsonResponse(200, {
        writing_id: writingId,
        revision,
        topic_ids: [],
        confidence: 0,
        safety_status: "crisis_support",
        helplines: safety.helplines,
        classified_at: classifiedAtIso,
      });
    }
    if (safety.status === "rejected") {
      logSafeEvent("warn", "pulse_classify_submission_rejected", {
        requestId,
        status: 422,
        code: "submission_rejected",
      });
      return errorResponse(
        422,
        "submission_rejected",
        "This submission could not be accepted for classification.",
      );
    }

    // Classify in memory against active server-managed taxonomy.
    const topics = await deps.listPulseTopics();
    const classification = classifyText(bodyText, topics);

    await deps.upsertPulseClassification({
      writing_id: writingId,
      revision,
      topic_ids: classification.topicIds,
      region_code: regionCode,
      classified_at: classifiedAtIso,
      deleted_flag: false,
    });

    logSafeEvent("info", "pulse_classify_ok", { requestId, status: 200 });
    return jsonResponse(200, {
      writing_id: writingId,
      revision,
      topic_ids: classification.topicIds,
      confidence: classification.confidence,
      safety_status: "ok",
      classified_at: classifiedAtIso,
    });
  } catch (err) {
    if (err instanceof RestError && err.code === "rate_limit_conflict") {
      logSafeEvent("warn", "pulse_classify_rate_limit_conflict", {
        requestId,
        status: 429,
        code: "rate_limited",
      });
      return errorResponse(
        429,
        "rate_limited",
        "Too many classification requests. Please try again later.",
      );
    }
    logSafeEvent("error", "pulse_classify_internal_error", {
      requestId,
      status: 500,
      code: "internal_error",
    });
    return errorResponse(
      500,
      "internal_error",
      "Unable to classify writing right now.",
    );
  }
}

if (import.meta.main) {
  const env = readSupabaseEnvConfig();
  const verifyToken = createSupabaseTokenVerifier(env);
  const client = createSupabaseServiceClient(env);

  Deno.serve((req) =>
    handleClassifyPulseWriting(req, {
      verifyToken,
      getDeviceIdentity: client.getDeviceIdentity,
      getPulseWriting: client.getPulseWriting,
      listPulseTopics: client.listPulseTopics,
      upsertPulseClassification: client.upsertPulseClassification,
      incrementPulseRateLimit: client.incrementPulseRateLimit,
    })
  );
}
