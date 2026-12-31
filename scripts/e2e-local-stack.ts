#!/usr/bin/env -S deno run --allow-net --allow-env --allow-run --allow-read
/**
 * Real local-stack end-to-end integration test for Slice 2 and Specs 004–006.
 *
 * Exercises Slice 2:
 *   1. Email OTP sign-up + Mailpit 6-digit code extraction + GoTrue verify
 *   2. Edge Function `bind-device-identity` (real Ed25519 Web Crypto signature)
 *   3. PostgREST RPCs `sync_push` / `sync_pull` (idempotency replay + pagination)
 *   4. Anonymous source sign-up, bind, push
 *   5. `claim-account` Ed25519 proof + `claim_account_merge` atomic merge
 *      (fresh target adopts claiming device handle; retry returns already_claimed;
 *      merged source write rejected with account_merged)
 *   6. Second device bind (is_primary=false) + multi-device union-of-dates,
 *      newer-updated-at LWW, and tombstone wins
 *   7. RLS isolation & public view whitelist checks
 *   8. `delete-cloud-account` confirmation/scope validation and account deletion
 *
 * Exercises Spec 004 (H6, isolated synthetic data via `psql` with `finally`
 * cleanup; uses `AQ-*`/`NZ-*` regions and `pulse-h6.invalid` auth users so it
 * never collides with the demo seed):
 *   9. `get-pulse-heatmap` auth/window/drill-down contract, `k >= 20`
 *      suppression, `region -> country -> omit` residual rollup, nearest-5
 *      rounding, alias canonicalization, caller-country framing, 0-vs-19
 *      contributor parity, 7d/30d/all window separation, and raw-IP/count
 *      non-disclosure
 *  10. Collective Wellbeing Index: service-role `compute_pulse_index_snapshot`,
 *      authenticated snapshot/method reads, sub-threshold country omission,
 *      weights echo, rounded dimensions/confidence bands, idempotent rerun,
 *      anon/write/EXECUTE access denials
 *
 * Exercises Spec 006 (isolated synthetic anonymous users cleaned up in
 * `finally`):
 *  11. Habit `habit_kind` through `sync_push`/`sync_pull` (insert reflection,
 *      omitted/standard updates preserve reflection, invalid insert rejected)
 *  12. `pulse_activity_sync` empty/union/idempotent/sorted contract, UTC+1
 *      accepted vs UTC+2 rejected, >1,000 dates rejected, auth/device-binding
 *      denials, owner-only RLS SELECT and direct INSERT/DELETE denial,
 *      `claim_account_merge` date union + source cleanup + unchanged
 *      `merged_counts` keys, new-device restore of dates and habit kind, and
 *      `delete-cloud-account` server date removal leaving other users intact.
 *
 * Exercises Spec 005 (isolated synthetic anonymous users cleaned up in
 * `finally`):
 *  12. Habit-group create/invite/join capacity and invite errors, linked
 *      check-in projection/tombstone/failure isolation, membership-scoped pull,
 *      ownership transfer/deletion, reflection isolation, and unchanged
 *      personal streak/shield state.
 *
 * Secrets are read from `supabase status -o json` and never printed.
 *
 * Run:
 *   ./scripts/run-local-e2e.sh
 */

import {
  base64UrlNoPadEncode,
  derivePublicIdentity,
} from "../supabase/functions/_shared/handle.ts";
import { canonicalizeJson } from "../supabase/functions/_shared/canonical.ts";

interface LocalStatus {
  API_URL: string;
  ANON_KEY: string;
  SERVICE_ROLE_KEY: string;
  JWT_SECRET: string;
  MAILPIT_URL: string;
  DB_URL: string;
}

const status = loadStatus();
const API = status.API_URL.replace(/\/$/, "");
const ANON = status.ANON_KEY;
const SERVICE = status.SERVICE_ROLE_KEY;
const MAILPIT = status.MAILPIT_URL.replace(/\/$/, "");
const DB_URL = status.DB_URL;

const pass: string[] = [];
let checks = 0;

function assert(cond: unknown, message: string): asserts cond {
  checks += 1;
  if (!cond) {
    throw new Error(`Assertion failed: ${message}`);
  }
  pass.push(message);
}

function loadStatus(): LocalStatus {
  const out = new Deno.Command("supabase", {
    args: ["status", "-o", "json"],
    stderr: "null",
  }).outputSync();
  if (!out.success) {
    throw new Error(
      "`supabase status -o json` failed — is local Supabase running?",
    );
  }
  return JSON.parse(new TextDecoder().decode(out.stdout)) as LocalStatus;
}

async function requestJson(
  url: string,
  opts: {
    method?: string;
    headers?: Record<string, string>;
    body?: unknown;
  } = {},
): Promise<{ status: number; data: any; text: string }> {
  const res = await fetch(url, {
    method: opts.method ?? "GET",
    headers: {
      ...(opts.body !== undefined
        ? { "content-type": "application/json" }
        : {}),
      ...(opts.headers ?? {}),
    },
    body: opts.body !== undefined ? JSON.stringify(opts.body) : undefined,
  });
  const text = await res.text();
  let data: any = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    data = text;
  }
  return { status: res.status, data, text };
}

function anonHeaders(extra: Record<string, string> = {}) {
  return { apikey: ANON, ...extra };
}

function anonAuthHeaders(extra: Record<string, string> = {}) {
  return { apikey: ANON, authorization: `Bearer ${ANON}`, ...extra };
}

function userHeaders(jwt: string, extra: Record<string, string> = {}) {
  return { apikey: ANON, authorization: `Bearer ${jwt}`, ...extra };
}

function serviceHeaders(extra: Record<string, string> = {}) {
  return {
    apikey: SERVICE,
    authorization: `Bearer ${SERVICE}`,
    ...extra,
  };
}

function jwtSub(token: string): string {
  const part = token.split(".")[1];
  const padded = part.replace(/-/g, "+").replace(/_/g, "/") +
    "=".repeat((4 - (part.length % 4)) % 4);
  const payload = JSON.parse(atob(padded));
  return payload.sub;
}

async function sleep(ms: number) {
  await new Promise((r) => setTimeout(r, ms));
}

/** Requests a local email OTP, reads the 6-digit code from Mailpit, verifies it. */
async function emailOtpSignUp(email: string): Promise<{
  token: string;
  userId: string;
}> {
  const otpRes = await requestJson(`${API}/auth/v1/otp`, {
    method: "POST",
    headers: anonAuthHeaders(),
    body: { email, create_user: true },
  });
  assert(
    otpRes.status === 200,
    `OTP request accepted for ${email} (HTTP ${otpRes.status})`,
  );

  let code: string | null = null;
  for (let attempt = 0; attempt < 20; attempt++) {
    const list = await requestJson(`${MAILPIT}/api/v1/messages`);
    const messages: any[] = list.data?.messages ?? [];
    const match = messages.find((m: any) =>
      (m.To ?? []).some(
        (t: any) => String(t.Address).toLowerCase() === email.toLowerCase(),
      )
    );
    if (match?.ID) {
      const detail = await requestJson(`${MAILPIT}/api/v1/message/${match.ID}`);
      const text: string = detail.data?.Text ?? "";
      const m = text.match(/\b(\d{6})\b/);
      if (m) {
        code = m[1];
        break;
      }
    }
    await sleep(250);
  }
  assert(code !== null, `Mailpit delivered 6-digit OTP code for ${email}`);

  const verify = await requestJson(`${API}/auth/v1/verify`, {
    method: "POST",
    headers: anonHeaders(),
    body: { type: "email", email, token: code },
  });
  assert(
    verify.status === 200 && typeof verify.data?.access_token === "string",
    `6-digit OTP verified and returned session for ${email}`,
  );
  const token: string = verify.data.access_token;
  const userId: string = verify.data.user?.id ?? jwtSub(token);
  return { token, userId };
}

async function anonymousSignUp(): Promise<{ token: string; userId: string }> {
  const res = await requestJson(`${API}/auth/v1/signup`, {
    method: "POST",
    headers: anonAuthHeaders(),
    body: {},
  });
  assert(
    res.status === 200 && typeof res.data?.access_token === "string",
    `Anonymous Supabase session created (HTTP ${res.status})`,
  );
  const token: string = res.data.access_token;
  const userId: string = res.data.user?.id ?? jwtSub(token);
  return { token, userId };
}

interface DeviceIdentity {
  privateKey: CryptoKey;
  publicKey: CryptoKey;
  derived: {
    anonymous_id: string;
    public_key_b64: string;
    public_key_fingerprint: string;
    display_handle: string;
  };
}

async function createDeviceIdentity(): Promise<DeviceIdentity> {
  const kp = await crypto.subtle.generateKey(
    { name: "Ed25519" },
    true,
    ["sign", "verify"],
  ) as CryptoKeyPair;
  const rawPub = new Uint8Array(
    await crypto.subtle.exportKey("raw", kp.publicKey),
  );
  const derived = await derivePublicIdentity(rawPub);
  return { privateKey: kp.privateKey, publicKey: kp.publicKey, derived };
}

async function signedEnvelope(
  payload: Record<string, unknown>,
  device: DeviceIdentity,
) {
  const payloadUtf8 = canonicalizeJson(payload);
  const signature = new Uint8Array(
    await crypto.subtle.sign(
      { name: "Ed25519" },
      device.privateKey,
      new TextEncoder().encode(payloadUtf8),
    ),
  );
  return {
    public_key_b64: device.derived.public_key_b64,
    signature_b64: base64UrlNoPadEncode(signature),
    payload_utf8: payloadUtf8,
  };
}

async function bindDevice(
  userToken: string,
  userId: string,
  device: DeviceIdentity,
) {
  const payload = {
    anonymous_id: device.derived.anonymous_id,
    display_handle: device.derived.display_handle,
    issued_at: new Date().toISOString(),
    nonce: crypto.randomUUID(),
    public_key_b64: device.derived.public_key_b64,
    public_key_fingerprint: device.derived.public_key_fingerprint,
    purpose: "bind_device",
    user_id: userId,
  };
  const signed = await signedEnvelope(payload, device);
  return await requestJson(`${API}/functions/v1/bind-device-identity`, {
    method: "POST",
    headers: userHeaders(userToken),
    body: { signed },
  });
}

async function rpc(
  fn: string,
  userToken: string,
  body: Record<string, unknown>,
) {
  return await requestJson(`${API}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: userHeaders(userToken),
    body,
  });
}

function habitPayload(
  id: string,
  updatedAt: string,
  title = "E2E Habit",
  options: { habitKind?: unknown; createdAt?: string } = {},
) {
  const payload: Record<string, unknown> = {
    id,
    title,
    description: "E2E integration habit",
    icon_key: "run",
    color_key: "ember",
    frequency_type: "daily",
    target_days_per_week: 7,
    rest_days_per_week: 0,
    initial_shields: 1,
    shields_remaining: 1,
    created_at: options.createdAt ?? "2026-12-01T08:00:00.000Z",
    updated_at: updatedAt,
    archived_at: null,
    deleted_at: null,
  };
  if (options.habitKind !== undefined) {
    payload.habit_kind = options.habitKind;
  }
  return payload;
}

function checkInPayload(args: {
  id: string;
  habitId: string;
  localDate: string;
  createdAt: string;
  updatedAt: string;
  note?: string | null;
  deletedAt?: string | null;
}) {
  return {
    id: args.id,
    habit_id: args.habitId,
    local_date: args.localDate,
    note: args.note ?? null,
    created_at: args.createdAt,
    updated_at: args.updatedAt,
    deleted_at: args.deletedAt ?? null,
  };
}

function syncEvent(
  entityType: string,
  entityId: string,
  operation: "upsert" | "delete",
  payload: Record<string, unknown>,
  createdAt: string,
  eventId = crypto.randomUUID(),
) {
  return {
    event_id: eventId,
    entity_type: entityType,
    entity_id: entityId,
    operation,
    payload,
    created_at: createdAt,
  };
}

async function cleanupAuthUser(userId: string | undefined) {
  if (!userId) return;
  await requestJson(`${API}/auth/v1/admin/users/${userId}`, {
    method: "DELETE",
    headers: serviceHeaders(),
  });
}

function sqlQuote(value: string): string {
  return `'${value.replace(/'/g, "''")}'`;
}

function redactLocalDbUrl(text: string): string {
  return text.split(DB_URL).join("<local DB_URL>");
}

/** Runs isolated synthetic SQL via psql against the local Postgres instance. */
async function runPsql(sql: string): Promise<string> {
  const out = await new Deno.Command("psql", {
    args: ["-X", "-v", "ON_ERROR_STOP=1", "-At", DB_URL, "-c", sql],
    stdin: "null",
    stdout: "piped",
    stderr: "piped",
  }).output();
  const stdout = new TextDecoder().decode(out.stdout);
  const stderr = new TextDecoder().decode(out.stderr);
  if (!out.success) {
    throw new Error(
      `psql failed (exit ${out.code}): ${
        redactLocalDbUrl(stderr.trim()).slice(0, 800)
      }`,
    );
  }
  return stdout.trim();
}

interface PulseWeekKeys {
  currentWeekKey: string;
  priorWeekKey: string;
}

async function queryPulseWeekKeys(): Promise<PulseWeekKeys> {
  const out = await runPsql(
    `SELECT to_char(now() AT TIME ZONE 'UTC', 'IYYY-"W"IW') || '|' || to_char((now() AT TIME ZONE 'UTC') - interval '7 days', 'IYYY-"W"IW');`,
  );
  const [currentWeekKey, priorWeekKey] = out.split("|");
  if (!currentWeekKey || !priorWeekKey) {
    throw new Error("Unable to read UTC ISO week keys from local Postgres.");
  }
  return { currentWeekKey, priorWeekKey };
}

function canonicalJson(value: unknown): string {
  if (Array.isArray(value)) {
    return `[${value.map((item) => canonicalJson(item)).join(",")}]`;
  }
  if (value && typeof value === "object") {
    const entries = Object.entries(value as Record<string, unknown>)
      .sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
    return `{${
      entries.map(([k, v]) => `${JSON.stringify(k)}:${canonicalJson(v)}`)
        .join(",")
    }}`;
  }
  return JSON.stringify(value);
}

function stripGeneratedAt(response: Record<string, unknown>): string {
  const { generated_at: _ignored, ...rest } = response ?? {};
  return canonicalJson(rest);
}

function isRoundedCountAtLeast20(value: unknown): value is number {
  return typeof value === "number" &&
    Number.isSafeInteger(value) &&
    value >= 20 &&
    value % 5 === 0;
}

function containsZeroRoundedCount(value: unknown): boolean {
  if (Array.isArray(value)) {
    return value.some(containsZeroRoundedCount);
  }
  if (value && typeof value === "object") {
    for (
      const [key, inner] of Object.entries(value as Record<string, unknown>)
    ) {
      if (
        (key === "contributors_rounded" || key === "writings_rounded") &&
        inner === 0
      ) {
        return true;
      }
      if (containsZeroRoundedCount(inner)) return true;
    }
  }
  return false;
}

const PULSE_E2E_SQL_HELPERS = `
CREATE OR REPLACE FUNCTION pg_temp.e2e_h6_add_user(
  p_uid uuid,
  p_email text
) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO auth.users (
    id, aud, role, email, is_anonymous, created_at, updated_at
  ) VALUES (
    p_uid, 'authenticated', 'authenticated', p_email, false, now(), now()
  );
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.e2e_h6_add_writing(
  p_uid uuid,
  p_wid uuid,
  p_topic text,
  p_region text,
  p_created timestamptz
) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO public.pulse_writings (
    id, author_id, question_id, body_ciphertext, body_nonce, cipher_version,
    week_key, revision, created_at, updated_at, deleted_at, server_rev
  ) VALUES (
    p_wid, p_uid, NULL, 'Y2lwaGVydGV4dA', 'bm9uY2U', 1,
    (p_created AT TIME ZONE 'UTC')::date, 1, p_created, p_created, NULL, 0
  );
  INSERT INTO public.pulse_classifications (
    writing_id, revision, topic_ids, region_code, classified_at, deleted_flag
  ) VALUES (
    p_wid, 1, ARRAY[p_topic], p_region, p_created + interval '5 minutes', false
  );
END;
$$;
`;

async function seedPulseSpec004Phase1(stamp: string): Promise<void> {
  await runPsql(`
BEGIN;
${PULSE_E2E_SQL_HELPERS}
DO $$
DECLARE
  v_stamp text := ${sqlQuote(stamp)};
  v_week_start timestamptz;
  v_current_ts timestamptz;
  v_prev_ts timestamptz;
  v_old_ts timestamptz;
  v_uid uuid;
  v_wid uuid;
  v_email text;
  i integer;
  k integer;
  u integer;
BEGIN
  v_week_start := date_trunc('week', now() AT TIME ZONE 'UTC') AT TIME ZONE 'UTC';
  v_current_ts := v_week_start + ((now() - v_week_start) / 2);
  v_prev_ts := v_week_start - interval '7 days';
  v_old_ts := now() - interval '40 days';

  INSERT INTO public.pulse_topics (
    id, label, description, active, alias_of, version
  ) VALUES (
    'aq-climate-alias',
    'E2E Climate Alias',
    'Temporary retired alias for local E2E coverage',
    false,
    'climate',
    1
  )
  ON CONFLICT (id) DO UPDATE
    SET alias_of = 'climate', active = false, version = 1;

  -- AQ-A: 19 distinct contributors, 50 current-week writings (suppressed).
  FOR i IN 1..19 LOOP
    v_uid := md5('e2e-h6-' || v_stamp || '-aqa-' || i::text)::uuid;
    v_email := 'e2e-h6-' || v_stamp || '-aqa-' || lpad(i::text, 2, '0') ||
      '@pulse-h6.invalid';
    PERFORM pg_temp.e2e_h6_add_user(v_uid, v_email);
  END LOOP;
  FOR k IN 1..50 LOOP
    u := ((k - 1) % 19) + 1;
    v_uid := md5('e2e-h6-' || v_stamp || '-aqa-' || u::text)::uuid;
    v_wid := md5('e2e-h6-' || v_stamp || '-aqa-w-' || k::text)::uuid;
    PERFORM pg_temp.e2e_h6_add_writing(
      v_uid, v_wid, 'climate', 'AQ-A', v_current_ts
    );
  END LOOP;

  -- AQ-B: 10 distinct contributors, 10 current-week writings (suppressed).
  FOR i IN 1..10 LOOP
    v_uid := md5('e2e-h6-' || v_stamp || '-aqb-' || i::text)::uuid;
    v_email := 'e2e-h6-' || v_stamp || '-aqb-' || lpad(i::text, 2, '0') ||
      '@pulse-h6.invalid';
    PERFORM pg_temp.e2e_h6_add_user(v_uid, v_email);
    v_wid := md5('e2e-h6-' || v_stamp || '-aqb-w-' || i::text)::uuid;
    PERFORM pg_temp.e2e_h6_add_writing(
      v_uid, v_wid, 'climate', 'AQ-B', v_current_ts
    );
  END LOOP;

  -- AQ-C: 20 distinct contributors, 23 current-week writings (20/25 rounded)
  -- plus 5 older-than-30d writings by existing contributors (30 in all).
  FOR i IN 1..20 LOOP
    v_uid := md5('e2e-h6-' || v_stamp || '-aqc-' || i::text)::uuid;
    v_email := 'e2e-h6-' || v_stamp || '-aqc-' || lpad(i::text, 2, '0') ||
      '@pulse-h6.invalid';
    PERFORM pg_temp.e2e_h6_add_user(v_uid, v_email);
  END LOOP;
  FOR k IN 1..23 LOOP
    u := ((k - 1) % 20) + 1;
    v_uid := md5('e2e-h6-' || v_stamp || '-aqc-' || u::text)::uuid;
    v_wid := md5('e2e-h6-' || v_stamp || '-aqc-w-' || k::text)::uuid;
    PERFORM pg_temp.e2e_h6_add_writing(
      v_uid, v_wid, 'climate', 'AQ-C', v_current_ts
    );
  END LOOP;
  FOR k IN 1..5 LOOP
    v_uid := md5('e2e-h6-' || v_stamp || '-aqc-' || k::text)::uuid;
    v_wid := md5('e2e-h6-' || v_stamp || '-aqc-old-w-' || k::text)::uuid;
    PERFORM pg_temp.e2e_h6_add_writing(
      v_uid, v_wid, 'climate', 'AQ-C', v_old_ts
    );
  END LOOP;

  -- AQ-D: 20 distinct contributors in the prior complete week via retired alias.
  FOR i IN 1..20 LOOP
    v_uid := md5('e2e-h6-' || v_stamp || '-aqd-' || i::text)::uuid;
    v_email := 'e2e-h6-' || v_stamp || '-aqd-' || lpad(i::text, 2, '0') ||
      '@pulse-h6.invalid';
    PERFORM pg_temp.e2e_h6_add_user(v_uid, v_email);
    v_wid := md5('e2e-h6-' || v_stamp || '-aqd-w-' || i::text)::uuid;
    PERFORM pg_temp.e2e_h6_add_writing(
      v_uid, v_wid, 'aq-climate-alias', 'AQ-D', v_prev_ts
    );
  END LOOP;

  -- AQ-E: 20 distinct contributors in the prior complete week (canonical).
  FOR i IN 1..20 LOOP
    v_uid := md5('e2e-h6-' || v_stamp || '-aqe-' || i::text)::uuid;
    v_email := 'e2e-h6-' || v_stamp || '-aqe-' || lpad(i::text, 2, '0') ||
      '@pulse-h6.invalid';
    PERFORM pg_temp.e2e_h6_add_user(v_uid, v_email);
    v_wid := md5('e2e-h6-' || v_stamp || '-aqe-w-' || i::text)::uuid;
    PERFORM pg_temp.e2e_h6_add_writing(
      v_uid, v_wid, 'climate', 'AQ-E', v_prev_ts
    );
  END LOOP;
END;
$$;
COMMIT;
`);
}

async function seedPulseSpec004Nz(stamp: string): Promise<void> {
  await runPsql(`
BEGIN;
${PULSE_E2E_SQL_HELPERS}
DO $$
DECLARE
  v_stamp text := ${sqlQuote(stamp)};
  v_week_start timestamptz;
  v_current_ts timestamptz;
  v_prev_ts timestamptz;
  v_uid uuid;
  v_wid uuid;
  v_email text;
  i integer;
BEGIN
  v_week_start := date_trunc('week', now() AT TIME ZONE 'UTC') AT TIME ZONE 'UTC';
  v_current_ts := v_week_start + ((now() - v_week_start) / 2);
  v_prev_ts := v_week_start - interval '7 days';

  -- NZ-A: 19 distinct contributors in both current and prior complete week
  -- (sub-threshold at region and country level, including the index week).
  FOR i IN 1..19 LOOP
    v_uid := md5('e2e-h6-' || v_stamp || '-nza-' || i::text)::uuid;
    v_email := 'e2e-h6-' || v_stamp || '-nza-' || lpad(i::text, 2, '0') ||
      '@pulse-h6.invalid';
    PERFORM pg_temp.e2e_h6_add_user(v_uid, v_email);
    v_wid := md5('e2e-h6-' || v_stamp || '-nza-cur-w-' || i::text)::uuid;
    PERFORM pg_temp.e2e_h6_add_writing(
      v_uid, v_wid, 'climate', 'NZ-A', v_current_ts
    );
    v_wid := md5('e2e-h6-' || v_stamp || '-nza-prev-w-' || i::text)::uuid;
    PERFORM pg_temp.e2e_h6_add_writing(
      v_uid, v_wid, 'climate', 'NZ-A', v_prev_ts
    );
  END LOOP;
END;
$$;
COMMIT;
`);
}

async function cleanupPulseSpec004Data(priorWeekKey: string): Promise<void> {
  await runPsql(`
BEGIN;
DELETE FROM public.pulse_classifications c
USING public.pulse_writings w, auth.users u
WHERE c.writing_id = w.id
  AND w.author_id = u.id
  AND u.email LIKE 'e2e-h6-%@pulse-h6.invalid';
DELETE FROM public.pulse_writings w
USING auth.users u
WHERE w.author_id = u.id
  AND u.email LIKE 'e2e-h6-%@pulse-h6.invalid';
DELETE FROM auth.users
WHERE email LIKE 'e2e-h6-%@pulse-h6.invalid';
DELETE FROM public.pulse_topics WHERE id = 'aq-climate-alias';
DELETE FROM public.pulse_index_snapshots
WHERE region_code IN ('AQ', 'NZ')
   OR period_key = ${sqlQuote(priorWeekKey)};
DELETE FROM public.pulse_index_methods WHERE version = 'e2e-deny-method';
SELECT public.refresh_pulse_aggregates();
COMMIT;
`);
}

function heatmapQuery(
  userToken: string,
  query: string,
  headers: Record<string, string> = {},
) {
  return requestJson(`${API}/functions/v1/get-pulse-heatmap${query}`, {
    headers: userHeaders(userToken, headers),
  });
}

function findClimateCell(
  cells: readonly any[],
  window: string,
  regionCode: string,
): any | undefined {
  return cells.find((cell) =>
    cell.topic_id === "climate" &&
    cell.period_key === window &&
    cell.region_code === regionCode
  );
}

function validateIndexSnapshotRow(
  row: any,
  label: string,
  expectedWeights: unknown,
): void {
  const dimensionKeys = [
    "consistency",
    "connection",
    "expressed_strain",
    "agency_hopefulness",
  ].sort().join(",");
  const dims = row?.dimensions_json;
  const dimsOk = dims !== null && typeof dims === "object" &&
    Object.keys(dims).sort().join(",") === dimensionKeys &&
    Object.values(dims).every((value) =>
      typeof value === "number" &&
      Number.isInteger(value) &&
      value >= 0 &&
      value <= 100 &&
      value % 5 === 0
    );
  assert(
    dimsOk,
    `${label} dimensions_json has exactly 4 integer 0-100 multiple-of-5 dimensions`,
  );

  const bands = row?.confidence_bands_json;
  const bandsEntries = bands !== null && typeof bands === "object"
    ? Object.entries(bands)
    : [];
  const bandsOk = bands !== null && typeof bands === "object" &&
    Object.keys(bands).sort().join(",") === dimensionKeys &&
    bandsEntries.every(([, band]) => {
      const b = band as Record<string, unknown>;
      return b !== null && typeof b === "object" &&
        Object.keys(b).sort().join(",") === "high,low" &&
        [b.low, b.high].every((value) =>
          typeof value === "number" &&
          Number.isInteger(value) &&
          value >= 0 &&
          value <= 100 &&
          value % 5 === 0
        ) &&
        (b.low as number) <= (b.high as number) &&
        (b.high as number) - (b.low as number) >= 5;
    });
  assert(
    bandsOk,
    `${label} confidence_bands_json has 4 rounded {low,high} bands with width >= 5`,
  );

  assert(
    typeof row?.contributor_count_rounded === "number" &&
      Number.isSafeInteger(row.contributor_count_rounded) &&
      row.contributor_count_rounded >= 20 &&
      row.contributor_count_rounded % 5 === 0,
    `${label} contributor_count_rounded >= 20 and multiple of 5`,
  );
  assert(
    row?.weights_version === "v1",
    `${label} echoes weights_version v1`,
  );
  assert(
    row?.weights_json !== undefined &&
      canonicalJson(row.weights_json) === canonicalJson(expectedWeights),
    `${label} echoes published v1 weights_json`,
  );
  const allowedKeys = [
    "id",
    "period_key",
    "region_code",
    "dimensions_json",
    "weights_version",
    "weights_json",
    "confidence_bands_json",
    "contributor_count_rounded",
    "published_at",
  ].sort().join(",");
  assert(
    row !== null && typeof row === "object" &&
      Object.keys(row).sort().join(",") === allowedKeys,
    `${label} exposes only the public snapshot contract (no raw counts)`,
  );
}

async function runPulseSpec004Checks(
  userToken: string,
  weeks: PulseWeekKeys,
): Promise<void> {
  await cleanupPulseSpec004Data(weeks.priorWeekKey);

  // Auth boundary: missing and invalid JWTs are rejected with 401.
  const missingAuth = await requestJson(
    `${API}/functions/v1/get-pulse-heatmap?window=7d`,
    { headers: { apikey: ANON } },
  );
  assert(
    missingAuth.status === 401,
    `get-pulse-heatmap rejects missing JWT with 401 (HTTP ${missingAuth.status})`,
  );
  const invalidAuth = await requestJson(
    `${API}/functions/v1/get-pulse-heatmap?window=7d`,
    {
      headers: {
        apikey: ANON,
        authorization: "Bearer not-a-valid-jwt",
      },
    },
  );
  assert(
    invalidAuth.status === 401,
    `get-pulse-heatmap rejects invalid JWT with 401 (HTTP ${invalidAuth.status})`,
  );

  const stampText = String(stamp);
  await seedPulseSpec004Phase1(stampText);
  await runPsql("SELECT public.refresh_pulse_aggregates(now());");

  const geoNz = { "cf-ipcountry": "NZ" };
  const geoAq = { "cf-ipcountry": "AQ", "cf-region-code": "A" };

  // Caller country with zero contributors (before NZ is seeded).
  const baselineNz = await heatmapQuery(userToken, "?window=7d", geoNz);
  assert(
    baselineNz.status === 200 && baselineNz.data?.suppressed_notice === true,
    "geo NZ with 0 contributors returns suppressed_notice true",
  );
  const baselineNzNoNzCells = (baselineNz.data?.cells ?? []).every(
    (cell: any) =>
      cell.region_code !== "NZ" && !cell.region_code.startsWith("NZ-"),
  );
  assert(
    baselineNzNoNzCells,
    "geo NZ baseline response has no NZ cells",
  );

  // 7d heatmap: suppression, residual rollup, rounding, caller framing.
  const heat7 = await heatmapQuery(userToken, "?window=7d", geoAq);
  assert(
    heat7.status === 200,
    `get-pulse-heatmap 7d succeeds (HTTP ${heat7.status})`,
  );
  const d7 = heat7.data;
  assert(
    d7?.window === "7d" &&
      d7?.min_k === 20 &&
      d7?.rounding_step === 5 &&
      canonicalJson(d7?.rollup_order) ===
        canonicalJson(["region", "country", "omit"]) &&
      d7?.approximate_location_disclaimer === true &&
      typeof d7?.generated_at === "string",
    "get-pulse-heatmap 7d exposes frozen privacy contract metadata",
  );
  const cells7: any[] = d7?.cells ?? [];
  const cell7 = (region: string) => findClimateCell(cells7, "7d", region);

  assert(
    cell7("AQ-A") === undefined && cell7("AQ-B") === undefined,
    "AQ-A (19 contributors, 50 writings) and AQ-B (10) are suppressed in 7d",
  );
  const aqCountry7 = cell7("AQ");
  assert(
    aqCountry7?.region_level === "country" &&
      aqCountry7?.contributors_rounded === 30 &&
      aqCountry7?.writings_rounded === 60,
    "AQ country remainder in 7d rounds suppressed AQ-A(19)+AQ-B(10)=29 -> 30 (writings 50+10=60)",
  );
  const aqC7 = cell7("AQ-C");
  assert(
    aqC7?.region_level === "region" &&
      aqC7?.contributors_rounded === 20 &&
      aqC7?.writings_rounded === 25,
    "AQ-C (20 contributors, 23 writings) is emitted separately at 20/25",
  );
  assert(
    cell7("AQ-D") === undefined && cell7("AQ-E") === undefined,
    "prior-complete-week AQ-D/AQ-E cells are absent from the 7d window",
  );
  const cells7Rounded = cells7.length > 0 &&
    cells7.every((cell) =>
      isRoundedCountAtLeast20(cell.contributors_rounded) &&
      isRoundedCountAtLeast20(cell.writings_rounded) &&
      Object.keys(cell).sort().join(",") ===
        "contributors_rounded,period_key,region_code,region_level,topic_id,writings_rounded"
    );
  assert(
    cells7Rounded,
    "7d cells contain only rounded counts (>=20, multiples of 5) and no raw count keys",
  );

  // Caller-country framing/order: AQ cells appear first for geo AQ-A.
  let sawNonAq = false;
  let aqCellsContiguous = true;
  for (const cell of cells7) {
    const isAq = cell.region_code === "AQ" ||
      cell.region_code.startsWith("AQ-");
    if (isAq && sawNonAq) aqCellsContiguous = false;
    if (!isAq) sawNonAq = true;
  }
  assert(
    cells7.length >= 2 &&
      (cells7[0].region_code === "AQ" ||
        cells7[0].region_code.startsWith("AQ-")) &&
      aqCellsContiguous,
    "caller-country geo AQ/A frames and orders AQ cells first",
  );

  // 30d heatmap: prior-week AQ-D/AQ-E appear; residual AQ remains 30/60.
  const heat30 = await heatmapQuery(userToken, "?window=30d", geoAq);
  assert(
    heat30.status === 200,
    `get-pulse-heatmap 30d succeeds (HTTP ${heat30.status})`,
  );
  const cells30: any[] = heat30.data?.cells ?? [];
  const cell30 = (region: string) => findClimateCell(cells30, "30d", region);
  assert(
    cell30("AQ-C")?.contributors_rounded === 20 &&
      cell30("AQ-C")?.writings_rounded === 25 &&
      cell30("AQ-D")?.contributors_rounded === 20 &&
      cell30("AQ-D")?.writings_rounded === 20 &&
      cell30("AQ-E")?.contributors_rounded === 20 &&
      cell30("AQ-E")?.writings_rounded === 20,
    "30d exposes emitted AQ-C/AQ-D/AQ-E region cells with rounded counts",
  );
  assert(
    cell30("AQ-A") === undefined && cell30("AQ-B") === undefined,
    "AQ-A and AQ-B remain suppressed in 30d",
  );
  const aqCountry30 = cell30("AQ");
  assert(
    aqCountry30?.region_level === "country" &&
      aqCountry30?.contributors_rounded === 30 &&
      aqCountry30?.writings_rounded === 60,
    "AQ country remainder residual is unaffected by emitted AQ-C/AQ-D/AQ-E (still 30/60 in 30d)",
  );
  assert(
    cells30.every((cell) =>
      isRoundedCountAtLeast20(cell.contributors_rounded) &&
      isRoundedCountAtLeast20(cell.writings_rounded)
    ),
    "30d cells contain only rounded counts (>=20, multiples of 5)",
  );

  // `all` window includes >30d AQ-C writings (28 -> 30) unlike 30d (25).
  const heatAll = await heatmapQuery(userToken, "?window=all", geoAq);
  assert(
    heatAll.status === 200,
    `get-pulse-heatmap all window succeeds (HTTP ${heatAll.status})`,
  );
  const cellsAll: any[] = heatAll.data?.cells ?? [];
  const cellAll = (region: string) => findClimateCell(cellsAll, "all", region);
  assert(
    cellAll("AQ-C")?.contributors_rounded === 20 &&
      cellAll("AQ-C")?.writings_rounded === 30,
    "all window includes >30d AQ-C writings (28 -> 30) while 30d stays 25",
  );
  const aqCountryAll = cellAll("AQ");
  assert(
    aqCountryAll?.contributors_rounded === 30 &&
      aqCountryAll?.writings_rounded === 60,
    "AQ country remainder stays 30/60 in all window (old AQ-C writes are emitted region)",
  );
  assert(
    cellsAll.every((cell) =>
      isRoundedCountAtLeast20(cell.contributors_rounded) &&
      isRoundedCountAtLeast20(cell.writings_rounded)
    ),
    "all-window cells contain only rounded counts (>=20, multiples of 5)",
  );

  // Raw IP non-disclosure + no unrounded count fields.
  const forwardedIp = "203.0.113.9";
  const xffRes = await heatmapQuery(userToken, "?window=7d", {
    ...geoAq,
    "x-forwarded-for": forwardedIp,
  });
  assert(
    xffRes.status === 200 && !xffRes.text.includes(forwardedIp),
    "get-pulse-heatmap response never echoes x-forwarded-for raw IP",
  );
  assert(
    !xffRes.text.includes("contributor_count") &&
      !xffRes.text.includes("writing_count"),
    "get-pulse-heatmap response contains no raw contributor_count/writing_count keys",
  );
  assert(
    canonicalJson(xffRes.data?.cells) === canonicalJson(d7?.cells),
    "get-pulse-heatmap ignores raw x-forwarded-for and returns identical cells",
  );

  // Phase 2: seed 19-contributor NZ-A (current + prior complete week).
  await seedPulseSpec004Nz(stampText);
  await runPsql("SELECT public.refresh_pulse_aggregates(now());");

  const afterNz = await heatmapQuery(userToken, "?window=7d", geoNz);
  assert(
    afterNz.status === 200 &&
      stripGeneratedAt(afterNz.data) === stripGeneratedAt(baselineNz.data),
    "caller country with 0 contributors vs 19 hidden contributors produce identical response (generated_at normalized)",
  );
  assert(
    afterNz.data?.suppressed_notice === true &&
      (afterNz.data?.cells ?? []).every((cell: any) =>
        cell.region_code !== "NZ" && !cell.region_code.startsWith("NZ-")
      ),
    "19-contributor country NZ is omitted entirely with suppressed_notice true",
  );
  const afterNz30 = await heatmapQuery(userToken, "?window=30d", geoNz);
  assert(
    afterNz30.status === 200 &&
      afterNz30.data?.suppressed_notice === true &&
      (afterNz30.data?.cells ?? []).every((cell: any) =>
        cell.region_code !== "NZ" && !cell.region_code.startsWith("NZ-")
      ),
    "19-contributor country NZ is omitted entirely from 30d too",
  );
  const nzViewRows = await runPsql(
    "SELECT count(*)::text FROM public.public_pulse_heatmap WHERE region_code = 'NZ' OR region_code LIKE 'NZ-%';",
  );
  assert(
    nzViewRows === "0",
    "public_pulse_heatmap emits no NZ rows for a 19-contributor country",
  );

  // Alias drill-down: retired alias canonicalizes to climate.
  const drill = await heatmapQuery(
    userToken,
    "?window=30d&topic_id=aq-climate-alias",
    geoAq,
  );
  assert(
    drill.status === 200 && drill.data?.window === "30d",
    `alias drill-down request succeeds (HTTP ${drill.status})`,
  );
  const drillCells: any[] = drill.data?.cells ?? [];
  const drillCell = (region: string) =>
    drillCells.find((cell) => cell.region_code === region);
  assert(
    drillCells.length > 0 &&
      drillCells.every((cell) => cell.topic_id === "climate"),
    "retired alias topic_id resolves to canonical climate cells",
  );
  assert(
    drillCell("AQ-C")?.region_level === "region" &&
      drillCell("AQ-C")?.contributors_rounded === 20 &&
      drillCell("AQ-C")?.writings_rounded === 25 &&
      drillCell("AQ")?.region_level === "country" &&
      drillCell("AQ")?.contributors_rounded === 30 &&
      drillCell("AQ")?.writings_rounded === 60,
    "alias drill-down cells obey the same k>=20 rollup and rounding rules",
  );
  assert(
    drillCell("AQ-D")?.contributors_rounded === 20 &&
      drillCell("AQ-E")?.contributors_rounded === 20,
    "alias drill-down 30d includes canonicalized AQ-D (alias) and AQ-E cells",
  );
  assert(
    drillCells.every((cell) =>
      isRoundedCountAtLeast20(cell.contributors_rounded) &&
      isRoundedCountAtLeast20(cell.writings_rounded) &&
      Object.keys(cell).sort().join(",") ===
        "contributors_rounded,period_key,region_code,region_level,topic_id,writings_rounded"
    ),
    "alias drill-down cells contain only rounded counts and no raw count fields",
  );

  const trend: any[] = drill.data?.trend ?? [];
  assert(
    Array.isArray(drill.data?.trend) && trend.length > 0 && trend.length <= 12,
    "alias drill-down trend is a non-empty array capped at 12 complete weeks",
  );
  assert(
    trend.every((point) =>
      typeof point.period_key === "string" &&
      isRoundedCountAtLeast20(point.contributors_rounded) &&
      isRoundedCountAtLeast20(point.writings_rounded) &&
      Object.keys(point).sort().join(",") ===
        "contributors_rounded,period_key,writings_rounded"
    ),
    "trend points contain only rounded counts (>=20, multiples of 5)",
  );
  assert(
    trend.every((point) => point.period_key < weeks.currentWeekKey),
    "trend excludes the current incomplete ISO week",
  );
  const priorTrendPoint = trend.find((point) =>
    point.period_key === weeks.priorWeekKey
  );
  assert(
    priorTrendPoint !== undefined &&
      priorTrendPoint.contributors_rounded >= 20 &&
      priorTrendPoint.contributors_rounded % 5 === 0 &&
      priorTrendPoint.writings_rounded >= 20 &&
      priorTrendPoint.writings_rounded % 5 === 0,
    `trend includes prior complete ISO week ${weeks.priorWeekKey} with rounded counts`,
  );
  assert(
    trend.every((point, index) =>
      index === 0 || trend[index - 1].period_key < point.period_key
    ),
    "trend points are ascending and unique",
  );

  const topRegions: any[] = drill.data?.top_regions ?? [];
  assert(
    Array.isArray(drill.data?.top_regions) &&
      topRegions.length > 0 &&
      topRegions.length <= 5,
    "alias drill-down top_regions is capped at 5",
  );
  assert(
    topRegions.every((region) =>
      typeof region.region_code === "string" &&
      (region.region_level === "region" || region.region_level === "country") &&
      isRoundedCountAtLeast20(region.contributors_rounded) &&
      isRoundedCountAtLeast20(region.writings_rounded) &&
      Object.keys(region).sort().join(",") ===
        "contributors_rounded,region_code,region_level,writings_rounded"
    ),
    "top_regions exposes only rounded counts (>=20, multiples of 5)",
  );
  assert(
    topRegions.every((region, index) =>
      index === 0 ||
      topRegions[index - 1].contributors_rounded >=
        region.contributors_rounded
    ),
    "top_regions sorted by rounded contributors descending",
  );

  // Suppressed empty drill-down returns empty arrays, never zero counts.
  const techDrill = await heatmapQuery(
    userToken,
    "?window=7d&topic_id=technology",
    geoAq,
  );
  assert(
    techDrill.status === 200 &&
      Array.isArray(techDrill.data?.cells) &&
      techDrill.data.cells.length === 0 &&
      Array.isArray(techDrill.data?.trend) &&
      techDrill.data.trend.length === 0 &&
      Array.isArray(techDrill.data?.top_regions) &&
      techDrill.data.top_regions.length === 0 &&
      techDrill.data?.suppressed_notice === true,
    "suppressed empty technology drill-down returns empty cells/trend/top_regions and suppressed_notice true",
  );
  assert(
    !containsZeroRoundedCount(techDrill.data),
    "suppressed empty drill-down never returns 0 counts",
  );

  // Collective Wellbeing Index: service-role snapshot compute.
  const compute1 = await requestJson(
    `${API}/rest/v1/rpc/compute_pulse_index_snapshot`,
    {
      method: "POST",
      headers: serviceHeaders(),
      body: { p_period_key: weeks.priorWeekKey },
    },
  );
  assert(
    compute1.status === 200 || compute1.status === 204,
    `service-role compute_pulse_index_snapshot succeeds (HTTP ${compute1.status}: ${compute1.text})`,
  );

  const methodsRes = await requestJson(
    `${API}/rest/v1/pulse_index_methods?active=eq.true&select=*`,
    { headers: userHeaders(userToken) },
  );
  assert(
    methodsRes.status === 200 && Array.isArray(methodsRes.data),
    "authenticated client can SELECT active pulse_index_methods",
  );
  const v1Method = (methodsRes.data ?? []).find((row: any) =>
    row.version === "v1"
  );
  const methodDimensionsOk = v1Method?.dimensions_json !== null &&
    typeof v1Method?.dimensions_json === "object" &&
    Object.keys(v1Method.dimensions_json).sort().join(",") ===
      "agency_hopefulness,connection,consistency,expressed_strain";
  const v1Weights = v1Method?.weights_json;
  const methodWeightsOk = v1Weights !== null && typeof v1Weights === "object" &&
    v1Weights?.fallback !== null && typeof v1Weights?.fallback === "object" &&
    v1Weights?.topics !== null && typeof v1Weights?.topics === "object" &&
    ["connection", "expressed_strain", "agency_hopefulness"].every((key) =>
      typeof v1Weights.fallback[key] === "number"
    ) &&
    typeof v1Weights.topics.climate === "object" &&
    typeof v1Weights.topics["mental-health"] === "object";
  assert(
    v1Method?.active === true && methodDimensionsOk && methodWeightsOk,
    "pulse_index_methods active query returns v1 dimensions and weights",
  );

  const globalRes = await requestJson(
    `${API}/rest/v1/pulse_index_snapshots?period_key=eq.${weeks.priorWeekKey}&region_code=eq.GLOBAL&select=*`,
    { headers: userHeaders(userToken) },
  );
  assert(
    globalRes.status === 200 && Array.isArray(globalRes.data) &&
      globalRes.data.length === 1,
    "compute_pulse_index_snapshot emits a GLOBAL row for the prior complete week",
  );

  const aqRes = await requestJson(
    `${API}/rest/v1/pulse_index_snapshots?period_key=eq.${weeks.priorWeekKey}&region_code=eq.AQ&select=*`,
    { headers: userHeaders(userToken) },
  );
  assert(
    aqRes.status === 200 && Array.isArray(aqRes.data) &&
      aqRes.data.length === 1,
    "compute_pulse_index_snapshot emits a qualifying AQ country row",
  );
  const aqRow = aqRes.data?.[0];
  validateIndexSnapshotRow(globalRes.data?.[0], "GLOBAL snapshot", v1Weights);
  validateIndexSnapshotRow(aqRow, "AQ snapshot", v1Weights);
  assert(
    aqRow?.contributor_count_rounded === 40,
    "AQ snapshot rounds its 40 distinct prior-week contributors to 40",
  );

  const nzSnapshotRes = await requestJson(
    `${API}/rest/v1/pulse_index_snapshots?period_key=eq.${weeks.priorWeekKey}&region_code=eq.NZ&select=*`,
    { headers: userHeaders(userToken) },
  );
  assert(
    nzSnapshotRes.status === 200 && Array.isArray(nzSnapshotRes.data) &&
      nzSnapshotRes.data.length === 0,
    "sub-threshold NZ (19 contributors) produces no pulse_index_snapshots row",
  );

  // RLS / privilege checks for index tables and RPC.
  const anonMethods = await requestJson(
    `${API}/rest/v1/pulse_index_methods?select=version`,
    { headers: anonHeaders() },
  );
  assert(
    anonMethods.status === 401 || anonMethods.status === 403,
    "anon SELECT on pulse_index_methods is denied",
  );
  const anonSnapshots = await requestJson(
    `${API}/rest/v1/pulse_index_snapshots?select=id`,
    { headers: anonHeaders() },
  );
  assert(
    anonSnapshots.status === 401 || anonSnapshots.status === 403,
    "anon SELECT on pulse_index_snapshots is denied",
  );

  const denyMethodBody = {
    version: "e2e-deny-method",
    dimensions_json: v1Method?.dimensions_json,
    weights_json: v1Weights,
    confidence_method: v1Method?.confidence_method,
    rationale: v1Method?.rationale,
    active: false,
    published_at: v1Method?.published_at,
  };
  const denySnapshotBody = {
    period_key: weeks.priorWeekKey,
    region_code: "NZ",
    dimensions_json: aqRow?.dimensions_json,
    weights_version: "v1",
    weights_json: aqRow?.weights_json,
    confidence_bands_json: aqRow?.confidence_bands_json,
    contributor_count_rounded: 20,
    published_at: aqRow?.published_at,
  };
  const deniedWrite = async (
    label: string,
    url: string,
    method: string,
    body?: Record<string, unknown>,
  ) => {
    const res = await requestJson(url, {
      method,
      headers: userHeaders(userToken),
      body,
    });
    assert(
      res.status === 401 || res.status === 403,
      `${label} denied for authenticated (HTTP ${res.status})`,
    );
  };
  await deniedWrite(
    "authenticated INSERT pulse_index_methods",
    `${API}/rest/v1/pulse_index_methods`,
    "POST",
    denyMethodBody,
  );
  await deniedWrite(
    "authenticated UPDATE pulse_index_methods",
    `${API}/rest/v1/pulse_index_methods?version=eq.e2e-deny-method`,
    "PATCH",
    { rationale: "tampered" },
  );
  await deniedWrite(
    "authenticated DELETE pulse_index_methods",
    `${API}/rest/v1/pulse_index_methods?version=eq.e2e-deny-method`,
    "DELETE",
  );
  await deniedWrite(
    "authenticated INSERT pulse_index_snapshots",
    `${API}/rest/v1/pulse_index_snapshots`,
    "POST",
    denySnapshotBody,
  );
  await deniedWrite(
    "authenticated UPDATE pulse_index_snapshots",
    `${API}/rest/v1/pulse_index_snapshots?id=eq.00000000-0000-0000-0000-000000000000`,
    "PATCH",
    { contributor_count_rounded: 20 },
  );
  await deniedWrite(
    "authenticated DELETE pulse_index_snapshots",
    `${API}/rest/v1/pulse_index_snapshots?id=eq.00000000-0000-0000-0000-000000000000`,
    "DELETE",
  );

  const authCompute = await requestJson(
    `${API}/rest/v1/rpc/compute_pulse_index_snapshot`,
    {
      method: "POST",
      headers: userHeaders(userToken),
      body: { p_period_key: weeks.priorWeekKey },
    },
  );
  assert(
    authCompute.status === 401 || authCompute.status === 403,
    `authenticated cannot EXECUTE compute_pulse_index_snapshot (HTTP ${authCompute.status})`,
  );

  // Idempotent compute rerun: same rows, no duplicates.
  const snapshotListUrl =
    `${API}/rest/v1/pulse_index_snapshots?period_key=eq.${weeks.priorWeekKey}&select=period_key,region_code,weights_version`;
  const beforeRows = await requestJson(snapshotListUrl, {
    headers: userHeaders(userToken),
  });
  assert(
    beforeRows.status === 200 && Array.isArray(beforeRows.data) &&
      beforeRows.data.length >= 2,
    "authenticated client can list computed snapshot rows for the period",
  );
  const beforeKeys = (beforeRows.data ?? []).map((row: any) =>
    `${row.period_key}|${row.region_code}|${row.weights_version}`
  );
  assert(
    new Set(beforeKeys).size === beforeKeys.length,
    "snapshot rows are unique per (period_key, region_code, weights_version)",
  );
  const compute2 = await requestJson(
    `${API}/rest/v1/rpc/compute_pulse_index_snapshot`,
    {
      method: "POST",
      headers: serviceHeaders(),
      body: { p_period_key: weeks.priorWeekKey },
    },
  );
  assert(
    compute2.status === 200 || compute2.status === 204,
    `idempotent compute_pulse_index_snapshot rerun succeeds (HTTP ${compute2.status})`,
  );
  const afterRows = await requestJson(snapshotListUrl, {
    headers: userHeaders(userToken),
  });
  const afterKeys = (afterRows.data ?? []).map((row: any) =>
    `${row.period_key}|${row.region_code}|${row.weights_version}`
  );
  assert(
    afterRows.status === 200 && Array.isArray(afterRows.data) &&
      afterRows.data.length === beforeRows.data.length &&
      canonicalJson([...beforeKeys].sort()) ===
        canonicalJson([...afterKeys].sort()),
    "idempotent compute rerun does not duplicate snapshot rows",
  );
}

async function queryUtcCalendarDates(): Promise<{
  today: string;
  plus1: string;
  plus2: string;
}> {
  const out = await runPsql(
    `SELECT to_char((now() AT TIME ZONE 'utc')::date, 'YYYY-MM-DD') || '|' || to_char((now() AT TIME ZONE 'utc')::date + 1, 'YYYY-MM-DD') || '|' || to_char((now() AT TIME ZONE 'utc')::date + 2, 'YYYY-MM-DD');`,
  );
  const [today, plus1, plus2] = out.split("|");
  if (!today || !plus1 || !plus2) {
    throw new Error("Unable to read UTC calendar dates from local Postgres.");
  }
  return { today, plus1, plus2 };
}

function addDaysToIsoDate(isoDate: string, days: number): string {
  const d = new Date(`${isoDate}T00:00:00.000Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

async function runReflectionSpec006Checks(
  stampText: string,
  trackedUserIds: string[],
): Promise<void> {
  const createBoundUser = async (label: string) => {
    const user = await anonymousSignUp();
    trackedUserIds.push(user.userId);
    const device = await createDeviceIdentity();
    const bind = await bindDevice(user.token, user.userId, device);
    assert(
      bind.status === 200 && bind.data?.device?.is_primary === true,
      `Spec 006 ${label} synthetic user bound primary device (HTTP ${bind.status})`,
    );
    return { ...user, device };
  };

  const serverActivityDates = async (userId: string, label: string) => {
    const res = await requestJson(
      `${API}/rest/v1/pulse_activity_days?select=activity_date&user_id=eq.${userId}&order=activity_date.asc`,
      { headers: serviceHeaders() },
    );
    assert(
      res.status === 200 && Array.isArray(res.data),
      `service-role pulse_activity_days SELECT succeeds for ${label} (HTTP ${res.status})`,
    );
    return res.data.map((row: any) => row.activity_date as string);
  };

  const assertRpcRejected = (
    res: { status: number; text: string },
    expected: string,
    label: string,
  ) => {
    assert(
      res.status >= 400 && res.text.includes(expected),
      `${label} rejected with ${expected} (HTTP ${res.status}: ${
        res.text.slice(0, 200)
      })`,
    );
  };

  const source = await createBoundUser("source");
  const target = await createBoundUser("target");
  const other = await createBoundUser("other");
  const sourceKey = source.device.derived.public_key_b64;
  const targetKey = target.device.derived.public_key_b64;
  const otherKey = other.device.derived.public_key_b64;

  // -------------------------------------------------------------------------
  // 11. Habit habit_kind through sync_push / sync_pull
  // -------------------------------------------------------------------------
  const reflectHabitId = `e2e-${stampText}-s006-reflect`;
  const reflectCreatedAt = "2026-12-01T08:00:00.000Z";
  const pushReflect = await rpc("sync_push", source.token, {
    p_device_public_key: sourceKey,
    p_events: [
      syncEvent(
        "habit",
        reflectHabitId,
        "upsert",
        habitPayload(
          reflectHabitId,
          "2026-12-19T08:00:00.000Z",
          "E2E Reflection Habit",
          { habitKind: "reflection", createdAt: reflectCreatedAt },
        ),
        "2026-12-19T08:00:00.000Z",
      ),
    ],
  });
  assert(
    pushReflect.status === 200 &&
      pushReflect.data?.results?.[0]?.status === "applied" &&
      pushReflect.data?.results?.[0]?.canonical?.habit_kind === "reflection",
    "sync_push insert with habit_kind=reflection returns canonical habit_kind=reflection",
  );

  const pushOmittedKind = await rpc("sync_push", source.token, {
    p_device_public_key: sourceKey,
    p_events: [
      syncEvent(
        "habit",
        reflectHabitId,
        "upsert",
        habitPayload(
          reflectHabitId,
          "2026-12-20T08:00:00.000Z",
          "E2E Reflection Habit Omitted Kind",
          { createdAt: reflectCreatedAt },
        ),
        "2026-12-20T08:00:00.000Z",
      ),
    ],
  });
  assert(
    pushOmittedKind.status === 200 &&
      pushOmittedKind.data?.results?.[0]?.status === "applied" &&
      pushOmittedKind.data?.results?.[0]?.canonical?.habit_kind ===
        "reflection" &&
      pushOmittedKind.data?.results?.[0]?.canonical?.title ===
        "E2E Reflection Habit Omitted Kind",
    "sync_push update omitting habit_kind keeps reflection in canonical response",
  );

  const pushExplicitStandard = await rpc("sync_push", source.token, {
    p_device_public_key: sourceKey,
    p_events: [
      syncEvent(
        "habit",
        reflectHabitId,
        "upsert",
        habitPayload(
          reflectHabitId,
          "2026-12-21T08:00:00.000Z",
          "E2E Reflection Habit Explicit Standard",
          { habitKind: "standard", createdAt: reflectCreatedAt },
        ),
        "2026-12-21T08:00:00.000Z",
      ),
    ],
  });
  assert(
    pushExplicitStandard.status === 200 &&
      pushExplicitStandard.data?.results?.[0]?.status === "applied" &&
      pushExplicitStandard.data?.results?.[0]?.canonical?.habit_kind ===
        "reflection" &&
      pushExplicitStandard.data?.results?.[0]?.canonical?.title ===
        "E2E Reflection Habit Explicit Standard",
    "sync_push update sending habit_kind=standard keeps reflection immutable",
  );

  const invalidHabitId = `e2e-${stampText}-s006-invalid-kind`;
  const pushInvalidKind = await rpc("sync_push", source.token, {
    p_device_public_key: sourceKey,
    p_events: [
      syncEvent(
        "habit",
        invalidHabitId,
        "upsert",
        habitPayload(
          invalidHabitId,
          "2026-12-19T08:00:00.000Z",
          "E2E Invalid Kind Habit",
          { habitKind: "mindfulness", createdAt: reflectCreatedAt },
        ),
        "2026-12-19T08:00:00.000Z",
      ),
    ],
  });
  assert(
    pushInvalidKind.status === 200 &&
      pushInvalidKind.data?.results?.[0]?.status === "rejected" &&
      pushInvalidKind.data?.results?.[0]?.error_code === "invalid_payload",
    "sync_push invalid habit_kind insert is rejected with invalid_payload",
  );

  const pullSource = await rpc("sync_pull", source.token, {
    p_device_public_key: sourceKey,
    p_since_rev: 0,
    p_limit: 100,
  });
  const pulledSourceHabits = (pullSource.data?.rows ?? []).filter(
    (r: any) => r.entity_type === "habit",
  );
  assert(
    pullSource.status === 200 &&
      pulledSourceHabits.length === 1 &&
      pulledSourceHabits[0].payload?.id === reflectHabitId &&
      pulledSourceHabits[0].payload?.habit_kind === "reflection" &&
      pulledSourceHabits[0].payload?.title ===
        "E2E Reflection Habit Explicit Standard",
    "sync_pull returns reflection habit_kind and omits rejected invalid-kind row",
  );

  // -------------------------------------------------------------------------
  // 12. pulse_activity_sync RPC contract
  // -------------------------------------------------------------------------
  const emptyActivity = await rpc("pulse_activity_sync", source.token, {
    p_device_public_key: sourceKey,
    p_dates: [],
  });
  assert(
    emptyActivity.status === 200 &&
      canonicalJson(emptyActivity.data) === canonicalJson({ dates: [] }),
    "pulse_activity_sync empty array on fresh user returns exactly {dates:[]}",
  );

  const sourceDatesBeforeClaim = [
    "2026-12-20",
    "2026-12-22",
    "2026-12-25",
  ];
  const firstUnion = await rpc("pulse_activity_sync", source.token, {
    p_device_public_key: sourceKey,
    p_dates: ["2026-12-20", "2026-12-22", "2026-12-20"],
  });
  assert(
    firstUnion.status === 200 &&
      canonicalJson(firstUnion.data) ===
        canonicalJson({ dates: ["2026-12-20", "2026-12-22"] }),
    "pulse_activity_sync inserts caller union and returns sorted unique dates",
  );

  const replayUnion = await rpc("pulse_activity_sync", source.token, {
    p_device_public_key: sourceKey,
    p_dates: ["2026-12-20", "2026-12-22", "2026-12-20"],
  });
  assert(
    replayUnion.status === 200 &&
      canonicalJson(replayUnion.data) === canonicalJson(firstUnion.data) &&
      Object.keys(replayUnion.data ?? {}).sort().join(",") === "dates",
    "pulse_activity_sync replay is idempotent and returns only dates",
  );

  const unionAdd = await rpc("pulse_activity_sync", source.token, {
    p_device_public_key: sourceKey,
    p_dates: ["2026-12-22", "2026-12-25"],
  });
  assert(
    unionAdd.status === 200 &&
      canonicalJson(unionAdd.data) ===
        canonicalJson({ dates: sourceDatesBeforeClaim }),
    "pulse_activity_sync returns all caller dates sorted after union insert",
  );

  // Owner direct SELECT sees only own rows; other authenticated user sees none.
  const ownerDirect = await requestJson(
    `${API}/rest/v1/pulse_activity_days?select=activity_date&order=activity_date.asc`,
    { headers: userHeaders(source.token) },
  );
  assert(
    ownerDirect.status === 200 &&
      Array.isArray(ownerDirect.data) &&
      canonicalJson(ownerDirect.data.map((r: any) => r.activity_date)) ===
        canonicalJson(sourceDatesBeforeClaim),
    "pulse_activity_days owner direct SELECT sees own date rows",
  );

  const otherDirectBeforeOwn = await requestJson(
    `${API}/rest/v1/pulse_activity_days?select=activity_date`,
    { headers: userHeaders(other.token) },
  );
  assert(
    otherDirectBeforeOwn.status === 200 &&
      Array.isArray(otherDirectBeforeOwn.data) &&
      otherDirectBeforeOwn.data.length === 0,
    "other authenticated user direct SELECT sees no pulse_activity_days rows",
  );

  const anonDirect = await requestJson(
    `${API}/rest/v1/pulse_activity_days?select=activity_date`,
    { headers: anonHeaders() },
  );
  assert(
    anonDirect.status === 401 || anonDirect.status === 403,
    `anon direct SELECT on pulse_activity_days is denied (HTTP ${anonDirect.status})`,
  );

  const directInsert = await requestJson(`${API}/rest/v1/pulse_activity_days`, {
    method: "POST",
    headers: userHeaders(source.token),
    body: {
      user_id: source.userId,
      activity_date: "2026-12-26",
    },
  });
  assert(
    directInsert.status === 401 || directInsert.status === 403,
    `direct INSERT on pulse_activity_days is denied (HTTP ${directInsert.status})`,
  );

  const directDelete = await requestJson(
    `${API}/rest/v1/pulse_activity_days?activity_date=eq.2026-12-20`,
    {
      method: "DELETE",
      headers: userHeaders(source.token),
    },
  );
  assert(
    directDelete.status === 401 || directDelete.status === 403,
    `direct DELETE on pulse_activity_days is denied (HTTP ${directDelete.status})`,
  );

  const ownerAfterDeniedWrites = await requestJson(
    `${API}/rest/v1/pulse_activity_days?select=activity_date&order=activity_date.asc`,
    { headers: userHeaders(source.token) },
  );
  assert(
    ownerAfterDeniedWrites.status === 200 &&
      canonicalJson(
          (ownerAfterDeniedWrites.data ?? []).map((r: any) => r.activity_date),
        ) === canonicalJson(sourceDatesBeforeClaim),
    "denied direct writes leave pulse_activity_days unchanged",
  );

  // Auth / device-binding and payload edge cases on the bound `other` user.
  const utcDates = await queryUtcCalendarDates();
  const utcPlus1 = await rpc("pulse_activity_sync", other.token, {
    p_device_public_key: otherKey,
    p_dates: [utcDates.plus1],
  });
  assert(
    utcPlus1.status === 200 &&
      canonicalJson(utcPlus1.data) ===
        canonicalJson({ dates: [utcDates.plus1] }),
    `pulse_activity_sync accepts UTC+1 date ${utcDates.plus1}`,
  );

  const utcPlus2 = await rpc("pulse_activity_sync", other.token, {
    p_device_public_key: otherKey,
    p_dates: ["2026-11-03", utcDates.plus2],
  });
  assertRpcRejected(
    utcPlus2,
    "invalid_payload",
    `pulse_activity_sync UTC+2 date ${utcDates.plus2}`,
  );
  const otherAfterUtcPlus2 = await requestJson(
    `${API}/rest/v1/pulse_activity_days?select=activity_date&order=activity_date.asc`,
    { headers: userHeaders(other.token) },
  );
  assert(
    otherAfterUtcPlus2.status === 200 &&
      canonicalJson(
          (otherAfterUtcPlus2.data ?? []).map((r: any) => r.activity_date),
        ) === canonicalJson([utcDates.plus1]),
    "rejected UTC+2 payload inserts no sibling dates",
  );

  const overLimitDates = Array.from(
    { length: 1001 },
    (_, index) => addDaysToIsoDate("2020-01-01", index),
  );
  const overLimit = await rpc("pulse_activity_sync", other.token, {
    p_device_public_key: otherKey,
    p_dates: overLimitDates,
  });
  assertRpcRejected(
    overLimit,
    "invalid_payload",
    "pulse_activity_sync 1001-date payload",
  );
  const otherAfterOverLimit = await requestJson(
    `${API}/rest/v1/pulse_activity_days?select=activity_date&order=activity_date.asc`,
    { headers: userHeaders(other.token) },
  );
  assert(
    otherAfterOverLimit.status === 200 &&
      canonicalJson(
          (otherAfterOverLimit.data ?? []).map((r: any) => r.activity_date),
        ) === canonicalJson([utcDates.plus1]),
    "rejected >1,000-date payload inserts nothing",
  );

  const anonRpc = await requestJson(`${API}/rest/v1/rpc/pulse_activity_sync`, {
    method: "POST",
    headers: anonHeaders(),
    body: { p_device_public_key: sourceKey, p_dates: [] },
  });
  assert(
    anonRpc.status === 401 || anonRpc.status === 403,
    `unauthenticated/anon pulse_activity_sync call is denied (HTTP ${anonRpc.status})`,
  );

  const anonJwtRpc = await requestJson(
    `${API}/rest/v1/rpc/pulse_activity_sync`,
    {
      method: "POST",
      headers: anonAuthHeaders(),
      body: { p_device_public_key: sourceKey, p_dates: [] },
    },
  );
  assert(
    anonJwtRpc.status === 401 || anonJwtRpc.status === 403,
    `anon JWT pulse_activity_sync call is denied (HTTP ${anonJwtRpc.status})`,
  );

  const wrongDevice = await rpc("pulse_activity_sync", source.token, {
    p_device_public_key: otherKey,
    p_dates: [],
  });
  assertRpcRejected(
    wrongDevice,
    "device_key_not_bound",
    "pulse_activity_sync with another user's device key",
  );

  const crossUserDevice = await rpc("pulse_activity_sync", other.token, {
    p_device_public_key: sourceKey,
    p_dates: [],
  });
  assertRpcRejected(
    crossUserDevice,
    "device_key_not_bound",
    "pulse_activity_sync with another user's token/device pair",
  );

  // -------------------------------------------------------------------------
  // 13. Claim merge date union + habit_kind preservation
  // -------------------------------------------------------------------------
  const targetDatesBeforeClaim = ["2026-12-22", "2026-12-24"];
  const targetActivity = await rpc("pulse_activity_sync", target.token, {
    p_device_public_key: targetKey,
    p_dates: targetDatesBeforeClaim,
  });
  assert(
    targetActivity.status === 200 &&
      canonicalJson(targetActivity.data) ===
        canonicalJson({ dates: targetDatesBeforeClaim }),
    "target pulse_activity_sync stores target-only and overlapping dates",
  );

  const targetHabitId = `e2e-${stampText}-s006-target-habit`;
  const targetHabitPush = await rpc("sync_push", target.token, {
    p_device_public_key: targetKey,
    p_events: [
      syncEvent(
        "habit",
        targetHabitId,
        "upsert",
        habitPayload(
          targetHabitId,
          "2026-12-18T08:00:00.000Z",
          "E2E Target Standard Habit",
          { habitKind: "standard", createdAt: reflectCreatedAt },
        ),
        "2026-12-18T08:00:00.000Z",
      ),
    ],
  });
  assert(
    targetHabitPush.status === 200 &&
      targetHabitPush.data?.results?.[0]?.status === "applied" &&
      targetHabitPush.data?.results?.[0]?.canonical?.habit_kind === "standard",
    "target sync_push inserts standard habit before claim",
  );

  const spec006ClaimKey = crypto.randomUUID();
  const spec006ClaimPayload = {
    idempotency_key: spec006ClaimKey,
    issued_at: new Date().toISOString(),
    nonce: crypto.randomUUID(),
    public_key_b64: sourceKey,
    purpose: "claim_account",
    source_user_id: source.userId,
    target_user_id: target.userId,
  };
  const spec006Claim = await requestJson(
    `${API}/functions/v1/claim-account`,
    {
      method: "POST",
      headers: userHeaders(target.token),
      body: {
        idempotency_key: spec006ClaimKey,
        source_user_id: source.userId,
        source_token: source.token,
        signed: await signedEnvelope(spec006ClaimPayload, source.device),
      },
    },
  );
  assert(
    spec006Claim.status === 200 && spec006Claim.data?.status === "claimed",
    `Spec 006 claim-account returned 200 claimed (HTTP ${spec006Claim.status}: ${spec006Claim.text})`,
  );
  assert(
    canonicalJson(
          Object.keys(spec006Claim.data?.merged_counts ?? {}).sort(),
        ) === canonicalJson([
          "badge_unlocks",
          "check_ins",
          "habit_pause_periods",
          "habits",
          "shield_usages",
        ]) &&
      spec006Claim.data?.merged_counts?.habits === 1,
    "claim_account_merge keeps existing merged_counts keys and counts source habit",
  );

  const mergedDates = [
    "2026-12-20",
    "2026-12-22",
    "2026-12-24",
    "2026-12-25",
  ];
  assert(
    canonicalJson(await serverActivityDates(source.userId, "merged source")) ===
      canonicalJson([]),
    "claim_account_merge deletes source pulse_activity_days rows",
  );
  assert(
    canonicalJson(await serverActivityDates(target.userId, "claim target")) ===
      canonicalJson(mergedDates),
    "claim_account_merge unions source-only, target-only, and overlapping dates",
  );
  assert(
    canonicalJson(await serverActivityDates(other.userId, "other user")) ===
      canonicalJson([utcDates.plus1]),
    "claim_account_merge leaves other users' pulse_activity_days untouched",
  );

  const mergedSourceActivity = await rpc(
    "pulse_activity_sync",
    source.token,
    {
      p_device_public_key: sourceKey,
      p_dates: [],
    },
  );
  assertRpcRejected(
    mergedSourceActivity,
    "account_merged",
    "merged source pulse_activity_sync",
  );

  const targetPullAfterClaim = await rpc("sync_pull", target.token, {
    p_device_public_key: targetKey,
    p_since_rev: 0,
    p_limit: 100,
  });
  const mergedHabits = (targetPullAfterClaim.data?.rows ?? [])
    .filter((r: any) => r.entity_type === "habit")
    .map((r: any) => r.payload);
  const mergedSourceHabit = mergedHabits.find((h: any) =>
    h.id === reflectHabitId
  );
  const mergedTargetHabit = mergedHabits.find((h: any) =>
    h.id === targetHabitId
  );
  assert(
    targetPullAfterClaim.status === 200 &&
      mergedSourceHabit?.habit_kind === "reflection" &&
      mergedTargetHabit?.habit_kind === "standard",
    "claim merge preserves source reflection kind and target standard kind",
  );

  // -------------------------------------------------------------------------
  // 14. New-device restore of dates and habit_kind
  // -------------------------------------------------------------------------
  const restoreDevice = await createDeviceIdentity();
  const restoreBind = await bindDevice(
    target.token,
    target.userId,
    restoreDevice,
  );
  assert(
    restoreBind.status === 200 &&
      restoreBind.data?.device?.is_primary === false,
    "Spec 006 restore device binds as secondary to the claimed target",
  );

  const restoredActivity = await rpc("pulse_activity_sync", target.token, {
    p_device_public_key: restoreDevice.derived.public_key_b64,
    p_dates: [],
  });
  assert(
    restoredActivity.status === 200 &&
      canonicalJson(restoredActivity.data) ===
        canonicalJson({ dates: mergedDates }),
    "new device pulse_activity_sync with empty dates restores the full sorted union",
  );

  const restoredPull = await rpc("sync_pull", target.token, {
    p_device_public_key: restoreDevice.derived.public_key_b64,
    p_since_rev: 0,
    p_limit: 100,
  });
  const restoredHabits = (restoredPull.data?.rows ?? [])
    .filter((r: any) => r.entity_type === "habit")
    .map((r: any) => r.payload);
  assert(
    restoredPull.status === 200 &&
      restoredHabits.find((h: any) => h.id === reflectHabitId)
          ?.habit_kind === "reflection" &&
      restoredHabits.find((h: any) => h.id === targetHabitId)
          ?.habit_kind === "standard",
    "new device sync_pull restores habit_kind for reflection and standard habits",
  );

  // -------------------------------------------------------------------------
  // 15. delete-cloud-account removes server activity dates only for caller
  // -------------------------------------------------------------------------
  const deleteAccountUser = await createBoundUser("delete-account");
  const deleteAccountDate = "2026-12-05";
  const deleteAccountDates = await rpc(
    "pulse_activity_sync",
    deleteAccountUser.token,
    {
      p_device_public_key: deleteAccountUser.device.derived.public_key_b64,
      p_dates: [deleteAccountDate],
    },
  );
  assert(
    deleteAccountDates.status === 200 &&
      canonicalJson(deleteAccountDates.data) ===
        canonicalJson({ dates: [deleteAccountDate] }),
    "delete-account synthetic user has server activity date before deletion",
  );

  const deleteAccountRes = await requestJson(
    `${API}/functions/v1/delete-cloud-account`,
    {
      method: "POST",
      headers: userHeaders(deleteAccountUser.token),
      body: { scope: "account", confirm: true },
    },
  );
  assert(
    deleteAccountRes.status === 200 && deleteAccountRes.data?.deleted === true,
    `delete-cloud-account account scope removes server activity dates (HTTP ${deleteAccountRes.status})`,
  );
  assert(
    canonicalJson(
      await serverActivityDates(
        deleteAccountUser.userId,
        "account-scoped delete",
      ),
    ) === canonicalJson([]),
    "account-scoped delete-cloud-account leaves no pulse_activity_days rows",
  );

  const deleteCloudCopyRes = await requestJson(
    `${API}/functions/v1/delete-cloud-account`,
    {
      method: "POST",
      headers: userHeaders(target.token),
      body: { scope: "cloud_copy", confirm: true },
    },
  );
  assert(
    deleteCloudCopyRes.status === 200 &&
      deleteCloudCopyRes.data?.deleted === true,
    `delete-cloud-account cloud_copy removes server activity dates (HTTP ${deleteCloudCopyRes.status})`,
  );
  assert(
    canonicalJson(
      await serverActivityDates(target.userId, "cloud_copy target"),
    ) === canonicalJson([]),
    "cloud_copy delete-cloud-account leaves no pulse_activity_days rows for target",
  );
  assert(
    canonicalJson(await serverActivityDates(other.userId, "bystander user")) ===
      canonicalJson([utcDates.plus1]),
    "delete-cloud-account leaves other users' pulse_activity_days intact",
  );
}

interface HabitGroupE2EUser {
  token: string;
  userId: string;
  device: DeviceIdentity;
  habitId: string;
}

function rpcErrorCode(response: { data: any; text: string }) {
  return response.data?.error_code ?? response.data?.message ??
    response.data?.error?.code ?? response.text;
}

function isRpcError(
  response: { status: number; data: any; text: string },
  code: string,
) {
  return rpcErrorCode(response) === code && (
    response.status !== 200 || response.data?.ok === false
  );
}

function publicGroupState(pull: any, groupId: string) {
  return pull?.groups?.find((row: any) => row.group?.id === groupId);
}

async function syncHabit(
  user: {
    token: string;
    device: DeviceIdentity;
    habitId: string;
  },
  updatedAt: string,
  title: string,
  habitKind = "standard",
) {
  return await rpc("sync_push", user.token, {
    p_device_public_key: user.device.derived.public_key_b64,
    p_events: [
      syncEvent(
        "habit",
        user.habitId,
        "upsert",
        habitPayload(user.habitId, updatedAt, title, { habitKind }),
        updatedAt,
      ),
    ],
  });
}

async function runHabitGroupsSpec005Checks(
  runStamp: string,
  createdUserIds: string[],
) {
  const users: HabitGroupE2EUser[] = [];
  const prefix = `e2e-${runStamp}-g8`;
  const localDate = "2026-12-30";
  const updatedAt = "2026-12-30T10:00:00.000Z";

  for (let index = 0; index < 9; index++) {
    const session = await anonymousSignUp();
    createdUserIds.push(session.userId);
    const device = await createDeviceIdentity();
    const bound = await bindDevice(session.token, session.userId, device);
    assert(
      bound.status === 200 && bound.data?.device?.is_primary === true,
      `Habit Groups E2E user ${index + 1} bound a local device`,
    );
    const user = {
      ...session,
      device,
      habitId: `${prefix}-habit-${index + 1}`,
    };
    users.push(user);
    const synced = await syncHabit(
      user,
      updatedAt,
      `G8 Personal Habit ${index + 1}`,
    );
    assert(
      synced.status === 200 && synced.data?.results?.[0]?.status === "applied",
      `Habit Groups E2E user ${index + 1} synced a standard habit`,
    );
  }

  const [owner, member, secondMember, ...extraUsers] = users;
  const created = await rpc("create_habit_group", owner.token, {
    key: owner.device.derived.public_key_b64,
    name: `G8 Crew ${runStamp}`,
    title: "Daily movement",
    frequency: "daily",
    target: 7,
    habit_id: owner.habitId,
    local_date: localDate,
  });
  const groupId = created.data?.group_id;
  assert(
    created.status === 200 && typeof groupId === "string",
    "Habit Groups owner creates a group through the live RPC",
  );

  const invite = await rpc("create_habit_group_invite", owner.token, {
    key: owner.device.derived.public_key_b64,
    group_id: groupId,
  });
  const inviteCode = invite.data?.code;
  assert(
    invite.status === 200 && /^[0-9A-HJKMNP-TV-Z]{8}$/.test(inviteCode),
    "Habit Groups owner creates a live 7-day invite",
  );

  const unknown = await rpc("join_habit_group", member.token, {
    key: member.device.derived.public_key_b64,
    code: "ABCDEFGH",
    habit_id: member.habitId,
    local_date: localDate,
  });
  assert(
    isRpcError(unknown, "invite_not_found") &&
      rpcErrorCode(unknown) === "invite_not_found",
    "Habit Groups unknown invite returns invite_not_found",
  );

  const joinOne = await rpc("join_habit_group", member.token, {
    key: member.device.derived.public_key_b64,
    code: inviteCode,
    habit_id: member.habitId,
    local_date: localDate,
  });
  const joinTwo = await rpc("join_habit_group", secondMember.token, {
    key: secondMember.device.derived.public_key_b64,
    code: inviteCode,
    habit_id: secondMember.habitId,
    local_date: localDate,
  });
  assert(
    joinOne.status === 200 && joinTwo.status === 200,
    "Habit Groups invite admits two members into a three-user squad",
  );

  const revokedInvite = await rpc("create_habit_group_invite", owner.token, {
    key: owner.device.derived.public_key_b64,
    group_id: groupId,
  });
  await rpc("revoke_habit_group_invite", owner.token, {
    key: owner.device.derived.public_key_b64,
    code: revokedInvite.data?.code,
  });
  const revoked = await rpc("join_habit_group", extraUsers[0].token, {
    key: extraUsers[0].device.derived.public_key_b64,
    code: revokedInvite.data?.code,
    habit_id: extraUsers[0].habitId,
    local_date: localDate,
  });
  const expiredCode = `EXP${runStamp.slice(-5)}`;
  await runPsql(
    `INSERT INTO public.habit_group_invites(code,group_id,created_by,expires_at) VALUES (${
      sqlQuote(expiredCode)
    },${sqlQuote(groupId)}::uuid,${
      sqlQuote(owner.userId)
    }::uuid,now()-interval '1 second');`,
  );
  const expired = await rpc("join_habit_group", extraUsers[0].token, {
    key: extraUsers[0].device.derived.public_key_b64,
    code: expiredCode,
    habit_id: extraUsers[0].habitId,
    local_date: localDate,
  });
  assert(
    isRpcError(revoked, "invite_expired") &&
      rpcErrorCode(revoked) === "invite_expired" &&
      isRpcError(expired, "invite_expired") &&
      rpcErrorCode(expired) === "invite_expired",
    "Habit Groups revoked and expired invites return invite_expired",
  );

  for (const extra of extraUsers.slice(0, 5)) {
    const joined = await rpc("join_habit_group", extra.token, {
      key: extra.device.derived.public_key_b64,
      code: inviteCode,
      habit_id: extra.habitId,
      local_date: localDate,
    });
    assert(
      joined.status === 200,
      `Habit Groups fills capacity for ${extra.device.derived.display_handle}`,
    );
  }
  const ninth = await rpc("join_habit_group", extraUsers[5].token, {
    key: extraUsers[5].device.derived.public_key_b64,
    code: inviteCode,
    habit_id: extraUsers[5].habitId,
    local_date: localDate,
  });
  assert(
    isRpcError(ninth, "group_full") && rpcErrorCode(ninth) === "group_full",
    "Habit Groups rejects the ninth member with group_full",
  );

  const reflectionUser = extraUsers[5];
  const reflectionHabitId = `${prefix}-reflection-habit`;
  const reflectionSync = await syncHabit(
    { ...reflectionUser, habitId: reflectionHabitId },
    "2026-12-30T11:00:00.000Z",
    "G8 Reflection",
    "reflection",
  );
  assert(
    reflectionSync.status === 200 &&
      reflectionSync.data?.results?.[0]?.status === "applied",
    "Habit Groups reflection habit exists only through personal sync",
  );
  const reflectionLink = await rpc("join_habit_group", reflectionUser.token, {
    key: reflectionUser.device.derived.public_key_b64,
    code: inviteCode,
    habit_id: reflectionUser.habitId,
    local_date: localDate,
  });
  assert(
    isRpcError(reflectionLink, "group_full") &&
      rpcErrorCode(reflectionLink) === "group_full",
    "Habit Groups reaches capacity before reflection link validation",
  );
  const isolatedReflectionGroup = await rpc(
    "create_habit_group",
    reflectionUser.token,
    {
      key: reflectionUser.device.derived.public_key_b64,
      name: `No Reflection ${runStamp}`,
      title: "Not linkable",
      frequency: "daily",
      target: 7,
      habit_id: reflectionHabitId,
      local_date: localDate,
    },
  );
  assert(
    isolatedReflectionGroup.status !== 200 &&
      rpcErrorCode(isolatedReflectionGroup) === "habit_not_linkable",
    "Habit Groups rejects reflection habits as group links",
  );
  const rejectedGroupRows = await runPsql(
    `SELECT count(*) FROM public.habit_group_members WHERE user_id=${
      sqlQuote(reflectionUser.userId)
    }::uuid;`,
  );
  assert(
    rejectedGroupRows === "0",
    "Habit Groups reflection rejection creates no group membership rows",
  );

  const personalBefore = await requestJson(
    `${API}/rest/v1/habits?select=initial_shields,shields_remaining,frequency_type,target_days_per_week&id=eq.${
      encodeURIComponent(member.habitId)
    }`,
    { headers: userHeaders(member.token) },
  );
  const checkInId = `${prefix}-check-in`;
  const projected = await rpc("sync_push", member.token, {
    p_device_public_key: member.device.derived.public_key_b64,
    p_events: [
      syncEvent(
        "check_in",
        checkInId,
        "upsert",
        checkInPayload({
          id: checkInId,
          habitId: member.habitId,
          localDate,
          createdAt: updatedAt,
          updatedAt,
        }),
        updatedAt,
      ),
    ],
  });
  const pullAfterCheckIn = await rpc("groups_pull", owner.token, {
    key: owner.device.derived.public_key_b64,
  });
  const groupAfterCheckIn = publicGroupState(pullAfterCheckIn.data, groupId);
  const memberCheckIn = groupAfterCheckIn?.check_ins?.find((row: any) =>
    row.user_id === member.userId && row.local_date === localDate
  );
  assert(
    projected.status === 200 && memberCheckIn?.deleted_at === null,
    "Linked personal check-in projects to group history",
  );

  const tombstone = await rpc("sync_push", member.token, {
    p_device_public_key: member.device.derived.public_key_b64,
    p_events: [
      syncEvent(
        "check_in",
        checkInId,
        "delete",
        checkInPayload({
          id: checkInId,
          habitId: member.habitId,
          localDate,
          createdAt: updatedAt,
          updatedAt: "2026-12-30T12:00:00.000Z",
          deletedAt: "2026-12-30T12:00:00.000Z",
        }),
        "2026-12-30T12:00:00.000Z",
      ),
    ],
  });
  const pullAfterUndo = await rpc("groups_pull", owner.token, {
    key: owner.device.derived.public_key_b64,
  });
  const undoCheckIn = publicGroupState(pullAfterUndo.data, groupId)?.check_ins
    ?.find((row: any) =>
      row.user_id === member.userId && row.local_date === localDate
    );
  assert(
    tombstone.status === 200 && undoCheckIn?.deleted_at !== null,
    "Undo tombstones the linked group check-in",
  );

  const failureFunction = `e2e_g8_${runStamp}_fail_projection`;
  const failureTrigger = `e2e_g8_${runStamp}_fail_projection_trigger`;
  const failureCheckInId = `${prefix}-projection-failure`;
  try {
    await runPsql(
      `CREATE OR REPLACE FUNCTION public.${failureFunction}() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN IF NEW.user_id=${
        sqlQuote(member.userId)
      }::uuid THEN RAISE EXCEPTION 'e2e_projection_failure'; END IF; RETURN NEW; END $$; CREATE TRIGGER ${failureTrigger} AFTER INSERT OR UPDATE ON public.habit_group_checkins FOR EACH ROW EXECUTE FUNCTION public.${failureFunction}();`,
    );
    const failurePush = await rpc("sync_push", member.token, {
      p_device_public_key: member.device.derived.public_key_b64,
      p_events: [
        syncEvent(
          "check_in",
          failureCheckInId,
          "upsert",
          checkInPayload({
            id: failureCheckInId,
            habitId: member.habitId,
            localDate: "2026-12-29",
            createdAt: "2026-12-29T10:00:00.000Z",
            updatedAt: "2026-12-29T10:00:00.000Z",
          }),
          "2026-12-29T10:00:00.000Z",
        ),
      ],
    });
    const personalPull = await rpc("sync_pull", member.token, {
      p_device_public_key: member.device.derived.public_key_b64,
      p_since_rev: 0,
      p_limit: 100,
    });
    assert(
      failurePush.status === 200 &&
        failurePush.data?.results?.[0]?.status === "applied" &&
        (personalPull.data?.rows ?? []).some((row: any) =>
          row.entity_type === "check_in" &&
          row.payload?.id === failureCheckInId
        ),
      "Projection failure does not fail or roll back personal sync",
    );
  } finally {
    await runPsql(
      `DROP TRIGGER IF EXISTS ${failureTrigger} ON public.habit_group_checkins; DROP FUNCTION IF EXISTS public.${failureFunction}();`,
    );
  }

  const ownerPull = await rpc("groups_pull", owner.token, {
    key: owner.device.derived.public_key_b64,
  });
  const ownerState = publicGroupState(ownerPull.data, groupId);
  const memberPull = await rpc("groups_pull", member.token, {
    key: member.device.derived.public_key_b64,
  });
  const memberState = publicGroupState(memberPull.data, groupId);
  const nonMember = extraUsers[5];
  const nonMemberPull = await rpc("groups_pull", nonMember.token, {
    key: nonMember.device.derived.public_key_b64,
  });
  assert(
    ownerPull.status === 200 && memberPull.status === 200 &&
      ownerState?.members?.length === 8 &&
      ownerState?.check_ins?.every((row: any) =>
        "local_date" in row && !("habit_id" in row) && !("note" in row)
      ) &&
      ownerState?.members?.every((row: any) =>
        "display_handle" in row && !("habit_id" in row)
      ) &&
      ownerState?.links?.length === 1 &&
      ownerState?.links?.[0]?.user_id === owner.userId &&
      ownerState?.invites?.some((row: any) => row.code === inviteCode) &&
      memberState?.links?.length === 1 &&
      memberState?.links?.[0]?.user_id === member.userId &&
      memberState?.invites?.length === 0 &&
      nonMemberPull.data?.groups?.length === 0,
    "groups_pull enforces member scope, public dates/handles, own links, and owner invites",
  );

  const personalAfter = await requestJson(
    `${API}/rest/v1/habits?select=initial_shields,shields_remaining,frequency_type,target_days_per_week&id=eq.${
      encodeURIComponent(member.habitId)
    }`,
    { headers: userHeaders(member.token) },
  );
  assert(
    canonicalJson(personalBefore.data) === canonicalJson(personalAfter.data),
    "Habit Groups actions leave personal streak/shield fields unchanged",
  );

  const ownerLeave = await rpc("leave_habit_group", owner.token, {
    key: owner.device.derived.public_key_b64,
    group_id: groupId,
    local_date: localDate,
  });
  assert(
    ownerLeave.status === 200 &&
      ownerLeave.data?.new_owner_user_id === member.userId,
    "Habit Groups owner leave transfers to the oldest active member",
  );

  const personalBeforeCloudDeletion = await requestJson(
    `${API}/rest/v1/habits?select=initial_shields,shields_remaining,frequency_type,target_days_per_week&id=eq.${
      encodeURIComponent(member.habitId)
    }`,
    { headers: userHeaders(member.token) },
  );
  const cloudDeletion = await requestJson(
    `${API}/functions/v1/delete-cloud-account`,
    {
      method: "POST",
      headers: userHeaders(member.token),
      body: { scope: "cloud_copy", confirm: true },
    },
  );
  const afterDeletion = await rpc("groups_pull", secondMember.token, {
    key: secondMember.device.derived.public_key_b64,
  });
  const deletionState = publicGroupState(afterDeletion.data, groupId);
  const deletedCallerRows = await runPsql(
    `SELECT (SELECT count(*) FROM public.habit_group_members WHERE group_id=${
      sqlQuote(groupId)
    }::uuid AND user_id=${
      sqlQuote(member.userId)
    }::uuid) + (SELECT count(*) FROM public.habit_group_links WHERE group_id=${
      sqlQuote(groupId)
    }::uuid AND user_id=${
      sqlQuote(member.userId)
    }::uuid) + (SELECT count(*) FROM public.habit_group_checkins WHERE group_id=${
      sqlQuote(groupId)
    }::uuid AND user_id=${sqlQuote(member.userId)}::uuid);`,
  );
  assert(
    cloudDeletion.status === 200 && cloudDeletion.data?.deleted === true &&
      deletionState?.members?.some((row: any) =>
        row.user_id === secondMember.userId && row.role === "owner"
      ) && deletedCallerRows === "0",
    "Cloud deletion transfers ownership and removes caller group rows",
  );
  const pulseReferences = await runPsql(
    `SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname LIKE '%habit_group%' AND pg_get_functiondef(p.oid) ~ 'pulse_(writings|classifications)';`,
  );
  assert(
    pulseReferences === "0",
    "Habit Groups RPC definitions reference no Pulse writing/classification tables",
  );

  assert(
    canonicalJson(personalBefore.data) ===
      canonicalJson(personalBeforeCloudDeletion.data),
    "Habit Groups leave/reset actions leave personal streak and shields unchanged before cloud deletion",
  );
}

const stamp = Date.now();
const targetEmail = `e2e-target-${stamp}@streak.local`;
let targetUserId: string | undefined;
let sourceUserId: string | undefined;
let bystanderUserId: string | undefined;
const spec006UserIds: string[] = [];
const spec005UserIds: string[] = [];

try {
  // 1. Target account via local 6-digit email OTP (reads Mailpit).
  const target = await emailOtpSignUp(targetEmail);
  targetUserId = target.userId;

  // 2. Anonymous source account.
  const source = await anonymousSignUp();
  sourceUserId = source.userId;
  const bystander = await anonymousSignUp();
  bystanderUserId = bystander.userId;
  const bystanderDevice = await createDeviceIdentity();
  const bystanderBind = await bindDevice(
    bystander.token,
    bystander.userId,
    bystanderDevice,
  );
  assert(
    bystanderBind.status === 200,
    `E2E bystander account is bound for deletion-isolation checks (HTTP ${bystanderBind.status}: ${bystanderBind.data?.error?.code ?? bystanderBind.data?.code ?? "no-code"})`,
  );

  // 3. Bind source device key (primary on source).
  const sourceDevice = await createDeviceIdentity();
  const sourceBind = await bindDevice(
    source.token,
    source.userId,
    sourceDevice,
  );
  assert(
    sourceBind.status === 200 && sourceBind.data?.device?.is_primary === true,
    "Source device bound as primary via Edge Function bind-device-identity",
  );

  // 4. Source pushes 1 habit + 3 check-ins + 1 badge.
  const sourceHabitId = `e2e-${stamp}-h-src`;
  const sourceEvents = [
    syncEvent(
      "habit",
      sourceHabitId,
      "upsert",
      habitPayload(
        sourceHabitId,
        "2026-12-19T08:00:00.000Z",
        "E2E Source Habit",
      ),
      "2026-12-19T08:00:00.000Z",
    ),
    syncEvent(
      "check_in",
      `e2e-${stamp}-c-src-1`,
      "upsert",
      checkInPayload({
        id: `e2e-${stamp}-c-src-1`,
        habitId: sourceHabitId,
        localDate: "2026-12-20",
        createdAt: "2026-12-20T08:00:00.000Z",
        updatedAt: "2026-12-20T08:00:00.000Z",
      }),
      "2026-12-20T08:00:00.000Z",
    ),
    syncEvent(
      "check_in",
      `e2e-${stamp}-c-src-2`,
      "upsert",
      checkInPayload({
        id: `e2e-${stamp}-c-src-2`,
        habitId: sourceHabitId,
        localDate: "2026-12-21",
        createdAt: "2026-12-21T08:00:00.000Z",
        updatedAt: "2026-12-21T08:00:00.000Z",
        note: "source note",
      }),
      "2026-12-21T08:00:00.000Z",
    ),
    syncEvent(
      "check_in",
      `e2e-${stamp}-c-src-3`,
      "upsert",
      checkInPayload({
        id: `e2e-${stamp}-c-src-3`,
        habitId: sourceHabitId,
        localDate: "2026-12-22",
        createdAt: "2026-12-22T08:00:00.000Z",
        updatedAt: "2026-12-22T08:00:00.000Z",
      }),
      "2026-12-22T08:00:00.000Z",
    ),
    syncEvent(
      "badge_unlock",
      "first_checkin",
      "upsert",
      {
        badge_id: "first_checkin",
        habit_id: sourceHabitId,
        unlocked_at: "2026-12-20T08:00:00.000Z",
      },
      "2026-12-20T08:00:00.000Z",
    ),
  ];

  const push1 = await rpc("sync_push", source.token, {
    p_device_public_key: sourceDevice.derived.public_key_b64,
    p_events: sourceEvents,
  });
  assert(
    push1.status === 200 &&
      (push1.data?.results ?? []).every((r: any) => r.status === "applied"),
    "Source pushed 1 habit, 3 check-ins, 1 badge via sync_push (all applied)",
  );

  // 4b. Idempotent duplicate replay returns duplicate + stored canonicals.
  const replay = await rpc("sync_push", source.token, {
    p_device_public_key: sourceDevice.derived.public_key_b64,
    p_events: sourceEvents,
  });
  assert(
    replay.status === 200 &&
      (replay.data?.results ?? []).length === sourceEvents.length &&
      (replay.data?.results ?? []).every((r: any) => r.status === "duplicate"),
    "Replaying same sync_push batch returns duplicate for all events",
  );

  // 5. Claim source -> fresh target (target has no primary device yet).
  const idempotencyKey = crypto.randomUUID();
  const claimPayload = {
    idempotency_key: idempotencyKey,
    issued_at: new Date().toISOString(),
    nonce: crypto.randomUUID(),
    public_key_b64: sourceDevice.derived.public_key_b64,
    purpose: "claim_account",
    source_user_id: source.userId,
    target_user_id: target.userId,
  };
  const claimBody = {
    idempotency_key: idempotencyKey,
    source_user_id: source.userId,
    source_token: source.token,
    signed: await signedEnvelope(claimPayload, sourceDevice),
  };
  const claim = await requestJson(`${API}/functions/v1/claim-account`, {
    method: "POST",
    headers: userHeaders(target.token),
    body: claimBody,
  });
  assert(
    claim.status === 200 && claim.data?.status === "claimed",
    `claim-account returned 200 claimed (HTTP ${claim.status}: ${claim.text})`,
  );
  assert(
    claim.data?.merged_counts?.habits === 1 &&
      claim.data?.merged_counts?.check_ins === 3 &&
      claim.data?.merged_counts?.badge_unlocks === 1,
    "Atomic claim merge counts match source rows (habits=1, check_ins=3, badges=1)",
  );
  assert(
    claim.data?.primary_handle === sourceDevice.derived.display_handle,
    "Fresh target adopted claiming device display_handle as primary",
  );

  // 5b. Replay claim with same idempotency key → already_claimed, no dup counts.
  const claimReplay = await requestJson(`${API}/functions/v1/claim-account`, {
    method: "POST",
    headers: userHeaders(target.token),
    body: claimBody,
  });
  assert(
    claimReplay.status === 200 &&
      claimReplay.data?.status === "already_claimed" &&
      claimReplay.data?.merged_counts?.habits === 1,
    `Replaying same claim idempotency_key returns already_claimed with stored counts (HTTP ${claimReplay.status}: ${claimReplay.text})`,
  );

  // 5c. Source sync_push rejected after merge with account_merged.
  const sourcePostMerge = await rpc("sync_push", source.token, {
    p_device_public_key: sourceDevice.derived.public_key_b64,
    p_events: [],
  });
  assert(
    sourcePostMerge.status >= 400 &&
      sourcePostMerge.text.includes("account_merged"),
    "Merged source account sync_push is rejected with account_merged",
  );

  // 5d. Target pull with the claiming (source) device key returns merged history.
  const pull1 = await rpc("sync_pull", target.token, {
    p_device_public_key: sourceDevice.derived.public_key_b64,
    p_since_rev: 0,
    p_limit: 2,
  });
  assert(
    pull1.status === 200 &&
      pull1.data?.rows?.length === 2 &&
      pull1.data?.has_more === true,
    "sync_pull paginates merged history (limit=2, has_more=true)",
  );
  let sinceRev = pull1.data.next_since_rev;
  const allRows: any[] = [...pull1.data.rows];
  let profileSnapshot = pull1.data.profile;
  while (true) {
    const page = await rpc("sync_pull", target.token, {
      p_device_public_key: sourceDevice.derived.public_key_b64,
      p_since_rev: sinceRev,
      p_limit: 10,
    });
    assert(page.status === 200, "sync_pull page 2+ succeeds");
    allRows.push(...(page.data?.rows ?? []));
    if (page.data?.profile) profileSnapshot = page.data.profile;
    sinceRev = page.data.next_since_rev;
    if (!page.data?.has_more) break;
  }
  assert(
    profileSnapshot?.display_handle === sourceDevice.derived.display_handle,
    "Target profile snapshot shows adopted primary handle",
  );
  const mergedHabit = allRows.find((r) => r.entity_type === "habit");
  const mergedChecks = allRows.filter((r) => r.entity_type === "check_in");
  assert(
    mergedHabit?.payload?.id === sourceHabitId && mergedChecks.length === 3,
    "Target pull returns merged 1 habit + 3 check-ins across pages",
  );

  // 6. Second device on same target → secondary bind; multi-device union & tombstone.
  const device2 = await createDeviceIdentity();
  const bind2 = await bindDevice(target.token, target.userId, device2);
  assert(
    bind2.status === 200 && bind2.data?.device?.is_primary === false,
    "Second device binds as secondary (is_primary=false) preserving account primary",
  );
  assert(
    bind2.data?.profile?.display_handle ===
      sourceDevice.derived.display_handle,
    "Existing primary handle preserved on second device bind",
  );

  const conflictEvents = [
    // Newer same-date check-in overwrites note via LWW.
    syncEvent(
      "check_in",
      `e2e-${stamp}-c-d2-2`,
      "upsert",
      checkInPayload({
        id: `e2e-${stamp}-c-d2-2`,
        habitId: sourceHabitId,
        localDate: "2026-12-21",
        createdAt: "2026-12-21T09:00:00.000Z",
        updatedAt: "2026-12-23T12:00:00.000Z",
        note: "updated by second device",
      }),
      "2026-12-23T12:00:00.000Z",
    ),
    // New date unioned in.
    syncEvent(
      "check_in",
      `e2e-${stamp}-c-d2-4`,
      "upsert",
      checkInPayload({
        id: `e2e-${stamp}-c-d2-4`,
        habitId: sourceHabitId,
        localDate: "2026-12-23",
        createdAt: "2026-12-23T08:00:00.000Z",
        updatedAt: "2026-12-23T08:00:00.000Z",
      }),
      "2026-12-23T08:00:00.000Z",
    ),
    // Tombstone for the newly added date (delete with newer event time).
    syncEvent(
      "check_in",
      `e2e-${stamp}-c-d2-4`,
      "delete",
      checkInPayload({
        id: `e2e-${stamp}-c-d2-4`,
        habitId: sourceHabitId,
        localDate: "2026-12-23",
        createdAt: "2026-12-23T08:00:00.000Z",
        updatedAt: "2026-12-23T08:00:00.000Z",
      }),
      "2026-12-23T09:00:00.000Z",
    ),
  ];
  const push2 = await rpc("sync_push", target.token, {
    p_device_public_key: device2.derived.public_key_b64,
    p_events: conflictEvents,
  });
  assert(
    push2.status === 200 &&
      (push2.data?.results ?? []).every((r: any) => r.status === "applied"),
    "Second device pushed LWW conflict, new date, and tombstone events",
  );
  const pull2 = await rpc("sync_pull", target.token, {
    p_device_public_key: device2.derived.public_key_b64,
    p_since_rev: 0,
    p_limit: 100,
  });
  const checksAfter = (pull2.data?.rows ?? [])
    .filter((r: any) => r.entity_type === "check_in")
    .map((r: any) => r.payload);
  const dec21 = checksAfter.find((c: any) => c.local_date === "2026-12-21");
  const dec23 = checksAfter.find((c: any) => c.local_date === "2026-12-23");
  assert(
    dec21?.note === "updated by second device",
    "Same-date check-in LWW keeps newer updated_at note",
  );
  assert(
    checksAfter.filter((c: any) => c.local_date === "2026-12-21").length === 1,
    "Same-date check-in identity is (habit_id, local_date) — single row remains",
  );
  assert(
    dec23?.deleted_at !== null && dec23?.deleted_at !== undefined,
    "Newer delete tombstone wins over older active check-in",
  );

  // 7. RLS and sanitized public views.
  const ownHabits = await requestJson(
    `${API}/rest/v1/habits?select=id,title`,
    { headers: userHeaders(target.token) },
  );
  assert(
    ownHabits.status === 200 &&
      Array.isArray(ownHabits.data) &&
      ownHabits.data.length === 1 &&
      ownHabits.data[0].id === sourceHabitId,
    "Owner RLS SELECT returns only the merged habit for target user",
  );

  const anonHabits = await requestJson(`${API}/rest/v1/habits?select=id`, {
    headers: anonHeaders(),
  });
  assert(
    anonHabits.status === 401 || anonHabits.status === 403,
    "Anon key cannot read base habits table",
  );

  const publicProfiles = await requestJson(
    `${API}/rest/v1/public_profiles?select=*&limit=100`,
    { headers: userHeaders(target.token) },
  );
  const publicProfileColumns = (await runPsql(
    `SELECT column_name FROM information_schema.columns WHERE table_schema='public' AND table_name='public_profiles' ORDER BY column_name;`,
  )).split("\n");
  assert(
    publicProfiles.status === 200 &&
      Array.isArray(publicProfiles.data) &&
      canonicalJson(publicProfileColumns) ===
        canonicalJson(["anonymous_id", "created_at", "display_handle"]),
    "Authenticated public_profiles view exposes exactly the whitelisted columns",
  );
  assert(
    Array.isArray(publicProfiles.data) &&
      publicProfiles.data.every((row: Record<string, unknown>) =>
        canonicalJson(Object.keys(row).sort()) ===
          canonicalJson(["anonymous_id", "created_at", "display_handle"])
      ),
    "Authenticated public_profiles rows contain exactly the whitelisted columns",
  );
  const hiddenProfileRows = await requestJson(
    `${API}/rest/v1/public_profiles?select=anonymous_id&anonymous_id=in.(${
      encodeURIComponent(sourceDevice.derived.anonymous_id)
    },${encodeURIComponent(bystanderDevice.derived.anonymous_id)})`,
    { headers: userHeaders(target.token) },
  );
  assert(
    hiddenProfileRows.status === 200 &&
      Array.isArray(hiddenProfileRows.data) &&
      hiddenProfileRows.data.length === 0,
    "Authenticated public_profiles view excludes merged source and private bystander rows",
  );

  const anonPublic = await requestJson(
    `${API}/rest/v1/public_profiles?select=*`,
    { headers: anonHeaders() },
  );
  assert(
    anonPublic.status === 401 || anonPublic.status === 403,
    "Anon key cannot read public_profiles view",
  );

  // 7b. Spec 004 end-to-end privacy checks (heatmap + wellbeing index).
  // Synthetic AQ-*/NZ-* data is isolated via psql and always cleaned up.
  const pulseWeeks = await queryPulseWeekKeys();
  try {
    await runPulseSpec004Checks(target.token, pulseWeeks);
  } finally {
    await cleanupPulseSpec004Data(pulseWeeks.priorWeekKey);
  }

  // 7c. Spec 006 reflection habit/activity-date sync, claim, new-device
  // restore, and cloud-deletion checks on isolated synthetic users.
  await runReflectionSpec006Checks(String(stamp), spec006UserIds);

  // 7d. Spec 005 live multi-user group management, projection, privacy,
  // ownership, and isolation checks on synthetic anonymous users.
  await runHabitGroupsSpec005Checks(String(stamp), spec005UserIds);

  // 8. delete-cloud-account confirmation/scope checks + account deletion.
  const missingConfirm = await requestJson(
    `${API}/functions/v1/delete-cloud-account`,
    {
      method: "POST",
      headers: userHeaders(target.token),
      body: { scope: "account" },
    },
  );
  assert(
    missingConfirm.status === 400 &&
      missingConfirm.data?.error?.code === "confirmation_required",
    "delete-cloud-account rejects missing confirm with 400 confirmation_required",
  );
  const badScope = await requestJson(
    `${API}/functions/v1/delete-cloud-account`,
    {
      method: "POST",
      headers: userHeaders(target.token),
      body: { scope: "everything", confirm: true },
    },
  );
  assert(
    badScope.status === 400 && badScope.data?.error?.code === "invalid_scope",
    "delete-cloud-account rejects invalid scope with 400 invalid_scope",
  );

  const delAccount = await requestJson(
    `${API}/functions/v1/delete-cloud-account`,
    {
      method: "POST",
      headers: userHeaders(target.token),
      body: { scope: "account", confirm: true },
    },
  );
  assert(
    delAccount.status === 200 && delAccount.data?.deleted === true,
    "delete-cloud-account scope=account confirm=true returns {deleted:true}",
  );

  const afterDeleteUser = await requestJson(
    `${API}/auth/v1/admin/users/${target.userId}`,
    { headers: serviceHeaders() },
  );
  assert(
    afterDeleteUser.status === 404 ||
      afterDeleteUser.data?.error_code === "user_not_found" ||
      afterDeleteUser.data?.code === 404,
    "Target Auth user removed after account-scope cloud deletion",
  );

  // Isolated bystander remains untouched by target deletion.
  const bystanderCheck = await requestJson(
    `${API}/rest/v1/profiles?select=user_id,display_handle&user_id=eq.${bystander.userId}`,
    { headers: serviceHeaders() },
  );
  assert(
    bystanderCheck.status === 200 &&
      Array.isArray(bystanderCheck.data) &&
      bystanderCheck.data.length === 1 &&
      bystanderCheck.data[0].user_id === bystander.userId,
    "Other accounts remain untouched after delete-cloud-account",
  );

  console.log(`\n✅ ALL ${checks} LOCAL-STACK E2E ASSERTIONS PASSED`);
  console.log(`   Target email: ${targetEmail}`);
} finally {
  await cleanupAuthUser(targetUserId);
  await cleanupAuthUser(sourceUserId);
  await cleanupAuthUser(bystanderUserId);
  for (const userId of spec006UserIds) {
    await cleanupAuthUser(userId);
  }
  for (const userId of spec005UserIds) {
    await cleanupAuthUser(userId);
  }
}
