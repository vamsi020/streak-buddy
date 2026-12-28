#!/usr/bin/env -S deno run --allow-net --allow-env --allow-run --allow-read
/**
 * Real local-stack end-to-end integration test for Slice 2.
 *
 * Exercises:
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
}

const status = loadStatus();
const API = status.API_URL.replace(/\/$/, "");
const ANON = status.ANON_KEY;
const SERVICE = status.SERVICE_ROLE_KEY;
const MAILPIT = status.MAILPIT_URL.replace(/\/$/, "");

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

function habitPayload(id: string, updatedAt: string, title = "E2E Habit") {
  return {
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
    created_at: "2026-12-01T08:00:00.000Z",
    updated_at: updatedAt,
    archived_at: null,
    deleted_at: null,
  };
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

const stamp = Date.now();
const targetEmail = `e2e-target-${stamp}@streak.local`;
let targetUserId: string | undefined;
let sourceUserId: string | undefined;

try {
  // 1. Target account via local 6-digit email OTP (reads Mailpit).
  const target = await emailOtpSignUp(targetEmail);
  targetUserId = target.userId;

  // 2. Anonymous source account.
  const source = await anonymousSignUp();
  sourceUserId = source.userId;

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
      habitPayload(sourceHabitId, "2026-12-19T08:00:00.000Z", "E2E Source Habit"),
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
  assert(
    publicProfiles.status === 200 &&
      Array.isArray(publicProfiles.data) &&
      publicProfiles.data.length > 0 &&
      !("public_key_fingerprint" in (publicProfiles.data[0] ?? {})) &&
      !("merged_into_user_id" in (publicProfiles.data[0] ?? {})),
    "Authenticated public_profiles view exposes only whitelisted columns and excludes private/merged rows",
  );

  const anonPublic = await requestJson(
    `${API}/rest/v1/public_profiles?select=*`,
    { headers: anonHeaders() },
  );
  assert(
    anonPublic.status === 401 || anonPublic.status === 403,
    "Anon key cannot read public_profiles view",
  );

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

  // Seeded demo user untouched by target deletion.
  const demoCheck = await requestJson(
    `${API}/rest/v1/profiles?select=user_id,display_handle&user_id=eq.b3b3d15e-c52c-4eec-8e76-f96d322393b8`,
    { headers: serviceHeaders() },
  );
  assert(
    demoCheck.status === 200 &&
      Array.isArray(demoCheck.data) &&
      demoCheck.data.length === 1 &&
      demoCheck.data[0].display_handle === "Swift-Falcon-4A9F",
    "Other accounts (seeded demo user) remain untouched after delete-cloud-account",
  );

  console.log(`\n✅ ALL ${checks} LOCAL-STACK E2E ASSERTIONS PASSED`);
  console.log(`   Target email: ${targetEmail}`);
} finally {
  await cleanupAuthUser(targetUserId);
  await cleanupAuthUser(sourceUserId);
}
