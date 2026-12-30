/**
 * Edge Function: `POST /functions/v1/delete-cloud-account`
 *
 * Confirmed destructive cloud deletion control for the authenticated caller:
 *   - `scope: "cloud_copy"`: leaves every habit group (transferring or deleting
 *     ownership as needed), deletes caller's remote sync rows across all five
 *     tables and all pulse tables (`pulse_events`, `pulse_writings` cascading
 *     `pulse_classifications`, `pulse_key_envelopes`, `pulse_rate_limits`,
 *     `pulse_activity_days` date-only reflection activity log),
 *     revokes caller's device_identities, resets profile primary fields and
 *     visibility_tier to `'anonymous'`. If the caller is an anonymous Supabase
 *     user (`is_anonymous === true`), also deletes the Auth user.
 *   - `scope: "account"`: performs the same remote deletion and deletes the
 *     Supabase Auth user via admin API (cascading profile).
 *
 * Requires literal `confirm === true`. Never touches local device data.
 */

import {
  createSupabaseServiceClient,
  createSupabaseTokenVerifier,
  readSupabaseEnvConfig,
  requireAuthUser,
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

export interface DeleteCloudAccountDeps {
  verifyToken: TokenVerifier;
  deleteUserSyncRows: (userId: string) => Promise<void>;
  deleteUserGroupRows: (userId: string) => Promise<void>;
  deleteUserPulseRows: (userId: string) => Promise<void>;
  revokeUserDeviceIdentities: (userId: string, nowIso: string) => Promise<void>;
  updateProfilePrimary: (
    userId: string,
    patch: {
      primary_device_key: null;
      display_handle: null;
      anonymous_id: null;
      public_key_fingerprint: null;
      visibility_tier: "anonymous";
      updated_at: string;
    },
  ) => Promise<unknown>;
  deleteAuthUser: (userId: string) => Promise<void>;
  now?: () => Date;
}

export async function handleDeleteCloudAccount(
  req: Request,
  deps: DeleteCloudAccountDeps,
): Promise<Response> {
  const methodError = requirePostMethod(req);
  if (methodError) {
    return methodError;
  }

  const requestId = req.headers.get("x-request-id") ?? crypto.randomUUID();
  const auth = await requireAuthUser(req, deps.verifyToken);
  if (!auth.ok) {
    logSafeEvent("warn", "delete_cloud_auth_failed", {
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

  const { scope, confirm } = bodyResult.value;
  if (scope !== "cloud_copy" && scope !== "account") {
    return errorResponse(
      400,
      "invalid_scope",
      "scope must be either 'cloud_copy' or 'account'.",
    );
  }
  if (confirm !== true) {
    return errorResponse(
      400,
      "confirmation_required",
      "confirm must be literally true to proceed.",
    );
  }

  try {
    const nowIso = (deps.now ?? (() => new Date()))().toISOString();
    const userId = auth.user.id;

    await deps.deleteUserGroupRows(userId);
    await deps.deleteUserSyncRows(userId);
    await deps.deleteUserPulseRows(userId);
    await deps.revokeUserDeviceIdentities(userId, nowIso);
    await deps.updateProfilePrimary(userId, {
      primary_device_key: null,
      display_handle: null,
      anonymous_id: null,
      public_key_fingerprint: null,
      visibility_tier: "anonymous",
      updated_at: nowIso,
    });

    if (scope === "account" || auth.user.is_anonymous) {
      await deps.deleteAuthUser(userId);
    }

    logSafeEvent("info", "delete_cloud_ok", { requestId, status: 200 });
    return jsonResponse(200, { deleted: true });
  } catch {
    logSafeEvent("error", "delete_cloud_internal_error", {
      requestId,
      status: 500,
      code: "internal_error",
    });
    return errorResponse(
      500,
      "internal_error",
      "Unable to delete cloud account data.",
    );
  }
}

if (import.meta.main) {
  const env = readSupabaseEnvConfig();
  const verifyToken = createSupabaseTokenVerifier(env);
  const client = createSupabaseServiceClient(env);

  Deno.serve((req) =>
    handleDeleteCloudAccount(req, {
      verifyToken,
      deleteUserSyncRows: client.deleteUserSyncRows,
      deleteUserGroupRows: client.deleteUserGroupRows,
      deleteUserPulseRows: client.deleteUserPulseRows,
      revokeUserDeviceIdentities: client.revokeUserDeviceIdentities,
      updateProfilePrimary: client.updateProfilePrimary,
      deleteAuthUser: client.deleteAuthUser,
    })
  );
}
