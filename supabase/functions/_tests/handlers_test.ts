/**
 * Unit/contract tests for all three Edge Function handlers:
 *   - `bind-device-identity`
 *   - `claim-account`
 *   - `delete-cloud-account`
 */

import {
  createSupabaseServiceClient,
  type DeviceIdentityRow,
  type ProfileRow,
  RestError,
} from "../_shared/auth.ts";
import { canonicalizeJson } from "../_shared/canonical.ts";
import {
  base64UrlNoPadEncode,
  derivePublicIdentityFromB64,
} from "../_shared/handle.ts";
import { handleBindDeviceIdentity } from "../bind-device-identity/index.ts";
import { handleClaimAccount } from "../claim-account/index.ts";
import { handleDeleteCloudAccount } from "../delete-cloud-account/index.ts";

function assertEq<T>(actual: T, expected: T, label: string): void {
  if (actual !== expected) {
    throw new Error(
      `${label}: expected ${JSON.stringify(expected)}, got ${
        JSON.stringify(actual)
      }`,
    );
  }
}

const FIXED_NOW = new Date("2026-12-27T12:00:00.000Z");

async function generateKeypair() {
  const kp = (await crypto.subtle.generateKey(
    { name: "Ed25519" },
    true,
    ["sign", "verify"],
  )) as CryptoKeyPair;
  const rawPub = new Uint8Array(
    await crypto.subtle.exportKey("raw", kp.publicKey),
  );
  const publicKeyB64 = base64UrlNoPadEncode(rawPub);
  const derived = await derivePublicIdentityFromB64(publicKeyB64);
  return { privateKey: kp.privateKey, derived };
}

async function signPayload(
  privateKey: CryptoKey,
  publicKeyB64: string,
  payload: Record<string, unknown>,
) {
  const payloadUtf8 = canonicalizeJson(payload);
  const sig = new Uint8Array(
    await crypto.subtle.sign(
      "Ed25519",
      privateKey,
      new TextEncoder().encode(payloadUtf8),
    ),
  );
  return {
    public_key_b64: publicKeyB64,
    signature_b64: base64UrlNoPadEncode(sig),
    payload_utf8: payloadUtf8,
  };
}

function makePost(path: string, body: unknown, token?: string): Request {
  const headers: Record<string, string> = {
    "content-type": "application/json",
  };
  if (token) {
    headers.authorization = `Bearer ${token}`;
  }
  return new Request(`https://example.supabase.co/functions/v1/${path}`, {
    method: "POST",
    headers,
    body: JSON.stringify(body),
  });
}

function emptyProfile(userId: string): ProfileRow {
  return {
    user_id: userId,
    visibility_tier: "anonymous",
    primary_device_key: null,
    display_handle: null,
    anonymous_id: null,
    public_key_fingerprint: null,
    merged_into_user_id: null,
    server_rev: 1,
  };
}

// ---------------------------------------------------------------------------
// bind-device-identity
// ---------------------------------------------------------------------------

Deno.test("bind-device-identity: fresh bind sets primary and returns 200", async () => {
  const { privateKey, derived } = await generateKeypair();
  const userId = "11111111-1111-4111-8111-111111111111";
  let inserted: DeviceIdentityRow | null = null;
  let profile = emptyProfile(userId);

  const signed = await signPayload(privateKey, derived.public_key_b64, {
    anonymous_id: derived.anonymous_id,
    display_handle: derived.display_handle,
    issued_at: FIXED_NOW.toISOString(),
    nonce: "nonce-1",
    public_key_b64: derived.public_key_b64,
    public_key_fingerprint: derived.public_key_fingerprint,
    purpose: "bind_device",
    user_id: userId,
  });

  const res = await handleBindDeviceIdentity(
    makePost("bind-device-identity", { signed }, "target-jwt"),
    {
      verifyToken: async (jwt) =>
        jwt === "target-jwt" ? { id: userId, is_anonymous: true } : null,
      getProfile: async () => profile,
      getDeviceIdentity: async () => inserted,
      insertDeviceIdentity: async (input) => {
        inserted = {
          public_key_b64: input.public_key_b64,
          user_id: input.user_id,
          anonymous_id: input.anonymous_id,
          public_key_fingerprint: input.public_key_fingerprint,
          display_handle: input.display_handle,
          is_primary: input.is_primary,
          revoked_at: null,
          server_rev: 2,
        };
        return inserted;
      },
      updateDeviceIdentity: async () => {
        throw new Error("unexpected update");
      },
      updateProfilePrimary: async (_uid, patch) => {
        profile = { ...profile, ...patch, server_rev: 3 };
        return profile;
      },
      now: () => FIXED_NOW,
    },
  );

  assertEq(res.status, 200, "status");
  const json = await res.json();
  assertEq(json.user_id, userId, "user_id");
  assertEq(json.device.is_primary, true, "is_primary");
  assertEq(json.profile.display_handle, derived.display_handle, "handle");
  assertEq(json.server_rev, 3, "server_rev");
});

Deno.test("bind-device-identity: auth/derivation/conflict/merged errors", async () => {
  const { privateKey, derived } = await generateKeypair();
  const userId = "11111111-1111-4111-8111-111111111111";
  const otherId = "99999999-9999-4999-8999-999999999999";

  const baseDeps = {
    verifyToken: async (jwt: string) =>
      jwt === "target-jwt" ? { id: userId, is_anonymous: false } : null,
    getProfile: async () => emptyProfile(userId),
    getDeviceIdentity: async () => null,
    insertDeviceIdentity: async () => {
      throw new Error("must not mutate");
    },
    updateDeviceIdentity: async () => {
      throw new Error("must not mutate");
    },
    updateProfilePrimary: async () => {
      throw new Error("must not mutate");
    },
    now: () => FIXED_NOW,
  };

  // Missing token -> 401 token_missing
  const missingRes = await handleBindDeviceIdentity(
    makePost("bind-device-identity", {}),
    baseDeps,
  );
  assertEq(missingRes.status, 401, "missing status");
  assertEq((await missingRes.json()).error.code, "token_missing", "missing code");

  // Non-POST -> 405
  const getRes = await handleBindDeviceIdentity(
    new Request("https://example.supabase.co/functions/v1/bind-device-identity"),
    baseDeps,
  );
  assertEq(getRes.status, 405, "get status");

  // Mismatched derived handle -> 400 identity_derivation_mismatch
  const badHandleSigned = await signPayload(
    privateKey,
    derived.public_key_b64,
    {
      anonymous_id: derived.anonymous_id,
      display_handle: "Wrong-Handle-0000",
      issued_at: FIXED_NOW.toISOString(),
      nonce: "nonce-1",
      public_key_b64: derived.public_key_b64,
      public_key_fingerprint: derived.public_key_fingerprint,
      purpose: "bind_device",
      user_id: userId,
    },
  );
  const mismatchRes = await handleBindDeviceIdentity(
    makePost("bind-device-identity", { signed: badHandleSigned }, "target-jwt"),
    baseDeps,
  );
  assertEq(mismatchRes.status, 400, "mismatch status");
  assertEq(
    (await mismatchRes.json()).error.code,
    "identity_derivation_mismatch",
    "mismatch code",
  );

  // Merged profile -> 409 account_merged
  const validSigned = await signPayload(privateKey, derived.public_key_b64, {
    anonymous_id: derived.anonymous_id,
    display_handle: derived.display_handle,
    issued_at: FIXED_NOW.toISOString(),
    nonce: "nonce-1",
    public_key_b64: derived.public_key_b64,
    public_key_fingerprint: derived.public_key_fingerprint,
    purpose: "bind_device",
    user_id: userId,
  });
  const mergedRes = await handleBindDeviceIdentity(
    makePost("bind-device-identity", { signed: validSigned }, "target-jwt"),
    {
      ...baseDeps,
      getProfile: async () => ({
        ...emptyProfile(userId),
        merged_into_user_id: otherId,
      }),
    },
  );
  assertEq(mergedRes.status, 409, "merged status");
  assertEq((await mergedRes.json()).error.code, "account_merged", "merged code");

  // Already bound to another user -> 409 device_key_already_bound
  const conflictRes = await handleBindDeviceIdentity(
    makePost("bind-device-identity", { signed: validSigned }, "target-jwt"),
    {
      ...baseDeps,
      getDeviceIdentity: async () => ({
        public_key_b64: derived.public_key_b64,
        user_id: otherId,
        anonymous_id: derived.anonymous_id,
        public_key_fingerprint: derived.public_key_fingerprint,
        display_handle: derived.display_handle,
        is_primary: true,
        revoked_at: null,
        server_rev: 5,
      }),
    },
  );
  assertEq(conflictRes.status, 409, "conflict status");
  assertEq(
    (await conflictRes.json()).error.code,
    "device_key_already_bound",
    "conflict code",
  );
});

Deno.test("bind-device-identity: idempotent reactivation clears revoked_at", async () => {
  const { privateKey, derived } = await generateKeypair();
  const userId = "11111111-1111-4111-8111-111111111111";
  let reactivated = false;

  const signed = await signPayload(privateKey, derived.public_key_b64, {
    anonymous_id: derived.anonymous_id,
    display_handle: derived.display_handle,
    issued_at: FIXED_NOW.toISOString(),
    nonce: "nonce-1",
    public_key_b64: derived.public_key_b64,
    public_key_fingerprint: derived.public_key_fingerprint,
    purpose: "bind_device",
    user_id: userId,
  });

  const res = await handleBindDeviceIdentity(
    makePost("bind-device-identity", { signed }, "target-jwt"),
    {
      verifyToken: async () => ({ id: userId, is_anonymous: false }),
      getProfile: async () => ({
        ...emptyProfile(userId),
        primary_device_key: "other-key",
        display_handle: "Existing-Handle-1234",
      }),
      getDeviceIdentity: async () => ({
        public_key_b64: derived.public_key_b64,
        user_id: userId,
        anonymous_id: derived.anonymous_id,
        public_key_fingerprint: derived.public_key_fingerprint,
        display_handle: derived.display_handle,
        is_primary: false,
        revoked_at: "2026-12-26T00:00:00.000Z",
        server_rev: 4,
      }),
      insertDeviceIdentity: async () => {
        throw new Error("should reactivate, not insert");
      },
      updateDeviceIdentity: async (pk, patch) => {
        reactivated = patch.revoked_at === null && patch.is_primary === false;
        return {
          public_key_b64: pk,
          user_id: userId,
          anonymous_id: derived.anonymous_id,
          public_key_fingerprint: derived.public_key_fingerprint,
          display_handle: derived.display_handle,
          is_primary: false,
          revoked_at: null,
          server_rev: 6,
        };
      },
      updateProfilePrimary: async () => {
        throw new Error("must preserve existing primary");
      },
      now: () => FIXED_NOW,
    },
  );

  assertEq(res.status, 200, "status");
  assertEq(reactivated, true, "reactivated");
  const json = await res.json();
  assertEq(json.device.is_primary, false, "secondary");
  assertEq(json.profile.display_handle, "Existing-Handle-1234", "preserved");
});

// ---------------------------------------------------------------------------
// claim-account
// ---------------------------------------------------------------------------

Deno.test("claim-account: fresh claim calls RPC and best-effort signs out source", async () => {
  const { privateKey, derived } = await generateKeypair();
  const targetId = "22222222-2222-4222-8222-222222222222";
  const sourceId = "11111111-1111-4111-8111-111111111111";
  const idemKey = "33333333-3333-4333-8333-333333333333";
  let signedOutToken: string | null = null;

  const signed = await signPayload(privateKey, derived.public_key_b64, {
    idempotency_key: idemKey,
    issued_at: FIXED_NOW.toISOString(),
    nonce: "nonce-1",
    public_key_b64: derived.public_key_b64,
    purpose: "claim_account",
    source_user_id: sourceId,
    target_user_id: targetId,
  });

  const res = await handleClaimAccount(
    makePost(
      "claim-account",
      {
        idempotency_key: idemKey,
        source_user_id: sourceId,
        source_token: "source-jwt",
        signed,
      },
      "target-jwt",
    ),
    {
      verifyToken: async (jwt) => {
        if (jwt === "target-jwt") return { id: targetId, is_anonymous: false };
        if (jwt === "source-jwt") return { id: sourceId, is_anonymous: true };
        return null;
      },
      getProfile: async (uid) => emptyProfile(uid),
      getDeviceIdentity: async () => ({
        public_key_b64: derived.public_key_b64,
        user_id: sourceId,
        anonymous_id: derived.anonymous_id,
        public_key_fingerprint: derived.public_key_fingerprint,
        display_handle: derived.display_handle,
        is_primary: true,
        revoked_at: null,
        server_rev: 1,
      }),
      callClaimAccountMerge: async (args) => {
        assertEq(args.p_source_user_id, sourceId, "rpc source");
        assertEq(args.p_target_user_id, targetId, "rpc target");
        assertEq(args.p_anonymous_id, null, "rpc anon null when source set");
        return {
          status: "claimed",
          target_user_id: targetId,
          primary_handle: derived.display_handle,
          merged_counts: {
            habits: 1,
            habit_pause_periods: 0,
            check_ins: 2,
            shield_usages: 0,
            badge_unlocks: 1,
          },
          server_rev: 10,
        };
      },
      signOutUserGlobal: async (tok) => {
        signedOutToken = tok;
        throw new Error("simulated signout failure must not fail claim");
      },
      now: () => FIXED_NOW,
    },
  );

  assertEq(res.status, 200, "status");
  assertEq(signedOutToken, "source-jwt", "best-effort signout attempted");
  const json = await res.json();
  assertEq(json.status, "claimed", "claim status");
  assertEq(json.primary_handle, derived.display_handle, "primary_handle");
});

Deno.test("claim-account: local-only claim passes derived metadata to RPC", async () => {
  const { privateKey, derived } = await generateKeypair();
  const targetId = "22222222-2222-4222-8222-222222222222";
  const idemKey = "44444444-4444-4444-8444-444444444444";

  const signed = await signPayload(privateKey, derived.public_key_b64, {
    idempotency_key: idemKey,
    issued_at: FIXED_NOW.toISOString(),
    nonce: "nonce-2",
    public_key_b64: derived.public_key_b64,
    purpose: "claim_account",
    source_user_id: null,
    target_user_id: targetId,
  });

  const res = await handleClaimAccount(
    makePost(
      "claim-account",
      {
        idempotency_key: idemKey,
        source_user_id: null,
        source_token: null,
        signed,
      },
      "target-jwt",
    ),
    {
      verifyToken: async () => ({ id: targetId, is_anonymous: false }),
      getProfile: async (uid) => emptyProfile(uid),
      getDeviceIdentity: async () => null,
      callClaimAccountMerge: async (args) => {
        assertEq(args.p_source_user_id, null, "source null");
        assertEq(args.p_anonymous_id, derived.anonymous_id, "derived anon");
        assertEq(
          args.p_public_key_fingerprint,
          derived.public_key_fingerprint,
          "derived fp",
        );
        assertEq(
          args.p_display_handle,
          derived.display_handle,
          "derived handle",
        );
        return {
          status: "claimed",
          target_user_id: targetId,
          primary_handle: derived.display_handle,
          merged_counts: {
            habits: 0,
            habit_pause_periods: 0,
            check_ins: 0,
            shield_usages: 0,
            badge_unlocks: 0,
          },
          server_rev: 5,
        };
      },
      signOutUserGlobal: async () => {
        throw new Error("must not sign out for local-only claim");
      },
      now: () => FIXED_NOW,
    },
  );

  assertEq(res.status, 200, "status");
});

Deno.test("claim-account: source proof, third-user conflict, and RPC error mapping", async () => {
  const { privateKey, derived } = await generateKeypair();
  const targetId = "22222222-2222-4222-8222-222222222222";
  const sourceId = "11111111-1111-4111-8111-111111111111";
  const thirdId = "99999999-9999-4999-8999-999999999999";
  const idemKey = "55555555-5555-4555-8555-555555555555";

  const signed = await signPayload(privateKey, derived.public_key_b64, {
    idempotency_key: idemKey,
    issued_at: FIXED_NOW.toISOString(),
    nonce: "nonce-3",
    public_key_b64: derived.public_key_b64,
    purpose: "claim_account",
    source_user_id: sourceId,
    target_user_id: targetId,
  });

  const makeReq = (sourceToken: string | null) =>
    makePost(
      "claim-account",
      {
        idempotency_key: idemKey,
        source_user_id: sourceId,
        source_token: sourceToken,
        signed,
      },
      "target-jwt",
    );

  // Missing source_token -> 403 source_proof_invalid
  const noSrcRes = await handleClaimAccount(makeReq(null), {
    verifyToken: async () => ({ id: targetId, is_anonymous: false }),
    getProfile: async () => emptyProfile(sourceId),
    getDeviceIdentity: async () => null,
    callClaimAccountMerge: async () => {
      throw new Error("must not call rpc");
    },
    signOutUserGlobal: async () => {},
    now: () => FIXED_NOW,
  });
  assertEq(noSrcRes.status, 403, "missing src status");
  assertEq(
    (await noSrcRes.json()).error.code,
    "source_proof_invalid",
    "missing src code",
  );

  // Wrong source_token sub -> 403 source_proof_invalid
  const wrongSubRes = await handleClaimAccount(makeReq("wrong-jwt"), {
    verifyToken: async (jwt) =>
      jwt === "target-jwt"
        ? { id: targetId, is_anonymous: false }
        : { id: thirdId, is_anonymous: true },
    getProfile: async () => emptyProfile(sourceId),
    getDeviceIdentity: async () => null,
    callClaimAccountMerge: async () => {
      throw new Error("must not call rpc");
    },
    signOutUserGlobal: async () => {},
    now: () => FIXED_NOW,
  });
  assertEq(wrongSubRes.status, 403, "wrong sub status");
  assertEq(
    (await wrongSubRes.json()).error.code,
    "source_proof_invalid",
    "wrong sub code",
  );

  // Third-user active binding -> 409 device_key_already_bound
  const thirdRes = await handleClaimAccount(makeReq("source-jwt"), {
    verifyToken: async (jwt) =>
      jwt === "target-jwt"
        ? { id: targetId, is_anonymous: false }
        : { id: sourceId, is_anonymous: true },
    getProfile: async () => emptyProfile(sourceId),
    getDeviceIdentity: async () => ({
      public_key_b64: derived.public_key_b64,
      user_id: thirdId,
      anonymous_id: derived.anonymous_id,
      public_key_fingerprint: derived.public_key_fingerprint,
      display_handle: derived.display_handle,
      is_primary: true,
      revoked_at: null,
      server_rev: 1,
    }),
    callClaimAccountMerge: async () => {
      throw new Error("must not call rpc");
    },
    signOutUserGlobal: async () => {},
    now: () => FIXED_NOW,
  });
  assertEq(thirdRes.status, 409, "third status");
  assertEq(
    (await thirdRes.json()).error.code,
    "device_key_already_bound",
    "third code",
  );

  // RPC idempotency_key_conflict -> 409
  const rpcConflictRes = await handleClaimAccount(makeReq("source-jwt"), {
    verifyToken: async (jwt) =>
      jwt === "target-jwt"
        ? { id: targetId, is_anonymous: false }
        : { id: sourceId, is_anonymous: true },
    getProfile: async () => emptyProfile(sourceId),
    getDeviceIdentity: async () => ({
      public_key_b64: derived.public_key_b64,
      user_id: sourceId,
      anonymous_id: derived.anonymous_id,
      public_key_fingerprint: derived.public_key_fingerprint,
      display_handle: derived.display_handle,
      is_primary: true,
      revoked_at: null,
      server_rev: 1,
    }),
    callClaimAccountMerge: async () => {
      throw new RestError(400, "idempotency_key_conflict", "conflict");
    },
    signOutUserGlobal: async () => {},
    now: () => FIXED_NOW,
  });
  assertEq(rpcConflictRes.status, 409, "rpc conflict status");
  assertEq(
    (await rpcConflictRes.json()).error.code,
    "idempotency_key_conflict",
    "rpc conflict code",
  );

  // Invalid source_token -> 401 invalid_token
  const invalidSrcTokRes = await handleClaimAccount(makeReq("expired-jwt"), {
    verifyToken: async (jwt) =>
      jwt === "target-jwt" ? { id: targetId, is_anonymous: false } : null,
    getProfile: async () => emptyProfile(sourceId),
    getDeviceIdentity: async () => null,
    callClaimAccountMerge: async () => {
      throw new Error("must not call rpc");
    },
    signOutUserGlobal: async () => {},
    now: () => FIXED_NOW,
  });
  assertEq(invalidSrcTokRes.status, 401, "invalid src token status");
  assertEq(
    (await invalidSrcTokRes.json()).error.code,
    "invalid_token",
    "invalid src token code",
  );

  // Source merged into a different user -> 409 account_merged
  const mergedOtherRes = await handleClaimAccount(makeReq("source-jwt"), {
    verifyToken: async (jwt) =>
      jwt === "target-jwt"
        ? { id: targetId, is_anonymous: false }
        : { id: sourceId, is_anonymous: true },
    getProfile: async () => ({
      ...emptyProfile(sourceId),
      merged_into_user_id: thirdId,
    }),
    getDeviceIdentity: async () => {
      throw new Error("must not check device for merged source");
    },
    callClaimAccountMerge: async () => {
      throw new Error("must not call rpc");
    },
    signOutUserGlobal: async () => {},
    now: () => FIXED_NOW,
  });
  assertEq(mergedOtherRes.status, 409, "merged other status");
  assertEq(
    (await mergedOtherRes.json()).error.code,
    "account_merged",
    "merged other code",
  );

  // Revoked source device -> 403 device_key_not_bound
  const revokedSrcRes = await handleClaimAccount(makeReq("source-jwt"), {
    verifyToken: async (jwt) =>
      jwt === "target-jwt"
        ? { id: targetId, is_anonymous: false }
        : { id: sourceId, is_anonymous: true },
    getProfile: async () => emptyProfile(sourceId),
    getDeviceIdentity: async () => ({
      public_key_b64: derived.public_key_b64,
      user_id: sourceId,
      anonymous_id: derived.anonymous_id,
      public_key_fingerprint: derived.public_key_fingerprint,
      display_handle: derived.display_handle,
      is_primary: true,
      revoked_at: "2026-12-26T00:00:00.000Z",
      server_rev: 2,
    }),
    callClaimAccountMerge: async () => {
      throw new Error("must not call rpc");
    },
    signOutUserGlobal: async () => {},
    now: () => FIXED_NOW,
  });
  assertEq(revokedSrcRes.status, 403, "revoked src status");
  assertEq(
    (await revokedSrcRes.json()).error.code,
    "device_key_not_bound",
    "revoked src code",
  );
});

Deno.test("claim-account: already-merged source into same target returns already_claimed", async () => {
  const { privateKey, derived } = await generateKeypair();
  const targetId = "22222222-2222-4222-8222-222222222222";
  const sourceId = "11111111-1111-4111-8111-111111111111";
  const idemKey = "66666666-6666-4666-8666-666666666666";
  let signOutCalled = false;

  const signed = await signPayload(privateKey, derived.public_key_b64, {
    idempotency_key: idemKey,
    issued_at: FIXED_NOW.toISOString(),
    nonce: "nonce-4",
    public_key_b64: derived.public_key_b64,
    purpose: "claim_account",
    source_user_id: sourceId,
    target_user_id: targetId,
  });

  const res = await handleClaimAccount(
    makePost(
      "claim-account",
      {
        idempotency_key: idemKey,
        source_user_id: sourceId,
        source_token: "source-jwt",
        signed,
      },
      "target-jwt",
    ),
    {
      verifyToken: async (jwt) =>
        jwt === "target-jwt"
          ? { id: targetId, is_anonymous: false }
          : { id: sourceId, is_anonymous: true },
      getProfile: async () => ({
        ...emptyProfile(sourceId),
        merged_into_user_id: targetId,
      }),
      getDeviceIdentity: async () => {
        throw new Error("should not check source binding once merged to target");
      },
      callClaimAccountMerge: async () => ({
        status: "already_claimed",
        target_user_id: targetId,
        primary_handle: derived.display_handle,
        merged_counts: {
          habits: 1,
          habit_pause_periods: 0,
          check_ins: 1,
          shield_usages: 0,
          badge_unlocks: 0,
        },
        server_rev: 10,
      }),
      signOutUserGlobal: async () => {
        signOutCalled = true;
      },
      now: () => FIXED_NOW,
    },
  );

  assertEq(res.status, 200, "status");
  assertEq((await res.json()).status, "already_claimed", "already_claimed");
  assertEq(signOutCalled, false, "no signout on replay");
});

// ---------------------------------------------------------------------------
// delete-cloud-account
// ---------------------------------------------------------------------------

Deno.test("delete-cloud-account: confirmation and scope validation", async () => {
  const userId = "11111111-1111-4111-8111-111111111111";
  const deps = {
    verifyToken: async () => ({ id: userId, is_anonymous: false }),
    deleteUserSyncRows: async () => {
      throw new Error("must not mutate");
    },
    deleteUserGroupRows: async () => {
      throw new Error("must not mutate");
    },
    deleteUserPulseRows: async () => {
      throw new Error("must not mutate");
    },
    revokeUserDeviceIdentities: async () => {
      throw new Error("must not mutate");
    },
    updateProfilePrimary: async () => {
      throw new Error("must not mutate");
    },
    deleteAuthUser: async () => {
      throw new Error("must not mutate");
    },
    now: () => FIXED_NOW,
  };

  for (
    const body of [
      { scope: "cloud_copy" },
      { scope: "cloud_copy", confirm: false },
      { scope: "cloud_copy", confirm: "true" },
    ]
  ) {
    const res = await handleDeleteCloudAccount(
      makePost("delete-cloud-account", body, "user-jwt"),
      deps,
    );
    assertEq(res.status, 400, "confirm status");
    assertEq(
      (await res.json()).error.code,
      "confirmation_required",
      "confirm code",
    );
  }

  const badScope = await handleDeleteCloudAccount(
    makePost("delete-cloud-account", { scope: "all", confirm: true }, "user-jwt"),
    deps,
  );
  assertEq(badScope.status, 400, "badScope status");
  assertEq((await badScope.json()).error.code, "invalid_scope", "badScope code");
});

Deno.test("delete-cloud-account: anonymous vs claimed cloud_copy and account scopes", async () => {
  const userId = "11111111-1111-4111-8111-111111111111";

  const runCase = async (
    isAnonymous: boolean,
    scope: "cloud_copy" | "account",
  ) => {
    const calls: string[] = [];
    const res = await handleDeleteCloudAccount(
      makePost("delete-cloud-account", { scope, confirm: true }, "user-jwt"),
      {
        verifyToken: async () => ({ id: userId, is_anonymous: isAnonymous }),
        deleteUserSyncRows: async (uid) => {
          calls.push(`deleteRows:${uid}`);
        },
        deleteUserGroupRows: async (uid) => {
          calls.push(`deleteGroupRows:${uid}`);
        },
        deleteUserPulseRows: async (uid) => {
          calls.push(`deletePulseRows:${uid}`);
        },
        revokeUserDeviceIdentities: async (uid) => {
          calls.push(`revoke:${uid}`);
        },
        updateProfilePrimary: async (uid, patch) => {
          assertEq(patch.visibility_tier, "anonymous", "reset tier");
          assertEq(patch.primary_device_key, null, "reset primary");
          calls.push(`resetProfile:${uid}`);
        },
        deleteAuthUser: async (uid) => {
          calls.push(`deleteAuth:${uid}`);
        },
        now: () => FIXED_NOW,
      },
    );
    assertEq(res.status, 200, "status");
    assertEq(calls[0], `deleteGroupRows:${userId}`, "groups deleted first");
    const json = await res.json();
    assertEq(json.deleted, true, "deleted");
    return calls;
  };

  const anonCloudCopy = await runCase(true, "cloud_copy");
  assertEq(
    anonCloudCopy.includes(`deletePulseRows:${userId}`),
    true,
    "anon cloud_copy deletes pulse rows",
  );
  assertEq(anonCloudCopy.includes(`deleteAuth:${userId}`), true, "anon deletes auth");

  const claimedCloudCopy = await runCase(false, "cloud_copy");
  assertEq(
    claimedCloudCopy.includes(`deletePulseRows:${userId}`),
    true,
    "claimed cloud_copy deletes pulse rows",
  );
  assertEq(
    claimedCloudCopy.includes(`deleteAuth:${userId}`),
    false,
    "claimed cloud_copy keeps auth",
  );

  const claimedAccount = await runCase(false, "account");
  assertEq(
    claimedAccount.includes(`deletePulseRows:${userId}`),
    true,
    "claimed account deletes pulse rows",
  );
  assertEq(
    claimedAccount.includes(`deleteAuth:${userId}`),
    true,
    "claimed account deletes auth",
  );
});

Deno.test("delete-cloud-account: row-deletion failures return 500 before auth deletion", async () => {
  const userId = "11111111-1111-4111-8111-111111111111";
  for (const failing of ["sync", "pulse", "group"] as const) {
    let authDeleted = false;
    const calls: string[] = [];
    const fail = async (name: string) => {
      calls.push(name);
      if (name === failing) throw new Error(`simulated ${name} failure`);
    };
    const res = await handleDeleteCloudAccount(
      makePost("delete-cloud-account", { scope: "account", confirm: true }, "user-jwt"),
      {
        verifyToken: async () => ({ id: userId, is_anonymous: false }),
        deleteUserGroupRows: async () => await fail("group"),
        deleteUserSyncRows: async () => await fail("sync"),
        deleteUserPulseRows: async () => await fail("pulse"),
        revokeUserDeviceIdentities: async () => {
          calls.push("revoke");
        },
        updateProfilePrimary: async () => {
          calls.push("profile");
        },
        deleteAuthUser: async () => {
          authDeleted = true;
        },
        now: () => FIXED_NOW,
      },
    );
    assertEq(res.status, 500, `${failing} status`);
    assertEq((await res.json()).error.code, "internal_error", `${failing} code`);
    assertEq(authDeleted, false, `${failing} must not delete auth user`);
  }
});

Deno.test("createSupabaseServiceClient.deleteUserGroupRows invokes service RPC", async () => {
  const userId = "11111111-1111-4111-8111-111111111111";
  let method = "";
  let url = "";
  let body = "";
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async (input, init) => {
    method = init?.method ?? "GET";
    url = String(input);
    body = String(init?.body ?? "");
    return new Response(null, { status: 204 });
  };
  try {
    const client = createSupabaseServiceClient({
      supabaseUrl: "https://example.supabase.co",
      serviceRoleKey: "service-role-key",
    });
    await client.deleteUserGroupRows(userId);
  } finally {
    globalThis.fetch = originalFetch;
  }
  assertEq(method, "POST", "RPC method");
  assertEq(url, "https://example.supabase.co/rest/v1/rpc/delete_user_group_rows", "RPC URL");
  assertEq(body, JSON.stringify({ p_user_id: userId }), "RPC body");
});

Deno.test("createSupabaseServiceClient.deleteUserGroupRows propagates non-2xx", async () => {
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async () =>
    new Response(JSON.stringify({ message: "database_failure" }), {
      status: 500,
      headers: { "content-type": "application/json" },
    });
  try {
    const client = createSupabaseServiceClient({
      supabaseUrl: "https://example.supabase.co",
      serviceRoleKey: "service-role-key",
    });
    let propagated = false;
    try {
      await client.deleteUserGroupRows("11111111-1111-4111-8111-111111111111");
    } catch (err) {
      propagated = err instanceof RestError && err.status === 500 &&
        err.code === "database_failure";
    }
    assertEq(propagated, true, "non-2xx RestError propagated");
  } finally {
    globalThis.fetch = originalFetch;
  }
});

Deno.test("createSupabaseServiceClient.deleteUserPulseRows deletes all pulse tables cleanly", async () => {
  const userId = "11111111-1111-4111-8111-111111111111";
  const requests: Array<{ method: string; url: string }> = [];
  const originalFetch = globalThis.fetch;

  globalThis.fetch = async (input, init) => {
    requests.push({
      method: init?.method ?? "GET",
      url: String(input),
    });
    return new Response(null, { status: 204 });
  };

  try {
    const client = createSupabaseServiceClient({
      supabaseUrl: "https://example.supabase.co",
      serviceRoleKey: "service-role-key",
    });
    await client.deleteUserPulseRows(userId);
  } finally {
    globalThis.fetch = originalFetch;
  }

  assertEq(requests.length, 5, "delete count");
  assertEq(
    requests[0].method === "DELETE" &&
      requests[0].url ===
        `https://example.supabase.co/rest/v1/pulse_events?user_id=eq.${userId}`,
    true,
    "pulse_events delete",
  );
  assertEq(
    requests[1].method === "DELETE" &&
      requests[1].url ===
        `https://example.supabase.co/rest/v1/pulse_writings?author_id=eq.${userId}`,
    true,
    "pulse_writings delete by author_id (cascades pulse_classifications)",
  );
  assertEq(
    requests[2].method === "DELETE" &&
      requests[2].url ===
        `https://example.supabase.co/rest/v1/pulse_key_envelopes?user_id=eq.${userId}`,
    true,
    "pulse_key_envelopes delete",
  );
  assertEq(
    requests[3].method === "DELETE" &&
      requests[3].url ===
        `https://example.supabase.co/rest/v1/pulse_rate_limits?user_id=eq.${userId}`,
    true,
    "pulse_rate_limits delete",
  );
  assertEq(
    requests[4].method === "DELETE" &&
      requests[4].url ===
        `https://example.supabase.co/rest/v1/pulse_activity_days?user_id=eq.${userId}`,
    true,
    "pulse_activity_days delete (server date log only)",
  );
});
