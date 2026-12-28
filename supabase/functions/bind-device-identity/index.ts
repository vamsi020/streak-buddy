/**
 * Edge Function: `POST /functions/v1/bind-device-identity`
 *
 * Cryptographically binds a device's Ed25519 public key to the authenticated
 * caller's Supabase user profile. Idempotent for the same user (reactivates
 * revoked bindings). Sets profile primary identity fields only when the
 * profile has no primary device yet.
 */

import {
  createSupabaseServiceClient,
  createSupabaseTokenVerifier,
  type DeviceIdentityRow,
  type ProfileRow,
  readSupabaseEnvConfig,
  requireAuthUser,
  type TokenVerifier,
} from "../_shared/auth.ts";
import { isPlainObject } from "../_shared/canonical.ts";
import { derivePublicIdentity } from "../_shared/handle.ts";
import {
  errorResponse,
  jsonResponse,
  logSafeEvent,
  readJsonBody,
  requirePostMethod,
} from "../_shared/http.ts";
import { validateSignedPayload } from "../_shared/signed_payload.ts";

export interface BindDeviceDeps {
  verifyToken: TokenVerifier;
  getProfile: (userId: string) => Promise<ProfileRow | null>;
  getDeviceIdentity: (publicKeyB64: string) => Promise<DeviceIdentityRow | null>;
  insertDeviceIdentity: (input: {
    public_key_b64: string;
    user_id: string;
    anonymous_id: string;
    public_key_fingerprint: string;
    display_handle: string;
    is_primary: boolean;
    now_iso: string;
  }) => Promise<DeviceIdentityRow>;
  updateDeviceIdentity: (
    publicKeyB64: string,
    patch: {
      is_primary?: boolean;
      revoked_at?: string | null;
      updated_at: string;
    },
  ) => Promise<DeviceIdentityRow>;
  updateProfilePrimary: (
    userId: string,
    patch: {
      primary_device_key: string;
      display_handle: string;
      anonymous_id: string;
      public_key_fingerprint: string;
      updated_at: string;
    },
  ) => Promise<ProfileRow>;
  now?: () => Date;
}

export async function handleBindDeviceIdentity(
  req: Request,
  deps: BindDeviceDeps,
): Promise<Response> {
  const methodError = requirePostMethod(req);
  if (methodError) {
    return methodError;
  }

  const requestId = req.headers.get("x-request-id") ?? crypto.randomUUID();
  const auth = await requireAuthUser(req, deps.verifyToken);
  if (!auth.ok) {
    logSafeEvent("warn", "bind_device_auth_failed", {
      requestId,
      status: auth.response.status,
    });
    return auth.response;
  }

  const bodyResult = await readJsonBody(req);
  if (!bodyResult.ok) {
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
  const signedResult = await validateSignedPayload(bodyResult.value.signed, {
    expectedPurpose: "bind_device",
    nowMs: nowDate.getTime(),
  });
  if (!signedResult.ok) {
    logSafeEvent("warn", "bind_device_signature_rejected", {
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

  const { payload, envelope, publicKeyBytes } = signedResult;
  if (payload.user_id !== auth.user.id) {
    return errorResponse(
      400,
      "invalid_payload",
      "Signed payload user_id does not match authenticated user.",
    );
  }

  const claimedAnonId = payload.anonymous_id;
  const claimedFingerprint = payload.public_key_fingerprint;
  const claimedHandle = payload.display_handle;
  if (
    typeof claimedAnonId !== "string" ||
    typeof claimedFingerprint !== "string" ||
    typeof claimedHandle !== "string"
  ) {
    return errorResponse(
      400,
      "invalid_payload",
      "Signed payload is missing required identity fields.",
    );
  }

  const derived = await derivePublicIdentity(publicKeyBytes);
  if (
    derived.anonymous_id !== claimedAnonId ||
    derived.public_key_fingerprint !== claimedFingerprint ||
    derived.display_handle !== claimedHandle
  ) {
    return errorResponse(
      400,
      "identity_derivation_mismatch",
      "Derived identity identifiers do not match the public key.",
    );
  }

  try {
    let profile = await deps.getProfile(auth.user.id);
    if (!profile) {
      return errorResponse(
        400,
        "invalid_payload",
        "User profile does not exist.",
      );
    }
    if (profile.merged_into_user_id !== null) {
      return errorResponse(
        409,
        "account_merged",
        "This account has already been merged.",
      );
    }

    const existing = await deps.getDeviceIdentity(derived.public_key_b64);
    if (
      existing &&
      existing.user_id !== auth.user.id &&
      existing.revoked_at === null
    ) {
      return errorResponse(
        409,
        "device_key_already_bound",
        "This device key is already bound to another account.",
      );
    }

    if (existing && existing.user_id !== auth.user.id) {
      return errorResponse(
        409,
        "device_key_already_bound",
        "This device key was previously bound to another account.",
      );
    }

    const nowIso = nowDate.toISOString();
    const shouldBecomePrimary = profile.primary_device_key === null;

    let device: DeviceIdentityRow;
    if (!existing) {
      device = await deps.insertDeviceIdentity({
        public_key_b64: derived.public_key_b64,
        user_id: auth.user.id,
        anonymous_id: derived.anonymous_id,
        public_key_fingerprint: derived.public_key_fingerprint,
        display_handle: derived.display_handle,
        is_primary: shouldBecomePrimary,
        now_iso: nowIso,
      });
    } else if (
      existing.revoked_at !== null ||
      (shouldBecomePrimary && !existing.is_primary)
    ) {
      device = await deps.updateDeviceIdentity(derived.public_key_b64, {
        revoked_at: null,
        is_primary: shouldBecomePrimary ? true : existing.is_primary,
        updated_at: nowIso,
      });
    } else {
      device = existing;
    }

    if (shouldBecomePrimary) {
      profile = await deps.updateProfilePrimary(auth.user.id, {
        primary_device_key: derived.public_key_b64,
        display_handle: derived.display_handle,
        anonymous_id: derived.anonymous_id,
        public_key_fingerprint: derived.public_key_fingerprint,
        updated_at: nowIso,
      });
    }

    const serverRev = Math.max(device.server_rev, profile.server_rev);
    logSafeEvent("info", "bind_device_ok", { requestId, status: 200 });
    return jsonResponse(200, {
      user_id: auth.user.id,
      device: {
        public_key_b64: device.public_key_b64,
        anonymous_id: device.anonymous_id,
        public_key_fingerprint: device.public_key_fingerprint,
        display_handle: device.display_handle,
        is_primary: device.is_primary,
      },
      profile: {
        user_id: profile.user_id,
        visibility_tier: profile.visibility_tier,
        display_handle: profile.display_handle,
        anonymous_id: profile.anonymous_id,
        public_key_fingerprint: profile.public_key_fingerprint,
      },
      server_rev: serverRev,
    });
  } catch {
    logSafeEvent("error", "bind_device_internal_error", {
      requestId,
      status: 500,
      code: "internal_error",
    });
    return errorResponse(500, "internal_error", "Unable to bind device key.");
  }
}

if (import.meta.main) {
  const env = readSupabaseEnvConfig();
  const verifyToken = createSupabaseTokenVerifier(env);
  const client = createSupabaseServiceClient(env);

  Deno.serve((req) =>
    handleBindDeviceIdentity(req, {
      verifyToken,
      getProfile: client.getProfile,
      getDeviceIdentity: client.getDeviceIdentity,
      insertDeviceIdentity: client.insertDeviceIdentity,
      updateDeviceIdentity: client.updateDeviceIdentity,
      updateProfilePrimary: client.updateProfilePrimary,
    })
  );
}
