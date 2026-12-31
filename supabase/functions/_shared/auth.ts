/**
 * Supabase JWT verification and service-role Auth/PostgREST client helpers.
 *
 * Uses native `fetch` with no external runtime dependencies so Edge Functions
 * typecheck cleanly offline and never risk logging tokens or secrets.
 */

import { errorResponse } from "./http.ts";

export interface AuthenticatedUser {
  id: string;
  is_anonymous: boolean;
}

export type TokenVerifier = (jwt: string) => Promise<AuthenticatedUser | null>;

export interface SupabaseEnvConfig {
  supabaseUrl: string;
  serviceRoleKey: string;
}

export interface ProfileRow {
  user_id: string;
  visibility_tier: string;
  primary_device_key: string | null;
  display_handle: string | null;
  anonymous_id: string | null;
  public_key_fingerprint: string | null;
  merged_into_user_id: string | null;
  server_rev: number;
}

export interface DeviceIdentityRow {
  public_key_b64: string;
  user_id: string;
  anonymous_id: string;
  public_key_fingerprint: string;
  display_handle: string;
  is_primary: boolean;
  revoked_at: string | null;
  server_rev: number;
}

export interface PulseWritingAuthRow {
  id: string;
  author_id: string;
  revision: number;
  question_id: string | null;
  deleted_at: string | null;
}

export interface PulseTopicCatalogRow {
  id: string;
  label: string;
  description: string | null;
  active: boolean;
  alias_of: string | null;
  version: number;
}

/** Wire-shaped heatmap cell row returned by the service client. */
export interface PulseHeatmapCellRow {
  topic_id: string;
  region_code: string;
  region_level: string;
  period_key: string;
  contributors_rounded: number;
  writings_rounded: number;
}

/** Wire-shaped global topic trend row returned by the service client. */
export interface PulseHeatmapTrendRow {
  period_key: string;
  contributors_rounded: number;
  writings_rounded: number;
}

interface PulseHeatmapViewRow {
  topic_id: string;
  region_code: string;
  region_level: string;
  period_key: string;
  contributor_count_rounded: number;
  writing_count_rounded: number;
}

interface PulseHeatmapTrendViewRow {
  period_key: string;
  contributor_count_rounded: number;
  writing_count_rounded: number;
}

/** Page size / safety cap for paginating `public_pulse_heatmap`. */
export const HEATMAP_CELLS_PAGE_SIZE = 1000;
export const HEATMAP_CELLS_MAX_PAGES = 100;

/** Extracts a non-empty Bearer token from the Authorization header. */
export function extractBearerToken(req: Request): string | null {
  const header = req.headers.get("authorization");
  if (!header) {
    return null;
  }
  const match = header.match(/^Bearer\s+(\S+)$/i);
  return match ? match[1] : null;
}

/**
 * Verifies the caller's Bearer JWT using `verifyToken`. Returns `401 token_missing`
 * when absent or `401 invalid_token` when invalid/expired.
 */
export async function requireAuthUser(
  req: Request,
  verifyToken: TokenVerifier,
): Promise<
  | { ok: true; user: AuthenticatedUser; token: string }
  | { ok: false; response: Response }
> {
  const token = extractBearerToken(req);
  if (!token) {
    return {
      ok: false,
      response: errorResponse(
        401,
        "token_missing",
        "Authorization Bearer token is required.",
      ),
    };
  }

  let user: AuthenticatedUser | null;
  try {
    user = await verifyToken(token);
  } catch {
    user = null;
  }

  if (!user || typeof user.id !== "string" || user.id.length === 0) {
    return {
      ok: false,
      response: errorResponse(
        401,
        "invalid_token",
        "Authorization token is invalid or expired.",
      ),
    };
  }

  return { ok: true, user, token };
}

/** Reads `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` from `Deno.env`. */
export function readSupabaseEnvConfig(): SupabaseEnvConfig {
  const supabaseUrl = Deno.env.get("SUPABASE_URL")?.replace(/\/+$/, "") ?? "";
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!supabaseUrl || !serviceRoleKey) {
    throw new Error("Missing required Supabase Edge Function environment.");
  }
  return { supabaseUrl, serviceRoleKey };
}

/**
 * Creates a JWT verifier backed by Supabase Auth `GET /auth/v1/user`.
 */
export function createSupabaseTokenVerifier(
  config: SupabaseEnvConfig,
): TokenVerifier {
  return async (jwt: string): Promise<AuthenticatedUser | null> => {
    const res = await fetch(`${config.supabaseUrl}/auth/v1/user`, {
      method: "GET",
      headers: {
        apikey: config.serviceRoleKey,
        authorization: `Bearer ${jwt}`,
      },
    });
    if (!res.ok) {
      return null;
    }
    const body = await res.json();
    if (!body || typeof body.id !== "string" || body.id.length === 0) {
      return null;
    }
    return {
      id: body.id,
      is_anonymous: body.is_anonymous === true,
    };
  };
}

/** Error returned by PostgREST with optional SQL/RPC message code. */
export class RestError extends Error {
  readonly status: number;
  readonly code: string;

  constructor(status: number, code: string, message: string) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

/**
 * Lightweight service-role PostgREST + Auth admin client using `fetch`.
 */
export function createSupabaseServiceClient(config: SupabaseEnvConfig) {
  const headers = (extra?: Record<string, string>): Record<string, string> => ({
    apikey: config.serviceRoleKey,
    authorization: `Bearer ${config.serviceRoleKey}`,
    "content-type": "application/json",
    ...extra,
  });

  async function requestJson<T>(
    path: string,
    init: RequestInit,
  ): Promise<T> {
    const res = await fetch(`${config.supabaseUrl}${path}`, init);
    if (!res.ok) {
      let code = "internal_error";
      let msg = `Upstream request failed with status ${res.status}.`;
      try {
        const errBody = await res.json();
        if (errBody && typeof errBody.message === "string") {
          code = errBody.message;
          msg = errBody.message;
        }
      } catch {
        // Ignore non-JSON error body.
      }
      throw new RestError(res.status, code, msg);
    }
    const text = await res.text();
    if (!text) {
      return undefined as T;
    }
    return JSON.parse(text) as T;
  }

  return {
    async getProfile(userId: string): Promise<ProfileRow | null> {
      const qs = new URLSearchParams({
        user_id: `eq.${userId}`,
        select:
          "user_id,visibility_tier,primary_device_key,display_handle,anonymous_id,public_key_fingerprint,merged_into_user_id,server_rev",
        limit: "1",
      });
      const rows = await requestJson<ProfileRow[]>(
        `/rest/v1/profiles?${qs}`,
        { method: "GET", headers: headers() },
      );
      return rows[0] ?? null;
    },

    async getDeviceIdentity(
      publicKeyB64: string,
    ): Promise<DeviceIdentityRow | null> {
      const qs = new URLSearchParams({
        public_key_b64: `eq.${publicKeyB64}`,
        select:
          "public_key_b64,user_id,anonymous_id,public_key_fingerprint,display_handle,is_primary,revoked_at,server_rev",
        limit: "1",
      });
      const rows = await requestJson<DeviceIdentityRow[]>(
        `/rest/v1/device_identities?${qs}`,
        { method: "GET", headers: headers() },
      );
      return rows[0] ?? null;
    },

    async insertDeviceIdentity(input: {
      public_key_b64: string;
      user_id: string;
      anonymous_id: string;
      public_key_fingerprint: string;
      display_handle: string;
      is_primary: boolean;
      now_iso: string;
    }): Promise<DeviceIdentityRow> {
      const rows = await requestJson<DeviceIdentityRow[]>(
        "/rest/v1/device_identities",
        {
          method: "POST",
          headers: headers({ prefer: "return=representation" }),
          body: JSON.stringify({
            public_key_b64: input.public_key_b64,
            user_id: input.user_id,
            anonymous_id: input.anonymous_id,
            public_key_fingerprint: input.public_key_fingerprint,
            display_handle: input.display_handle,
            is_primary: input.is_primary,
            revoked_at: null,
            created_at: input.now_iso,
            updated_at: input.now_iso,
          }),
        },
      );
      return rows[0];
    },

    async updateDeviceIdentity(
      publicKeyB64: string,
      patch: {
        user_id?: string;
        anonymous_id?: string;
        public_key_fingerprint?: string;
        display_handle?: string;
        is_primary?: boolean;
        revoked_at?: string | null;
        updated_at: string;
      },
    ): Promise<DeviceIdentityRow> {
      const qs = new URLSearchParams({
        public_key_b64: `eq.${publicKeyB64}`,
      });
      const rows = await requestJson<DeviceIdentityRow[]>(
        `/rest/v1/device_identities?${qs}`,
        {
          method: "PATCH",
          headers: headers({ prefer: "return=representation" }),
          body: JSON.stringify(patch),
        },
      );
      return rows[0];
    },

    async updateProfilePrimary(
      userId: string,
      patch: {
        primary_device_key: string | null;
        display_handle: string | null;
        anonymous_id: string | null;
        public_key_fingerprint: string | null;
        visibility_tier?: string;
        updated_at: string;
      },
    ): Promise<ProfileRow> {
      const qs = new URLSearchParams({
        user_id: `eq.${userId}`,
      });
      const rows = await requestJson<ProfileRow[]>(
        `/rest/v1/profiles?${qs}`,
        {
          method: "PATCH",
          headers: headers({ prefer: "return=representation" }),
          body: JSON.stringify(patch),
        },
      );
      return rows[0];
    },

    async callClaimAccountMerge(args: {
      p_idempotency_key: string;
      p_source_user_id: string | null;
      p_target_user_id: string;
      p_device_public_key: string;
      p_anonymous_id: string | null;
      p_public_key_fingerprint: string | null;
      p_display_handle: string | null;
    }): Promise<Record<string, unknown>> {
      return await requestJson<Record<string, unknown>>(
        "/rest/v1/rpc/claim_account_merge",
        {
          method: "POST",
          headers: headers(),
          body: JSON.stringify(args),
        },
      );
    },

    async deleteUserSyncRows(userId: string): Promise<void> {
      const tables = [
        "habits",
        "habit_pause_periods",
        "check_ins",
        "shield_usages",
        "badge_unlocks",
      ];
      const qs = new URLSearchParams({ user_id: `eq.${userId}` });
      for (const table of tables) {
        await requestJson<void>(`/rest/v1/${table}?${qs}`, {
          method: "DELETE",
          headers: headers({ prefer: "return=minimal" }),
        });
      }
    },

    async deleteUserGroupRows(userId: string): Promise<void> {
      await requestJson<void>("/rest/v1/rpc/delete_user_group_rows", {
        method: "POST",
        headers: headers(),
        body: JSON.stringify({ p_user_id: userId }),
      });
    },

    async deleteUserPulseRows(userId: string): Promise<void> {
      // pulse_writings uses author_id and cascades pulse_classifications via FK.
      // pulse_activity_days stores the date-only reflection activity log; only
      // server rows are removed here — local device dates are never touched.
      const deletions: Array<{ table: string; filterKey: string }> = [
        { table: "pulse_events", filterKey: "user_id" },
        { table: "pulse_writings", filterKey: "author_id" },
        { table: "pulse_key_envelopes", filterKey: "user_id" },
        { table: "pulse_rate_limits", filterKey: "user_id" },
        { table: "pulse_activity_days", filterKey: "user_id" },
      ];
      for (const { table, filterKey } of deletions) {
        const qs = new URLSearchParams({ [filterKey]: `eq.${userId}` });
        await requestJson<void>(`/rest/v1/${table}?${qs}`, {
          method: "DELETE",
          headers: headers({ prefer: "return=minimal" }),
        });
      }
    },

    async revokeUserDeviceIdentities(
      userId: string,
      nowIso: string,
    ): Promise<void> {
      const qs = new URLSearchParams({
        user_id: `eq.${userId}`,
        revoked_at: "is.null",
      });
      await requestJson<void>(`/rest/v1/device_identities?${qs}`, {
        method: "PATCH",
        headers: headers({ prefer: "return=minimal" }),
        body: JSON.stringify({
          revoked_at: nowIso,
          is_primary: false,
          updated_at: nowIso,
        }),
      });
    },

    async signOutUserGlobal(userJwt: string): Promise<void> {
      const res = await fetch(
        `${config.supabaseUrl}/auth/v1/logout?scope=global`,
        {
          method: "POST",
          headers: {
            apikey: config.serviceRoleKey,
            authorization: `Bearer ${userJwt}`,
          },
        },
      );
      // Best-effort: caller ignores errors so claim response still succeeds.
      await res.text().catch(() => {});
    },

    async deleteAuthUser(userId: string): Promise<void> {
      const res = await fetch(
        `${config.supabaseUrl}/auth/v1/admin/users/${encodeURIComponent(userId)}`,
        {
          method: "DELETE",
          headers: headers(),
        },
      );
      if (!res.ok && res.status !== 404) {
        throw new RestError(res.status, "internal_error", "Auth delete failed.");
      }
      await res.text().catch(() => {});
    },

    async getPulseWriting(
      writingId: string,
    ): Promise<PulseWritingAuthRow | null> {
      const qs = new URLSearchParams({
        id: `eq.${writingId}`,
        select: "id,author_id,revision,question_id,deleted_at",
        limit: "1",
      });
      const rows = await requestJson<PulseWritingAuthRow[]>(
        `/rest/v1/pulse_writings?${qs}`,
        { method: "GET", headers: headers() },
      );
      return rows[0] ?? null;
    },

    async listPulseTopics(): Promise<PulseTopicCatalogRow[]> {
      const qs = new URLSearchParams({
        select: "id,label,description,active,alias_of,version",
        order: "id.asc",
      });
      return await requestJson<PulseTopicCatalogRow[]>(
        `/rest/v1/pulse_topics?${qs}`,
        { method: "GET", headers: headers() },
      );
    },

    /**
     * Reads rounded, `k >= 20` heatmap cells for a window (and optional
     * canonical topic). Selects only aggregate/rounded view columns and maps
     * them to wire cell field names for `get-pulse-heatmap`.
     */
    async listHeatmapCells(
      window: string,
      canonicalTopicId: string | null = null,
    ): Promise<PulseHeatmapCellRow[]> {
      const rows: PulseHeatmapViewRow[] = [];
      let offset = 0;

      // PostgREST `max_rows` can silently truncate a single response, so page
      // deterministically until a short page arrives (or fail closed).
      for (let page = 0; page < HEATMAP_CELLS_MAX_PAGES; page++) {
        const qs = new URLSearchParams({
          period_key: `eq.${window}`,
          select:
            "topic_id,region_code,region_level,period_key,contributor_count_rounded,writing_count_rounded",
          order: "topic_id.asc,region_code.asc,period_key.asc,region_level.asc",
          limit: String(HEATMAP_CELLS_PAGE_SIZE),
          offset: String(offset),
        });
        if (canonicalTopicId !== null) {
          qs.set("topic_id", `eq.${canonicalTopicId}`);
        }
        const pageRows = await requestJson<PulseHeatmapViewRow[]>(
          `/rest/v1/public_pulse_heatmap?${qs}`,
          { method: "GET", headers: headers() },
        );
        const batch = pageRows ?? [];
        rows.push(...batch);
        if (batch.length < HEATMAP_CELLS_PAGE_SIZE) {
          return rows.map((row) => ({
            topic_id: row.topic_id,
            region_code: row.region_code,
            region_level: row.region_level,
            period_key: row.period_key,
            contributors_rounded: row.contributor_count_rounded,
            writings_rounded: row.writing_count_rounded,
          }));
        }
        offset += batch.length;
      }

      throw new RestError(
        500,
        "heatmap_pagination_limit",
        "Heatmap cell pagination exceeded the safety limit.",
      );
    },

    /**
     * Reads up to the latest 12 complete UTC ISO-week trend points for a
     * canonical topic, returning them in ascending chronological order.
     */
    async listHeatmapTrend(
      canonicalTopicId: string,
      beforeIsoWeekKey: string,
    ): Promise<PulseHeatmapTrendRow[]> {
      const qs = new URLSearchParams({
        topic_id: `eq.${canonicalTopicId}`,
        period_key: `lt.${beforeIsoWeekKey}`,
        select: "period_key,contributor_count_rounded,writing_count_rounded",
        order: "period_key.desc",
        limit: "12",
      });
      const rows = await requestJson<PulseHeatmapTrendViewRow[]>(
        `/rest/v1/public_pulse_heatmap_trend?${qs}`,
        { method: "GET", headers: headers() },
      );
      return (rows ?? []).map((row) => ({
        period_key: row.period_key,
        contributors_rounded: row.contributor_count_rounded,
        writings_rounded: row.writing_count_rounded,
      })).reverse();
    },

    async upsertPulseClassification(input: {
      writing_id: string;
      revision: number;
      topic_ids: string[];
      region_code: string;
      classified_at: string;
      deleted_flag: boolean;
    }): Promise<void> {
      const qs = new URLSearchParams({
        on_conflict: "writing_id,revision",
      });
      await requestJson<void>(
        `/rest/v1/pulse_classifications?${qs}`,
        {
          method: "POST",
          headers: headers({
            prefer: "resolution=merge-duplicates,return=minimal",
          }),
          body: JSON.stringify(input),
        },
      );
    },

    async incrementPulseRateLimit(
      userId: string,
      windowStartIso: string,
    ): Promise<number> {
      // Optimistic compare-and-swap loop over public.pulse_rate_limits
      // (user_id, window_start, request_count) without needing an extra RPC.
      for (let attempt = 0; attempt < 5; attempt++) {
        const selectQs = new URLSearchParams({
          user_id: `eq.${userId}`,
          window_start: `eq.${windowStartIso}`,
          select: "request_count",
          limit: "1",
        });
        const existing = await requestJson<Array<{ request_count: number }>>(
          `/rest/v1/pulse_rate_limits?${selectQs}`,
          { method: "GET", headers: headers() },
        );

        if (existing.length === 0) {
          try {
            await requestJson<void>("/rest/v1/pulse_rate_limits", {
              method: "POST",
              headers: headers({ prefer: "return=minimal" }),
              body: JSON.stringify({
                user_id: userId,
                window_start: windowStartIso,
                request_count: 1,
              }),
            });
            return 1;
          } catch (err) {
            // Concurrent insert won the PK race — retry read/increment.
            if (err instanceof RestError && err.status === 409) {
              continue;
            }
            throw err;
          }
        }

        const current = existing[0].request_count;
        const next = current + 1;
        const patchQs = new URLSearchParams({
          user_id: `eq.${userId}`,
          window_start: `eq.${windowStartIso}`,
          request_count: `eq.${current}`,
        });
        const updated = await requestJson<Array<{ request_count: number }>>(
          `/rest/v1/pulse_rate_limits?${patchQs}`,
          {
            method: "PATCH",
            headers: headers({ prefer: "return=representation" }),
            body: JSON.stringify({ request_count: next }),
          },
        );
        if (updated.length > 0) {
          return updated[0].request_count;
        }
      }
      throw new RestError(
        409,
        "rate_limit_conflict",
        "Unable to update rate limit counter.",
      );
    },
  };
}
