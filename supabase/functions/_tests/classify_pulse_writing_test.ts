/**
 * Unit, contract, parity, and privacy-negative tests for
 * `classify-pulse-writing` Edge Function and its pure helper modules.
 */

import {
  createSupabaseServiceClient,
  type DeviceIdentityRow,
  type PulseTopicCatalogRow,
  type PulseWritingAuthRow,
  RestError,
} from "../_shared/auth.ts";
import { canonicalizeJson } from "../_shared/canonical.ts";
import { base64UrlNoPadEncode } from "../_shared/handle.ts";
import {
  classifyText,
  resolveCanonicalTopicId,
} from "../classify-pulse-writing/classifier.ts";
import {
  type ClassifyPulseWritingDeps,
  handleClassifyPulseWriting,
  isWeekKeyPlausible,
  MAX_BODY_CHARS,
  RATE_LIMIT_MAX_REQUESTS,
} from "../classify-pulse-writing/index.ts";
import { deriveRegionCode } from "../classify-pulse-writing/region.ts";
import {
  getHelplinesForRegion,
  runSafetyScreen,
} from "../classify-pulse-writing/safety.ts";

function assertEq<T>(actual: T, expected: T, label: string): void {
  if (actual !== expected) {
    throw new Error(
      `${label}: expected ${JSON.stringify(expected)}, got ${
        JSON.stringify(actual)
      }`,
    );
  }
}

function assert(condition: boolean, label: string): void {
  if (!condition) {
    throw new Error(`Assertion failed: ${label}`);
  }
}

const FIXED_NOW = new Date("2026-12-30T12:00:00.000Z");
const USER_ID = "11111111-1111-4111-8111-111111111111";
const OTHER_USER_ID = "22222222-2222-4222-8222-222222222222";
const WRITING_ID = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const RAW_TEST_IP = "203.0.113.42";

interface UpsertedClassification {
  writing_id: string;
  revision: number;
  topic_ids: string[];
  region_code: string;
  classified_at: string;
  deleted_flag: boolean;
}

const CATALOG_URL = new URL("../../../assets/pulse/catalog.json", import.meta.url);
const QUOTA_VECTORS_URL = new URL(
  "../../../test/fixtures/pulse_quota_vectors.json",
  import.meta.url,
);
const TAXONOMY_VECTORS_URL = new URL(
  "../../../test/fixtures/pulse_taxonomy_vectors.json",
  import.meta.url,
);

async function loadCatalogTopics(): Promise<PulseTopicCatalogRow[]> {
  const raw = JSON.parse(await Deno.readTextFile(CATALOG_URL));
  return raw.topics as PulseTopicCatalogRow[];
}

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
  return { privateKey: kp.privateKey, publicKeyB64 };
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

function makeSignedRequest(
  signed: {
    public_key_b64: string;
    signature_b64: string;
    payload_utf8: string;
  },
  options?: {
    token?: string | null;
    headers?: Record<string, string>;
  },
): Request {
  const headers: Record<string, string> = {
    "content-type": "application/json",
    "x-forwarded-for": RAW_TEST_IP,
    "cf-connecting-ip": RAW_TEST_IP,
    "x-real-ip": RAW_TEST_IP,
    ...(options?.headers ?? {}),
  };
  if (options?.token !== null) {
    headers.authorization = `Bearer ${options?.token ?? "valid-jwt"}`;
  }
  return new Request(
    "https://example.supabase.co/functions/v1/classify-pulse-writing",
    {
      method: "POST",
      headers,
      body: JSON.stringify({ signed }),
    },
  );
}

function basePayload(
  publicKeyB64: string,
  overrides?: Record<string, unknown>,
): Record<string, unknown> {
  return {
    body_text: "My morning exercise routine and running kept my habits consistent.",
    created_at: "2026-12-30T09:00:00Z",
    is_new: true,
    issued_at: FIXED_NOW.toISOString(),
    nonce: "nonce-pulse-1",
    public_key_b64: publicKeyB64,
    purpose: "pulse_classify",
    question_id: "q-sr-01",
    revision: 1,
    week_key: "2026-12-28",
    writing_id: WRITING_ID,
    ...(overrides ?? {}),
  };
}

function makeBoundDevice(
  publicKeyB64: string,
  overrides?: Partial<DeviceIdentityRow>,
): DeviceIdentityRow {
  return {
    public_key_b64: publicKeyB64,
    user_id: USER_ID,
    anonymous_id: "anon-test-id",
    public_key_fingerprint: "fp-test",
    display_handle: "quiet-comet-42",
    is_primary: true,
    revoked_at: null,
    server_rev: 1,
    ...(overrides ?? {}),
  };
}

function createMockDeps(options?: {
  device?: DeviceIdentityRow | null;
  writing?: PulseWritingAuthRow | null;
  topics?: PulseTopicCatalogRow[];
  userId?: string;
  rateLimitCounts?: Map<string, number>;
  upserts?: Map<string, UpsertedClassification>;
}): {
  deps: ClassifyPulseWritingDeps;
  upserts: Map<string, UpsertedClassification>;
  rateLimitCounts: Map<string, number>;
} {
  const upserts = options?.upserts ?? new Map<string, UpsertedClassification>();
  const rateLimitCounts = options?.rateLimitCounts ?? new Map<string, number>();
  const writing = options && "writing" in options
    ? options.writing ?? null
    : {
      id: WRITING_ID,
      author_id: options?.userId ?? USER_ID,
      revision: 1,
      question_id: "q-sr-01",
      deleted_at: null,
    };
  const topics = options?.topics ?? [];
  const hasExplicitDevice = options !== undefined && "device" in options;

  const deps: ClassifyPulseWritingDeps = {
    verifyToken: async (jwt) =>
      jwt === "valid-jwt"
        ? { id: options?.userId ?? USER_ID, is_anonymous: false }
        : null,
    getDeviceIdentity: async (publicKeyB64) =>
      hasExplicitDevice
        ? options!.device ?? null
        : makeBoundDevice(publicKeyB64, {
          user_id: options?.userId ?? USER_ID,
        }),
    getPulseWriting: async (id) =>
      writing && writing.id === id ? writing : null,
    listPulseTopics: async () => topics,
    upsertPulseClassification: async (input) => {
      upserts.set(`${input.writing_id}:${input.revision}`, { ...input });
    },
    incrementPulseRateLimit: async (userId, windowStartIso) => {
      const key = `${userId}:${windowStartIso}`;
      const next = (rateLimitCounts.get(key) ?? 0) + 1;
      rateLimitCounts.set(key, next);
      return next;
    },
    now: () => FIXED_NOW,
  };

  return { deps, upserts, rateLimitCounts };
}

async function captureConsole<T>(
  fn: () => Promise<T>,
): Promise<{ result: T; logs: string[] }> {
  const logs: string[] = [];
  const origLog = console.log;
  const origWarn = console.warn;
  const origError = console.error;
  const record = (...args: unknown[]) => {
    logs.push(args.map((a) => (typeof a === "string" ? a : JSON.stringify(a))).join(" "));
  };
  console.log = record;
  console.warn = record;
  console.error = record;
  try {
    const result = await fn();
    return { result, logs };
  } finally {
    console.log = origLog;
    console.warn = origWarn;
    console.error = origError;
  }
}

function assertNoLeak(
  haystack: string,
  secretBodyFragment: string,
  label: string,
): void {
  assert(
    !haystack.includes(secretBodyFragment),
    `${label} must not contain plaintext body fragment`,
  );
  assert(!haystack.includes(RAW_TEST_IP), `${label} must not contain raw IP`);
}

// ---------------------------------------------------------------------------
// 1. Happy path & idempotency
// ---------------------------------------------------------------------------

Deno.test("classify-pulse-writing: happy path returns 200 ok and upserts idempotently", async () => {
  const { privateKey, publicKeyB64 } = await generateKeypair();
  const topics = await loadCatalogTopics();
  const { deps, upserts } = createMockDeps({ topics });

  const secretBody =
    "My morning habit routine and journaling kept me grounded while managing anxiety and stress.";
  const signed = await signPayload(
    privateKey,
    publicKeyB64,
    basePayload(publicKeyB64, { body_text: secretBody }),
  );

  const { result: res1, logs: logs1 } = await captureConsole(() =>
    handleClassifyPulseWriting(
      makeSignedRequest(signed, {
        headers: { "cf-ipcountry": "IN", "cf-region-code": "MH" },
      }),
      deps,
    )
  );
  const body1Text = await res1.text();
  assertEq(res1.status, 200, "first status");
  const body1 = JSON.parse(body1Text);
  assertEq(body1.writing_id, WRITING_ID, "writing_id");
  assertEq(body1.revision, 1, "revision");
  assertEq(body1.safety_status, "ok", "safety_status");
  assertEq(body1.classified_at, FIXED_NOW.toISOString(), "classified_at");
  assert(Array.isArray(body1.topic_ids) && body1.topic_ids.length >= 1, "topic_ids non-empty");
  assert(body1.topic_ids.includes("habits-growth"), "classifies habits-growth");
  assert(body1.confidence > 0 && body1.confidence <= 1, "confidence range");
  assertEq(upserts.size, 1, "one classification row stored");
  const stored = upserts.get(`${WRITING_ID}:1`)!;
  assertEq(stored.region_code, "IN-MH", "coarse region code");
  assertEq(stored.deleted_flag, false, "deleted_flag false");

  // Privacy checks on first call
  assertNoLeak(body1Text, "morning habit routine", "response body");
  assertNoLeak(logs1.join("\n"), "morning habit routine", "logs");
  assertNoLeak(JSON.stringify([...upserts.values()]), "morning habit routine", "db upsert");

  // Re-submit same (writing_id, revision) -> idempotent overwrite, still 1 row
  const res2 = await handleClassifyPulseWriting(
    makeSignedRequest(signed, {
      headers: { "cf-ipcountry": "IN", "cf-region-code": "MH" },
    }),
    deps,
  );
  assertEq(res2.status, 200, "second idempotent status");
  assertEq(upserts.size, 1, "idempotent upsert keeps single row");
});

// ---------------------------------------------------------------------------
// 2. Auth & SignedPayload verification
// ---------------------------------------------------------------------------

Deno.test("classify-pulse-writing: rejects missing/invalid JWT and bad signed envelopes", async () => {
  const { privateKey, publicKeyB64 } = await generateKeypair();
  const { deps, upserts } = createMockDeps();
  const signed = await signPayload(privateKey, publicKeyB64, basePayload(publicKeyB64));

  // Missing JWT
  const noJwt = await handleClassifyPulseWriting(
    makeSignedRequest(signed, { token: null }),
    deps,
  );
  assertEq(noJwt.status, 401, "missing jwt");
  assertEq((await noJwt.json()).error.code, "token_missing", "token_missing code");

  // Invalid JWT
  const badJwt = await handleClassifyPulseWriting(
    makeSignedRequest(signed, { token: "expired-jwt" }),
    deps,
  );
  assertEq(badJwt.status, 401, "invalid jwt");
  assertEq((await badJwt.json()).error.code, "invalid_token", "invalid_token code");

  // Bad signature
  const tampered = { ...signed, payload_utf8: signed.payload_utf8.replace("nonce-pulse-1", "nonce-pulse-2") };
  const badSig = await handleClassifyPulseWriting(makeSignedRequest(tampered), deps);
  assertEq(badSig.status, 422, "bad sig status");
  assertEq((await badSig.json()).error.code, "signature_invalid", "signature_invalid");

  // Wrong purpose
  const wrongPurpose = await signPayload(
    privateKey,
    publicKeyB64,
    basePayload(publicKeyB64, { purpose: "bind_device" }),
  );
  const wrongPurposeRes = await handleClassifyPulseWriting(
    makeSignedRequest(wrongPurpose),
    deps,
  );
  assertEq(wrongPurposeRes.status, 400, "wrong purpose status");

  // Expired issued_at (> 10 min ago)
  const expired = await signPayload(
    privateKey,
    publicKeyB64,
    basePayload(publicKeyB64, { issued_at: "2026-12-30T11:45:00.000Z" }),
  );
  const expiredRes = await handleClassifyPulseWriting(
    makeSignedRequest(expired),
    deps,
  );
  assertEq(expiredRes.status, 422, "expired status");
  assertEq((await expiredRes.json()).error.code, "signature_expired", "signature_expired");

  // Non-canonical JSON (extra space)
  const nonCanonical = { ...signed, payload_utf8: signed.payload_utf8 + " " };
  const nonCanonicalRes = await handleClassifyPulseWriting(
    makeSignedRequest(nonCanonical),
    deps,
  );
  assertEq(nonCanonicalRes.status, 422, "noncanonical json status");
  assertEq((await nonCanonicalRes.json()).error.code, "noncanonical_payload", "noncanonical_payload");

  // Non-canonical base64url trailing bits on 43-char public key
  const rawPub = new Uint8Array(32);
  const nonCanonicalPub = base64UrlNoPadEncode(rawPub).slice(0, 42) + "B";
  const badB64Res = await handleClassifyPulseWriting(
    makeSignedRequest({ ...signed, public_key_b64: nonCanonicalPub }),
    deps,
  );
  assertEq(badB64Res.status, 400, "noncanonical base64url status");
  assertEq((await badB64Res.json()).error.code, "invalid_payload", "invalid_payload");

  assertEq(upserts.size, 0, "no classification rows written on auth failures");
});

// ---------------------------------------------------------------------------
// 3. week_key plausibility parity with test/fixtures/pulse_quota_vectors.json
// ---------------------------------------------------------------------------

Deno.test("classify-pulse-writing: week_key plausibility matches shared parity fixture", async () => {
  const fixture = JSON.parse(await Deno.readTextFile(QUOTA_VECTORS_URL));
  for (const c of fixture.plausibility_cases) {
    const actual = isWeekKeyPlausible(c.week_key, Date.parse(c.created_at_utc));
    assertEq(actual, c.expected_plausible, `plausibility case ${c.name}`);
  }

  // Also verify HTTP 422 invalid_week_key
  const { privateKey, publicKeyB64 } = await generateKeypair();
  const { deps, upserts } = createMockDeps();
  const signed = await signPayload(
    privateKey,
    publicKeyB64,
    basePayload(publicKeyB64, {
      week_key: "2026-12-29", // Tuesday
      created_at: "2026-12-29T12:00:00Z",
    }),
  );
  const res = await handleClassifyPulseWriting(makeSignedRequest(signed), deps);
  assertEq(res.status, 422, "tuesday week_key status");
  assertEq((await res.json()).error.code, "invalid_week_key", "invalid_week_key code");
  assertEq(upserts.size, 0, "no write on invalid_week_key");
});

// ---------------------------------------------------------------------------
// 4. Ownership, soft-deleted, and stale revision checks
// ---------------------------------------------------------------------------

Deno.test("classify-pulse-writing: returns 404 for missing, wrong author, or deleted writing", async () => {
  const { privateKey, publicKeyB64 } = await generateKeypair();
  const signed = await signPayload(privateKey, publicKeyB64, basePayload(publicKeyB64));

  // Missing
  const missing = createMockDeps({ writing: null });
  const r1 = await handleClassifyPulseWriting(makeSignedRequest(signed), missing.deps);
  assertEq(r1.status, 404, "missing writing");
  assertEq((await r1.json()).error.code, "writing_not_found", "writing_not_found missing");

  // Wrong author
  const wrongOwner = createMockDeps({
    writing: {
      id: WRITING_ID,
      author_id: OTHER_USER_ID,
      revision: 1,
      question_id: null,
      deleted_at: null,
    },
  });
  const r2 = await handleClassifyPulseWriting(makeSignedRequest(signed), wrongOwner.deps);
  assertEq(r2.status, 404, "wrong author writing");
  assertEq((await r2.json()).error.code, "writing_not_found", "writing_not_found wrong author");

  // Soft-deleted
  const deleted = createMockDeps({
    writing: {
      id: WRITING_ID,
      author_id: USER_ID,
      revision: 1,
      question_id: null,
      deleted_at: "2026-12-30T11:00:00Z",
    },
  });
  const r3 = await handleClassifyPulseWriting(makeSignedRequest(signed), deleted.deps);
  assertEq(r3.status, 404, "soft-deleted writing");
  assertEq((await r3.json()).error.code, "writing_not_found", "writing_not_found deleted");
});

Deno.test("classify-pulse-writing: returns 409 stale_revision when revisions differ", async () => {
  const { privateKey, publicKeyB64 } = await generateKeypair();
  const { deps, upserts } = createMockDeps({
    writing: {
      id: WRITING_ID,
      author_id: USER_ID,
      revision: 3,
      question_id: null,
      deleted_at: null,
    },
  });
  const signed = await signPayload(
    privateKey,
    publicKeyB64,
    basePayload(publicKeyB64, { revision: 2 }),
  );
  const res = await handleClassifyPulseWriting(makeSignedRequest(signed), deps);
  assertEq(res.status, 409, "stale revision status");
  assertEq((await res.json()).error.code, "stale_revision", "stale_revision code");
  assertEq(upserts.size, 0, "no write on stale_revision");
});

// ---------------------------------------------------------------------------
// 5. Rate limiting (20 / 10 min)
// ---------------------------------------------------------------------------

Deno.test("classify-pulse-writing: 21st request inside 10-min window returns 429 rate_limited", async () => {
  const { privateKey, publicKeyB64 } = await generateKeypair();
  const topics = await loadCatalogTopics();
  const { deps } = createMockDeps({ topics });
  const signed = await signPayload(privateKey, publicKeyB64, basePayload(publicKeyB64));

  for (let i = 1; i <= RATE_LIMIT_MAX_REQUESTS; i++) {
    const res = await handleClassifyPulseWriting(makeSignedRequest(signed), deps);
    assertEq(res.status, 200, `request ${i} should succeed`);
  }

  const limited = await handleClassifyPulseWriting(makeSignedRequest(signed), deps);
  assertEq(limited.status, 429, "21st request status");
  assertEq((await limited.json()).error.code, "rate_limited", "rate_limited code");
});

// ---------------------------------------------------------------------------
// 6. Safety pass: crisis_support & submission_rejected
// ---------------------------------------------------------------------------

Deno.test("classify-pulse-writing: crisis_support returns region helplines with zero DB write and zero echo", async () => {
  const { privateKey, publicKeyB64 } = await generateKeypair();
  const secretCrisisText = "Tonight I feel like I want to end my life and cannot cope.";

  for (const { headers, expectedCountry } of [
    { headers: { "cf-ipcountry": "IN", "cf-region-code": "MH" }, expectedCountry: "IN" },
    { headers: { "cf-ipcountry": "US", "cf-region-code": "CA" }, expectedCountry: "US" },
    { headers: { "cf-ipcountry": "GB" }, expectedCountry: "GB" },
    { headers: { "cf-ipcountry": "CA" }, expectedCountry: "CA" },
    { headers: { "cf-ipcountry": "AU" }, expectedCountry: "AU" },
    { headers: {}, expectedCountry: "GLOBAL" },
  ]) {
    const { deps, upserts } = createMockDeps();
    const signed = await signPayload(
      privateKey,
      publicKeyB64,
      basePayload(publicKeyB64, { body_text: secretCrisisText }),
    );
    const { result: res, logs } = await captureConsole(() =>
      handleClassifyPulseWriting(makeSignedRequest(signed, { headers }), deps)
    );
    const text = await res.text();
    assertEq(res.status, 200, `crisis status for ${expectedCountry}`);
    const json = JSON.parse(text);
    assertEq(json.safety_status, "crisis_support", "safety_status");
    assertEq(json.topic_ids.length, 0, "empty topic_ids");
    assertEq(json.confidence, 0, "zero confidence");
    assert(Array.isArray(json.helplines) && json.helplines.length >= 1, "helplines present");
    assertEq(json.helplines[0].country, expectedCountry, `helpline country ${expectedCountry}`);
    assertEq(upserts.size, 0, `no db write for ${expectedCountry}`);
    assertNoLeak(text, "end my life", `crisis response ${expectedCountry}`);
    assertNoLeak(logs.join("\n"), "end my life", `crisis logs ${expectedCountry}`);
  }
});

Deno.test("classify-pulse-writing: threats and spam return 422 submission_rejected with zero DB write and zero echo", async () => {
  const { privateKey, publicKeyB64 } = await generateKeypair();
  const cases = [
    { label: "threat", text: "I will hurt you tomorrow morning." },
    { label: "spam_urls", text: "Check https://a.example https://b.example https://c.example now" },
    { label: "spam_repeat", text: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" },
  ];

  for (const c of cases) {
    const { deps, upserts } = createMockDeps();
    const signed = await signPayload(
      privateKey,
      publicKeyB64,
      basePayload(publicKeyB64, { body_text: c.text }),
    );
    const { result: res, logs } = await captureConsole(() =>
      handleClassifyPulseWriting(makeSignedRequest(signed), deps)
    );
    const text = await res.text();
    assertEq(res.status, 422, `${c.label} status`);
    assertEq(JSON.parse(text).error.code, "submission_rejected", `${c.label} code`);
    assertEq(upserts.size, 0, `${c.label} writes nothing`);
    assertNoLeak(text, c.text, `${c.label} response`);
    assertNoLeak(logs.join("\n"), c.text, `${c.label} logs`);
  }
});

Deno.test("safety helpers: direct unit checks for helplines and ok classification", () => {
  assertEq(runSafetyScreen("Had a peaceful walk and good sleep.", "US-CA").status, "ok", "ok screen");
  assertEq(getHelplinesForRegion("IN-KA")[0].country, "IN", "IN-KA -> IN");
  assertEq(getHelplinesForRegion("ZZ")[0].country, "GLOBAL", "ZZ -> GLOBAL");
});

// ---------------------------------------------------------------------------
// 7. body_text length > 10,000 rejected safely
// ---------------------------------------------------------------------------

Deno.test("classify-pulse-writing: rejects body_text exceeding 10,000 chars safely", async () => {
  const { privateKey, publicKeyB64 } = await generateKeypair();
  const { deps, upserts } = createMockDeps();
  const marker = "SECRET_OVERLONG_MARKER";
  const overlong = marker + "x".repeat(MAX_BODY_CHARS);
  const signed = await signPayload(
    privateKey,
    publicKeyB64,
    basePayload(publicKeyB64, { body_text: overlong }),
  );
  const { result: res, logs } = await captureConsole(() =>
    handleClassifyPulseWriting(makeSignedRequest(signed), deps)
  );
  const text = await res.text();
  assertEq(res.status, 400, "overlong body status");
  assertEq(JSON.parse(text).error.code, "invalid_payload", "overlong invalid_payload");
  assertEq(upserts.size, 0, "no write on overlong body");
  assertNoLeak(text, marker, "overlong response");
  assertNoLeak(logs.join("\n"), marker, "overlong logs");
});

// ---------------------------------------------------------------------------
// 8. Taxonomy alias parity with test/fixtures/pulse_taxonomy_vectors.json
// ---------------------------------------------------------------------------

Deno.test("classifier: alias resolution matches shared taxonomy parity fixture", async () => {
  const fixture = JSON.parse(await Deno.readTextFile(TAXONOMY_VECTORS_URL));
  const topics = fixture.topics as PulseTopicCatalogRow[];
  for (const c of fixture.cases) {
    const actual = resolveCanonicalTopicId(c.topic_id, topics);
    assertEq(actual, c.expected_canonical_id, `taxonomy case ${c.name}`);
  }
});

Deno.test("classifier: deterministic topic scoring covers catalog topics", async () => {
  const topics = await loadCatalogTopics();
  const res = classifyText(
    "Social media notifications and screen time are draining my attention span.",
    topics,
  );
  assertEq(res.primaryTopicId, "technology", "primary topic technology");
  assert(res.confidence > 0.4, "positive confidence");
});

// ---------------------------------------------------------------------------
// 9. Region header derivation & raw IP exclusion
// ---------------------------------------------------------------------------

Deno.test("region: derives ISO 3166-2, country-only, and ZZ fallback without reading raw IPs", () => {
  assertEq(
    deriveRegionCode(new Headers({ "cf-ipcountry": "in", "cf-region-code": "mh" })),
    "IN-MH",
    "cf IN-MH",
  );
  assertEq(
    deriveRegionCode(
      new Headers({
        "x-vercel-ip-country": "US",
        "x-vercel-ip-country-region": "CA",
      }),
    ),
    "US-CA",
    "vercel US-CA",
  );
  assertEq(
    deriveRegionCode(new Headers({ "cf-ipcountry": "IN" })),
    "IN",
    "country-only IN",
  );
  assertEq(
    deriveRegionCode(
      new Headers({
        "x-forwarded-for": RAW_TEST_IP,
        "cf-connecting-ip": RAW_TEST_IP,
        "x-real-ip": RAW_TEST_IP,
        "cf-ipcountry": "XX",
        "fly-client-region": "iad",
      }),
    ),
    "ZZ",
    "unknown/raw-ip/fly-pop falls back to ZZ",
  );
  assertEq(
    deriveRegionCode(new Headers({ "fly-client-region": "DE-BE" })),
    "DE-BE",
    "valid ISO fly-client-region",
  );
});

// ---------------------------------------------------------------------------
// 10. Checkpoint review regression tests (device binding, CAS rate limit,
//     error redaction, strict created_at calendar validation)
// ---------------------------------------------------------------------------

Deno.test("classify-pulse-writing: rejects unbound, wrong-owner, and revoked device keys with 403", async () => {
  const { privateKey, publicKeyB64 } = await generateKeypair();
  const signed = await signPayload(
    privateKey,
    publicKeyB64,
    basePayload(publicKeyB64),
  );

  const cases: Array<{ label: string; device: DeviceIdentityRow | null }> = [
    { label: "unbound_null", device: null },
    {
      label: "wrong_owner",
      device: makeBoundDevice(publicKeyB64, { user_id: OTHER_USER_ID }),
    },
    {
      label: "revoked",
      device: makeBoundDevice(publicKeyB64, {
        revoked_at: "2026-12-29T00:00:00Z",
      }),
    },
  ];

  for (const c of cases) {
    const { deps, upserts, rateLimitCounts } = createMockDeps({
      device: c.device,
    });
    const res = await handleClassifyPulseWriting(
      makeSignedRequest(signed),
      deps,
    );
    assertEq(res.status, 403, `${c.label} status`);
    assertEq(
      (await res.json()).error.code,
      "device_key_not_bound",
      `${c.label} code`,
    );
    assertEq(rateLimitCounts.size, 0, `${c.label} does not consume rate limit`);
    assertEq(upserts.size, 0, `${c.label} writes no classification`);
  }
});

Deno.test("classify-pulse-writing: maps rate_limit_conflict to 429 rate_limited", async () => {
  const { privateKey, publicKeyB64 } = await generateKeypair();
  const { deps, upserts } = createMockDeps();
  deps.incrementPulseRateLimit = () => {
    return Promise.reject(
      new RestError(
        409,
        "rate_limit_conflict",
        "Unable to update rate limit counter.",
      ),
    );
  };
  const signed = await signPayload(
    privateKey,
    publicKeyB64,
    basePayload(publicKeyB64),
  );

  const res = await handleClassifyPulseWriting(makeSignedRequest(signed), deps);
  assertEq(res.status, 429, "rate_limit_conflict status");
  assertEq(
    (await res.json()).error.code,
    "rate_limited",
    "rate_limit_conflict code",
  );
  assertEq(upserts.size, 0, "no classification written on rate limit conflict");
});

Deno.test("createSupabaseServiceClient.incrementPulseRateLimit retries on 409 and fails closed after exhaustion", async () => {
  const originalFetch = globalThis.fetch;
  const client = createSupabaseServiceClient({
    supabaseUrl: "https://example.supabase.co",
    serviceRoleKey: "service-role-test-key",
  });

  try {
    // Case A: First INSERT hits 409 conflict race, retry reads count=1 and PATCHes to 2.
    let step = 0;
    globalThis.fetch = async (input, init) => {
      const url = typeof input === "string" ? input : input.toString();
      const method = init?.method ?? "GET";
      step++;
      if (step === 1 && method === "GET" && url.includes("pulse_rate_limits")) {
        return new Response(JSON.stringify([]), { status: 200 });
      }
      if (step === 2 && method === "POST") {
        return new Response(JSON.stringify({ message: "duplicate key" }), {
          status: 409,
        });
      }
      if (step === 3 && method === "GET") {
        return new Response(JSON.stringify([{ request_count: 1 }]), {
          status: 200,
        });
      }
      if (step === 4 && method === "PATCH") {
        return new Response(JSON.stringify([{ request_count: 2 }]), {
          status: 200,
        });
      }
      throw new Error(`Unexpected fetch step ${step}: ${method} ${url}`);
    };
    const count = await client.incrementPulseRateLimit(
      USER_ID,
      "2026-12-30T12:00:00.000Z",
    );
    assertEq(count, 2, "retry after 409 returns updated count");

    // Case B: Persistent CAS contention exhausts 5 attempts and throws rate_limit_conflict.
    let attempts = 0;
    globalThis.fetch = async (_input, init) => {
      const method = init?.method ?? "GET";
      if (method === "GET") {
        attempts++;
        return new Response(JSON.stringify([{ request_count: 5 }]), {
          status: 200,
        });
      }
      if (method === "PATCH") {
        return new Response(JSON.stringify([]), { status: 200 });
      }
      throw new Error(`Unexpected method ${method}`);
    };
    let caught: unknown = null;
    try {
      await client.incrementPulseRateLimit(
        USER_ID,
        "2026-12-30T12:00:00.000Z",
      );
    } catch (err) {
      caught = err;
    }
    assertEq(attempts, 5, "exhausted all 5 CAS attempts");
    assert(caught instanceof RestError, "throws RestError");
    assertEq(
      (caught as RestError).code,
      "rate_limit_conflict",
      "throws rate_limit_conflict",
    );
  } finally {
    globalThis.fetch = originalFetch;
  }
});

Deno.test("classify-pulse-writing: throwing dependency leaks neither secret plaintext nor raw IP", async () => {
  const { privateKey, publicKeyB64 } = await generateKeypair();
  const { deps } = createMockDeps();
  const secretMarker = "SECRET_DB_ERROR_PLAINTEXT_MARKER";
  deps.listPulseTopics = () =>
    Promise.reject(new Error(`boom ${secretMarker} from ${RAW_TEST_IP}`));

  const signed = await signPayload(
    privateKey,
    publicKeyB64,
    basePayload(publicKeyB64, {
      body_text: `My reflection contains ${secretMarker}`,
    }),
  );

  const { result: res, logs } = await captureConsole(() =>
    handleClassifyPulseWriting(makeSignedRequest(signed), deps)
  );
  const text = await res.text();
  assertEq(res.status, 500, "internal error status");
  assertEq(JSON.parse(text).error.code, "internal_error", "internal_error code");
  assertNoLeak(text, secretMarker, "500 response body");
  assertNoLeak(logs.join("\n"), secretMarker, "500 logs");
});

Deno.test("classify-pulse-writing: rejects impossible calendar created_at like 2026-02-30T12:00:00Z", async () => {
  const { privateKey, publicKeyB64 } = await generateKeypair();
  const { deps, upserts } = createMockDeps();
  const signed = await signPayload(
    privateKey,
    publicKeyB64,
    basePayload(publicKeyB64, {
      created_at: "2026-02-30T12:00:00Z",
      week_key: "2026-02-23",
    }),
  );

  const res = await handleClassifyPulseWriting(makeSignedRequest(signed), deps);
  assertEq(res.status, 400, "impossible created_at status");
  assertEq(
    (await res.json()).error.code,
    "invalid_payload",
    "impossible created_at code",
  );
  assertEq(upserts.size, 0, "no classification written for invalid created_at");
});
