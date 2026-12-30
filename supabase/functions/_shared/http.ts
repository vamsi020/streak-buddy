/**
 * Safe HTTP response, request body parsing, CORS, and secret-free logging
 * helpers for Slice 2 Edge Functions.
 *
 * Security invariant: never log or echo Authorization headers, JWTs, emails,
 * signed payloads, public-key seeds, or service-role keys.
 */

export const MAX_REQUEST_BODY_BYTES = 64 * 1024;

const CORS_HEADERS: Record<string, string> = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers":
    "authorization, x-client-info, apikey, content-type",
  "access-control-allow-methods": "GET, POST, OPTIONS",
  "x-content-type-options": "nosniff",
  "referrer-policy": "no-referrer",
};

export function corsPreflightResponse(): Response {
  return new Response(null, { status: 204, headers: CORS_HEADERS });
}

export function jsonResponse(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS_HEADERS,
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
    },
  });
}

export function errorResponse(
  status: number,
  code: string,
  message: string,
): Response {
  return jsonResponse(status, {
    error: { code, message },
  });
}

export function requirePostMethod(req: Request): Response | null {
  if (req.method === "OPTIONS") {
    return corsPreflightResponse();
  }
  if (req.method !== "POST") {
    return errorResponse(405, "method_not_allowed", "Only POST is allowed.");
  }
  return null;
}

export function requireGetMethod(req: Request): Response | null {
  if (req.method === "OPTIONS") {
    return corsPreflightResponse();
  }
  if (req.method !== "GET") {
    return errorResponse(405, "method_not_allowed", "Only GET is allowed.");
  }
  return null;
}

export async function readJsonBody(
  req: Request,
  maxBytes: number = MAX_REQUEST_BODY_BYTES,
): Promise<{ ok: true; value: unknown } | { ok: false; response: Response }> {
  const contentLength = req.headers.get("content-length");
  if (contentLength !== null) {
    const declared = Number(contentLength);
    if (Number.isFinite(declared) && declared > maxBytes) {
      return {
        ok: false,
        response: errorResponse(
          400,
          "invalid_payload",
          "Request body exceeds the maximum allowed size.",
        ),
      };
    }
  }

  let bytes: Uint8Array;
  try {
    const buf = await req.arrayBuffer();
    bytes = new Uint8Array(buf);
  } catch {
    return {
      ok: false,
      response: errorResponse(
        400,
        "invalid_payload",
        "Unable to read request body.",
      ),
    };
  }

  if (bytes.byteLength === 0 || bytes.byteLength > maxBytes) {
    return {
      ok: false,
      response: errorResponse(
        400,
        "invalid_payload",
        bytes.byteLength === 0
          ? "Request body must not be empty."
          : "Request body exceeds the maximum allowed size.",
      ),
    };
  }

  let text: string;
  try {
    text = new TextDecoder("utf-8", { fatal: true }).decode(bytes);
  } catch {
    return {
      ok: false,
      response: errorResponse(
        400,
        "invalid_payload",
        "Request body must be valid UTF-8.",
      ),
    };
  }

  try {
    return { ok: true, value: JSON.parse(text) };
  } catch {
    return {
      ok: false,
      response: errorResponse(
        400,
        "invalid_payload",
        "Request body must be valid JSON.",
      ),
    };
  }
}

const REQUEST_ID_RE = /^[A-Za-z0-9._-]{1,64}$/;
const IPV4_SHAPED_RE = /^\d{1,3}(?:\.\d{1,3}){3}$/;

/**
 * Returns a safe structured request ID: accepts a client `x-request-id` only
 * when it matches a bounded opaque token pattern and is not IPv4-shaped,
 * otherwise generates a server UUID. Prevents IPs or unbounded junk headers
 * from reaching logs.
 */
export function resolveRequestId(req: Request): string {
  const raw = req.headers.get("x-request-id");
  if (
    raw !== null &&
    REQUEST_ID_RE.test(raw) &&
    !IPV4_SHAPED_RE.test(raw)
  ) {
    return raw;
  }
  return crypto.randomUUID();
}

export interface SafeLogMeta {
  code?: string;
  status?: number;
  requestId?: string;
}

/**
 * Emits a structured JSON log line containing only non-sensitive metadata
 * (event name, request ID, HTTP status, machine error code).
 */
export function logSafeEvent(
  level: "info" | "warn" | "error",
  event: string,
  meta: SafeLogMeta = {},
): void {
  const entry = JSON.stringify({
    level,
    event,
    ...(meta.requestId ? { request_id: meta.requestId } : {}),
    ...(meta.status !== undefined ? { status: meta.status } : {}),
    ...(meta.code ? { code: meta.code } : {}),
  });
  if (level === "error") {
    console.error(entry);
  } else if (level === "warn") {
    console.warn(entry);
  } else {
    console.log(entry);
  }
}
