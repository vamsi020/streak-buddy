/**
 * Edge Function: `POST /functions/v1/claim-account`
 *
 * Verifies the target JWT, optional source JWT ownership proof, and device
 * Ed25519 signature over the canonical claim payload, then atomically invokes
 * the service-role `claim_account_merge` Postgres RPC.
 *
 * After commit, best-effort calls global sign-out for the source session when
 * `source_user_id` is non-null and `status === "claimed"`.
 */

import {
  createSupabaseServiceClient,
  createSupabaseTokenVerifier,
  type DeviceIdentityRow,
  type ProfileRow,
  readSupabaseEnvConfig,
  requireAuthUser,
  RestError,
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

const MAX_IDEMPOTENCY_KEY_LENGTH = 128;

export interface ClaimAccountDeps {
  verifyToken: TokenVerifier;
  getProfile: (userId: string) => Promise<ProfileRow | null>;
  getDeviceIdentity: (publicKeyB64: string) => Promise<DeviceIdentityRow | null>;
  callClaimAccountMerge: (args: {
    p_idempotency_key: string;
    p_source_user_id: string | null;
    p_target_user_id: string;
    p_device_public_key: string;
    p_anonymous_id: string | null;
    p_public_key_fingerprint: string | null;
    p_display_handle: string | null;
  }) => Promise<Record<string, unknown>>;
  signOutUserGlobal: (sourceToken: string) => Promise<void>;
  now?: () => Date;
}

function mapClaimRpcError(err: unknown): { code: string; response: Response } {
  if (err instanceof RestError) {
    switch (err.code) {
      case "idempotency_key_conflict":
        return {
          code: "idempotency_key_conflict",
          response: errorResponse(
            409,
            "idempotency_key_conflict",
            "Idempotency key was already used for a different claim.",
          ),
        };
      case "device_key_already_bound":
        return {
          code: "device_key_already_bound",
          response: errorResponse(
            409,
            "device_key_already_bound",
            "This device key is already bound to another account.",
          ),
        };
      case "device_key_not_bound":
        return {
          code: "device_key_not_bound",
          response: errorResponse(
            403,
            "device_key_not_bound",
            "This device key is not actively bound to the source account.",
          ),
        };
      case "account_merged":
        return {
          code: "account_merged",
          response: errorResponse(
            409,
            "account_merged",
            "Account has already been merged into a different user.",
          ),
        };
      case "invalid_payload":
        return {
          code: "invalid_payload",
          response: errorResponse(
            400,
            "invalid_payload",
            "Claim request payload is invalid.",
          ),
        };
      default:
        break;
    }
  }
  return {
    code: "internal_error",
    response: errorResponse(
      500,
      "internal_error",
      "Unable to complete account claim.",
    ),
  };
}

export async function handleClaimAccount(
  req: Request,
  deps: ClaimAccountDeps,
): Promise<Response> {
  const methodError = requirePostMethod(req);
  if (methodError) {
    return methodError;
  }

  const requestId = req.headers.get("x-request-id") ?? crypto.randomUUID();
  const auth = await requireAuthUser(req, deps.verifyToken);
  if (!auth.ok) {
    logSafeEvent("warn", "claim_account_auth_failed", {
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

  const body = bodyResult.value;
  const idempotencyKey = body.idempotency_key;
  if (
    typeof idempotencyKey !== "string" ||
    idempotencyKey.trim().length === 0 ||
    idempotencyKey.length > MAX_IDEMPOTENCY_KEY_LENGTH
  ) {
    return errorResponse(
      400,
      "invalid_payload",
      "A valid idempotency_key is required.",
    );
  }

  const rawSourceUserId = body.source_user_id;
  if (
    rawSourceUserId !== undefined &&
    rawSourceUserId !== null &&
    (typeof rawSourceUserId !== "string" ||
      rawSourceUserId.trim().length === 0)
  ) {
    return errorResponse(
      400,
      "invalid_payload",
      "source_user_id must be a non-empty string or null.",
    );
  }
  const sourceUserId: string | null = rawSourceUserId ?? null;

  const rawSourceToken = body.source_token;
  if (
    rawSourceToken !== undefined &&
    rawSourceToken !== null &&
    typeof rawSourceToken !== "string"
  ) {
    return errorResponse(
      400,
      "invalid_payload",
      "source_token must be a string or null.",
    );
  }
  const sourceToken: string | null = rawSourceToken ?? null;

  const nowDate = (deps.now ?? (() => new Date()))();
  const signedResult = await validateSignedPayload(body.signed, {
    expectedPurpose: "claim_account",
    nowMs: nowDate.getTime(),
  });
  if (!signedResult.ok) {
    logSafeEvent("warn", "claim_account_signature_rejected", {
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

  const { payload, publicKeyBytes } = signedResult;
  if (payload.target_user_id !== auth.user.id) {
    return errorResponse(
      400,
      "invalid_payload",
      "Signed payload target_user_id does not match authenticated user.",
    );
  }
  if (payload.idempotency_key !== idempotencyKey) {
    return errorResponse(
      400,
      "invalid_payload",
      "Signed payload idempotency_key does not match request.",
    );
  }
  const payloadSourceUserId = payload.source_user_id ?? null;
  if (payloadSourceUserId !== sourceUserId) {
    return errorResponse(
      400,
      "invalid_payload",
      "Signed payload source_user_id does not match request.",
    );
  }
  if (sourceUserId !== null && sourceUserId === auth.user.id) {
    return errorResponse(
      400,
      "invalid_payload",
      "source_user_id must differ from target user.",
    );
  }

  try {
    const derived = await derivePublicIdentity(publicKeyBytes);
    let derivedAnonId: string | null = null;
    let derivedFingerprint: string | null = null;
    let derivedHandle: string | null = null;

    if (sourceUserId !== null) {
      const sourceProfile = await deps.getProfile(sourceUserId);
      if (!sourceProfile) {
        return errorResponse(
          400,
          "invalid_payload",
          "Source profile does not exist.",
        );
      }

      if (
        sourceProfile.merged_into_user_id !== null &&
        sourceProfile.merged_into_user_id !== auth.user.id
      ) {
        return errorResponse(
          409,
          "account_merged",
          "Source account was already merged into a different user.",
        );
      }

      const alreadyMergedIntoTarget =
        sourceProfile.merged_into_user_id === auth.user.id;

      if (alreadyMergedIntoTarget) {
        // Idempotent retry after a lost response: the source user's sessions
        // were already globally revoked by the first commit, so a fresh
        // source_token may no longer be valid. The target JWT + valid Ed25519
        // signature above prove authorization; `claim_account_merge` verifies
        // the idempotency ledger still returns the stored `already_claimed`
        // result (and rejects mismatched keys with idempotency_key_conflict).
      } else {
        if (!sourceToken || sourceToken.trim().length === 0) {
          return errorResponse(
            403,
            "source_proof_invalid",
            "source_token is required when source_user_id is provided.",
          );
        }

        let sourceUser = null;
        try {
          sourceUser = await deps.verifyToken(sourceToken);
        } catch {
          sourceUser = null;
        }
        if (!sourceUser) {
          return errorResponse(
            401,
            "invalid_token",
            "source_token is invalid or expired.",
          );
        }
        if (sourceUser.id !== sourceUserId) {
          return errorResponse(
            403,
            "source_proof_invalid",
            "source_token subject does not match source_user_id.",
          );
        }

        // Enforce active binding ownership before the first merge.
        const device = await deps.getDeviceIdentity(derived.public_key_b64);
        if (!device || device.revoked_at !== null) {
          return errorResponse(
            403,
            "device_key_not_bound",
            "Device key is not actively bound to the source account.",
          );
        }
        if (device.user_id !== sourceUserId) {
          return errorResponse(
            409,
            "device_key_already_bound",
            "Device key is actively bound to a different account.",
          );
        }
      }
    } else {
      // Local-only claim: derive identity metadata server-side for atomic RPC bind.
      derivedAnonId = derived.anonymous_id;
      derivedFingerprint = derived.public_key_fingerprint;
      derivedHandle = derived.display_handle;

      const device = await deps.getDeviceIdentity(derived.public_key_b64);
      if (
        device &&
        device.user_id !== auth.user.id &&
        device.revoked_at === null
      ) {
        return errorResponse(
          409,
          "device_key_already_bound",
          "Device key is already bound to another account.",
        );
      }
    }

    const result = await deps.callClaimAccountMerge({
      p_idempotency_key: idempotencyKey,
      p_source_user_id: sourceUserId,
      p_target_user_id: auth.user.id,
      p_device_public_key: derived.public_key_b64,
      p_anonymous_id: derivedAnonId,
      p_public_key_fingerprint: derivedFingerprint,
      p_display_handle: derivedHandle,
    });

    if (
      sourceUserId !== null &&
      sourceToken !== null &&
      result.status === "claimed"
    ) {
      // Best-effort global sign-out after commit; never fail claim response.
      try {
        await deps.signOutUserGlobal(sourceToken);
      } catch {
        logSafeEvent("warn", "claim_account_source_signout_failed", {
          requestId,
        });
      }
    }

    logSafeEvent("info", "claim_account_ok", { requestId, status: 200 });
    return jsonResponse(200, result);
  } catch (err) {
    const mapped = mapClaimRpcError(err);
    logSafeEvent(
      mapped.response.status >= 500 ? "error" : "warn",
      "claim_account_err",
      {
        requestId,
        status: mapped.response.status,
        code: mapped.code,
      },
    );
    return mapped.response;
  }
}

if (import.meta.main) {
  const env = readSupabaseEnvConfig();
  const verifyToken = createSupabaseTokenVerifier(env);
  const client = createSupabaseServiceClient(env);

  Deno.serve((req) =>
    handleClaimAccount(req, {
      verifyToken,
      getProfile: client.getProfile,
      getDeviceIdentity: client.getDeviceIdentity,
      callClaimAccountMerge: client.callClaimAccountMerge,
      signOutUserGlobal: client.signOutUserGlobal,
    })
  );
}
