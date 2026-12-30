/**
 * Unit, contract, privacy, and parity tests for `get-pulse-heatmap` Edge
 * Function, its shared helpers, and service-client data access.
 */

import {
  createSupabaseServiceClient,
  HEATMAP_CELLS_PAGE_SIZE,
  type PulseHeatmapCellRow,
  type PulseHeatmapTrendRow,
  type PulseTopicCatalogRow,
} from "../_shared/auth.ts";
import {
  formatUtcIsoWeekKey,
  isValidUtcIsoWeekKey,
} from "../_shared/iso_week.ts";
import {
  type GetPulseHeatmapDeps,
  handleGetPulseHeatmap,
  PULSE_HEATMAP_MIN_K,
  PULSE_HEATMAP_ROLLUP_ORDER,
} from "../get-pulse-heatmap/index.ts";

function assert(condition: boolean, label: string): void {
  if (!condition) {
    throw new Error(`Assertion failed: ${label}`);
  }
}

function assertEq<T>(actual: T, expected: T, label: string): void {
  if (actual !== expected) {
    throw new Error(
      `${label}: expected ${JSON.stringify(expected)}, got ${
        JSON.stringify(actual)
      }`,
    );
  }
}

function assertJsonEqual(actual: unknown, expected: unknown, label: string): void {
  const actualJson = JSON.stringify(actual);
  const expectedJson = JSON.stringify(expected);
  if (actualJson !== expectedJson) {
    throw new Error(
      `${label}: expected ${expectedJson}, got ${actualJson}`,
    );
  }
}

const FIXED_NOW = new Date("2026-12-30T12:00:00.000Z");
const USER_ID = "11111111-1111-4111-8111-111111111111";
const RAW_TEST_IP = "203.0.113.9";

const FIXTURE_URL = new URL(
  "../../../test/fixtures/pulse_heatmap_response_vectors.json",
  import.meta.url,
);
const CATALOG_URL = new URL(
  "../../../assets/pulse/catalog.json",
  import.meta.url,
);
const TAXONOMY_VECTORS_URL = new URL(
  "../../../test/fixtures/pulse_taxonomy_vectors.json",
  import.meta.url,
);

interface ResponseVector {
  name: string;
  request: { window: string; topic_id?: string };
  caller_country: string;
  response: Record<string, unknown>;
}

async function loadFixture(): Promise<{
  valid_responses: ResponseVector[];
}> {
  return JSON.parse(await Deno.readTextFile(FIXTURE_URL));
}

async function getVector(name: string): Promise<ResponseVector> {
  const fixture = await loadFixture();
  const vector = fixture.valid_responses.find((entry) => entry.name === name);
  if (!vector) {
    throw new Error(`Missing response vector ${name}`);
  }
  return vector;
}

async function loadCatalogTopics(): Promise<PulseTopicCatalogRow[]> {
  const raw = JSON.parse(await Deno.readTextFile(CATALOG_URL));
  return raw.topics as PulseTopicCatalogRow[];
}

async function loadTaxonomyTopics(): Promise<PulseTopicCatalogRow[]> {
  const raw = JSON.parse(await Deno.readTextFile(TAXONOMY_VECTORS_URL));
  return raw.topics as PulseTopicCatalogRow[];
}

function makeGet(
  params?: Record<string, string>,
  options?: {
    token?: string | null;
    headers?: Record<string, string>;
    method?: string;
  },
): Request {
  const url = new URL(
    "https://example.supabase.co/functions/v1/get-pulse-heatmap",
  );
  for (const [key, value] of Object.entries(params ?? {})) {
    url.searchParams.set(key, value);
  }
  const headers: Record<string, string> = { ...(options?.headers ?? {}) };
  if (options?.token !== null) {
    headers.authorization = `Bearer ${options?.token ?? "valid-jwt"}`;
  }
  return new Request(url, {
    method: options?.method ?? "GET",
    headers,
  });
}

function baseDeps(
  overrides: Partial<GetPulseHeatmapDeps> = {},
): GetPulseHeatmapDeps {
  return {
    verifyToken: async (jwt) =>
      jwt === "valid-jwt"
        ? { id: USER_ID, is_anonymous: false }
        : null,
    listTopics: async () => [],
    listHeatmapCells: async () => [],
    listTrend: async () => [],
    now: () => FIXED_NOW,
    ...overrides,
  };
}

function vectorCells(vector: ResponseVector): PulseHeatmapCellRow[] {
  return (vector.response.cells as PulseHeatmapCellRow[]).map((cell) => ({
    ...cell,
  }));
}

function vectorTrend(vector: ResponseVector): PulseHeatmapTrendRow[] {
  return (vector.response.trend as PulseHeatmapTrendRow[]).map((point) => ({
    ...point,
  }));
}

async function captureConsole<T>(
  fn: () => Promise<T>,
): Promise<{ result: T; logs: string[] }> {
  const logs: string[] = [];
  const origLog = console.log;
  const origWarn = console.warn;
  const origError = console.error;
  const record = (...args: unknown[]) => {
    logs.push(
      args.map((arg) =>
        typeof arg === "string" ? arg : JSON.stringify(arg)
      ).join(" "),
    );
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

// ---------------------------------------------------------------------------
// Auth, methods, and CORS
// ---------------------------------------------------------------------------

Deno.test("get-pulse-heatmap: enforces GET auth, 405 for other methods, and OPTIONS preflight", async () => {
  let verifyCalls = 0;
  const deps = baseDeps({
    verifyToken: async (jwt) => {
      verifyCalls++;
      return jwt === "valid-jwt"
        ? { id: USER_ID, is_anonymous: false }
        : null;
    },
  });

  const missing = await handleGetPulseHeatmap(
    makeGet({ window: "7d" }, { token: null }),
    deps,
  );
  assertEq(missing.status, 401, "missing token status");
  const missingBody = await missing.json();
  assertEq(missingBody.error.code, "token_missing", "missing token code");
  assertEq(
    Object.keys(missingBody).join(","),
    "error",
    "error shape has only error key",
  );
  assertEq(
    Object.keys(missingBody.error).join(","),
    "code,message",
    "error object keys",
  );

  const invalid = await handleGetPulseHeatmap(
    makeGet({ window: "7d" }, { token: "expired-jwt" }),
    deps,
  );
  assertEq(invalid.status, 401, "invalid token status");
  assertEq((await invalid.json()).error.code, "invalid_token", "invalid token code");

  const post = await handleGetPulseHeatmap(
    makeGet(undefined, { token: null, method: "POST" }),
    deps,
  );
  assertEq(post.status, 405, "POST status");
  assertEq(
    (await post.json()).error.code,
    "method_not_allowed",
    "POST code",
  );

  const options = await handleGetPulseHeatmap(
    makeGet(undefined, { token: null, method: "OPTIONS" }),
    deps,
  );
  assertEq(options.status, 204, "OPTIONS status");
  assertEq(
    options.headers.get("access-control-allow-methods"),
    "GET, POST, OPTIONS",
    "CORS allow methods",
  );
  assertEq(verifyCalls, 1, "ONLY the invalid-token request calls verifyToken");
});

// ---------------------------------------------------------------------------
// Query parameter validation
// ---------------------------------------------------------------------------

Deno.test("get-pulse-heatmap: rejects invalid window and invalid topic IDs with 400", async () => {
  let listTopicsCalls = 0;
  const deps = baseDeps({
    listTopics: async () => {
      listTopicsCalls++;
      return await loadCatalogTopics();
    },
  });

  for (const window of ["90d", "", "7D", "all "]) {
    const res = await handleGetPulseHeatmap(
      makeGet({ window }),
      deps,
    );
    assertEq(res.status, 400, `window ${JSON.stringify(window)} status`);
    const body = await res.json();
    assertEq(body.error.code, "invalid_window", `window ${window} code`);
    assertEq(typeof body.error.message, "string", "window message");
  }

  for (const topic of ["", "   ", "does_not_exist"]) {
    const res = await handleGetPulseHeatmap(
      makeGet({ window: "7d", topic_id: topic }),
      deps,
    );
    assertEq(res.status, 400, `topic ${JSON.stringify(topic)} status`);
    assertEq(
      (await res.json()).error.code,
      "invalid_topic",
      `topic ${JSON.stringify(topic)} code`,
    );
  }
  assertEq(listTopicsCalls, 1, "empty/whitespace topic rejected before lookup");

  const taxonomyTopics = await loadTaxonomyTopics();
  for (const topic of ["cycle_a", "self_loop", "dangling"]) {
    const res = await handleGetPulseHeatmap(
      makeGet({ window: "7d", topic_id: topic }),
      baseDeps({ listTopics: async () => taxonomyTopics }),
    );
    assertEq(res.status, 400, `${topic} status`);
    assertEq((await res.json()).error.code, "invalid_topic", `${topic} code`);
  }
});

// ---------------------------------------------------------------------------
// Frozen response vectors
// ---------------------------------------------------------------------------

Deno.test("get-pulse-heatmap: base response matches frozen 7d vector (default window, caller IN)", async () => {
  const vector = await getVector("heatmap_7d_base");
  const cells = vectorCells(vector);
  const cellCalls: Array<{ window: string; topic: string | null }> = [];
  let trendCalls = 0;
  let topicCalls = 0;

  const deps = baseDeps({
    now: () => new Date(vector.response.generated_at as string),
    listTopics: async () => {
      topicCalls++;
      return [];
    },
    listHeatmapCells: async (window, canonicalTopicId) => {
      cellCalls.push({ window, topic: canonicalTopicId });
      return [cells[2], cells[1], cells[0]];
    },
    listTrend: async () => {
      trendCalls++;
      return [];
    },
  });

  // Omitted window defaults to 7d.
  const res = await handleGetPulseHeatmap(
    makeGet(undefined, {
      headers: { "cf-ipcountry": "IN", "cf-region-code": "MH" },
    }),
    deps,
  );
  assertEq(res.status, 200, "status");
  assertJsonEqual(await res.json(), vector.response, "base response vector");
  assertEq(cellCalls.length, 1, "cells requested once");
  assertEq(cellCalls[0].window, "7d", "default window is 7d");
  assertEq(cellCalls[0].topic, null, "base query has no topic filter");
  assertEq(trendCalls, 0, "no trend query without topic_id");
  assertEq(topicCalls, 0, "no topic list query without topic_id");

  // Explicit window=7d is identical.
  const explicit = await handleGetPulseHeatmap(
    makeGet({ window: "7d" }, {
      headers: { "cf-ipcountry": "IN", "cf-region-code": "MH" },
    }),
    baseDeps({
      now: () => new Date(vector.response.generated_at as string),
      listHeatmapCells: async () => cells,
    }),
  );
  assertEq(explicit.status, 200, "explicit status");
  assertJsonEqual(await explicit.json(), vector.response, "explicit 7d vector");
});

Deno.test("get-pulse-heatmap: topic drill-down resolves alias and matches frozen 30d vector", async () => {
  const vector = await getVector("heatmap_30d_topic_drilldown");
  const catalogTopics = await loadCatalogTopics();
  const topics: PulseTopicCatalogRow[] = [
    ...catalogTopics,
    {
      id: "climate-legacy",
      label: "Climate Legacy",
      description: "Retired alias",
      active: false,
      alias_of: "climate",
      version: 2,
    },
  ];

  const cells = vectorCells(vector);
  const trend = vectorTrend(vector);
  const cellCalls: Array<{ window: string; topic: string | null }> = [];
  const trendCalls: Array<{ topic: string; before: string }> = [];

  const deps = baseDeps({
    now: () => new Date(vector.response.generated_at as string),
    listTopics: async () => topics,
    listHeatmapCells: async (window, canonicalTopicId) => {
      cellCalls.push({ window, topic: canonicalTopicId });
      // Scramble input order to prove deterministic server ordering.
      return [...cells].reverse();
    },
    listTrend: async (canonicalTopicId, beforeIsoWeekKey) => {
      trendCalls.push({ topic: canonicalTopicId, before: beforeIsoWeekKey });
      // Descending complete weeks plus an in-progress current-week row.
      return [
        {
          period_key: "2026-W53",
          contributors_rounded: 20,
          writings_rounded: 20,
        },
        ...[...trend].reverse(),
      ];
    },
  });

  const res = await handleGetPulseHeatmap(
    makeGet(
      { window: "30d", topic_id: "climate-legacy" },
      { headers: { "cf-ipcountry": "IN", "cf-region-code": "MH" } },
    ),
    deps,
  );
  assertEq(res.status, 200, "status");
  assertJsonEqual(await res.json(), vector.response, "drilldown vector");

  assertEq(cellCalls.length, 1, "cells requested once");
  assertEq(cellCalls[0].window, "30d", "30d window passed");
  assertEq(
    cellCalls[0].topic,
    "climate",
    "retired alias canonicalized for cell query",
  );
  assertEq(trendCalls.length, 1, "trend requested once");
  assertEq(trendCalls[0].topic, "climate", "trend uses canonical topic");
  assertEq(
    trendCalls[0].before,
    "2026-W53",
    "trend bounded by current UTC ISO week",
  );
});

Deno.test("get-pulse-heatmap: suppressed base response matches vector for 0 and 19 hidden contributors", async () => {
  const vector = await getVector("heatmap_all_suppressed_empty");

  const makeSuppressedDeps = (scenario: "zero" | "nineteen"): GetPulseHeatmapDeps =>
    baseDeps({
      now: () => new Date(vector.response.generated_at as string),
      listHeatmapCells: async () => {
        // Both 0 contributors and 19 suppressed contributors emit no view rows;
        // the endpoint must produce byte-identical output.
        assert(
          scenario === "zero" || scenario === "nineteen",
          "scenario marker",
        );
        return [];
      },
    });

  const zeroRes = await handleGetPulseHeatmap(
    makeGet(
      { window: "all" },
      { headers: { "cf-ipcountry": "IN", "cf-region-code": "MH" } },
    ),
    makeSuppressedDeps("zero"),
  );
  const nineteenRes = await handleGetPulseHeatmap(
    makeGet(
      { window: "all" },
      { headers: { "cf-ipcountry": "IN", "cf-region-code": "MH" } },
    ),
    makeSuppressedDeps("nineteen"),
  );

  assertEq(zeroRes.status, 200, "zero status");
  assertEq(nineteenRes.status, 200, "nineteen status");
  const zeroText = await zeroRes.text();
  const nineteenText = await nineteenRes.text();
  assertEq(zeroText, nineteenText, "0 vs 19 responses byte-identical");
  const zeroJson = JSON.parse(zeroText);
  assertJsonEqual(zeroJson, vector.response, "suppressed base vector exact");
  assert(
    !zeroText.includes('"contributors_rounded":0') &&
      !zeroText.includes('"writings_rounded":0'),
    "no zero counts emitted",
  );
  assert(
    !("trend" in zeroJson) && !("top_regions" in zeroJson),
    "base response omits drill-down keys",
  );
});

Deno.test("get-pulse-heatmap: suppressed topic drill-down matches vector with empty arrays", async () => {
  const vector = await getVector("heatmap_all_topic_suppressed_empty");
  const cellCalls: Array<{ window: string; topic: string | null }> = [];
  const trendCalls: Array<{ topic: string; before: string }> = [];

  const res = await handleGetPulseHeatmap(
    makeGet(
      { window: "all", topic_id: "climate" },
      { headers: { "cf-ipcountry": "IN", "cf-region-code": "MH" } },
    ),
    baseDeps({
      now: () => new Date(vector.response.generated_at as string),
      listTopics: async () => await loadCatalogTopics(),
      listHeatmapCells: async (window, canonicalTopicId) => {
        cellCalls.push({ window, topic: canonicalTopicId });
        return [];
      },
      listTrend: async (canonicalTopicId, beforeIsoWeekKey) => {
        trendCalls.push({ topic: canonicalTopicId, before: beforeIsoWeekKey });
        return [];
      },
    }),
  );

  assertEq(res.status, 200, "status");
  const body = await res.json();
  assertJsonEqual(body, vector.response, "suppressed drill-down vector exact");
  assertJsonEqual(body.trend, [], "explicit empty trend array");
  assertJsonEqual(body.top_regions, [], "explicit empty top_regions array");
  assertEq(cellCalls.length, 1, "cells requested once");
  assertEq(cellCalls[0].window, "all", "window forwarded");
  assertEq(cellCalls[0].topic, "climate", "canonical topic forwarded");
  assertEq(trendCalls.length, 1, "trend requested once");
  assertEq(trendCalls[0].topic, "climate", "canonical trend topic");
  assertEq(trendCalls[0].before, "2026-W53", "current ISO week boundary");
});

// ---------------------------------------------------------------------------
// IP privacy and defensive upstream validation
// ---------------------------------------------------------------------------

Deno.test("get-pulse-heatmap: never reads/echoes/logs raw IP headers or unrounded counts", async () => {
  const vector = await getVector("heatmap_7d_base");
  const cells = vectorCells(vector);
  const requestHeaders = {
    "x-request-id": "req-privacy-fixed",
    "x-forwarded-for": RAW_TEST_IP,
    "cf-connecting-ip": RAW_TEST_IP,
    "x-real-ip": RAW_TEST_IP,
    "true-client-ip": RAW_TEST_IP,
    forwarded: `for=${RAW_TEST_IP}`,
    "cf-ipcountry": "IN",
    "cf-region-code": "MH",
  };

  const { result: res, logs } = await captureConsole(() =>
    handleGetPulseHeatmap(
      makeGet({ window: "7d" }, { headers: requestHeaders }),
      baseDeps({
        now: () => new Date(vector.response.generated_at as string),
        listHeatmapCells: async () => cells,
      }),
    )
  );
  const resText = await res.text();
  const logText = logs.join("\n");
  assertEq(res.status, 200, "status");
  assertJsonEqual(JSON.parse(resText), vector.response, "response still exact");
  assert(!resText.includes(RAW_TEST_IP), "response must not contain raw IP");
  assert(!logText.includes(RAW_TEST_IP), "logs must not contain raw IP");
  assert(
    !logText.includes("cf-ipcountry") && !logText.includes("203.0.113"),
    "logs contain no geo/raw IP header data",
  );

  const body = JSON.parse(resText);
  for (const cell of body.cells) {
    assert(
      cell.contributors_rounded >= PULSE_HEATMAP_MIN_K &&
        cell.contributors_rounded % 5 === 0,
      "contributors rounded to >=20 multiple of 5",
    );
    assert(
      cell.writings_rounded >= cell.contributors_rounded &&
        cell.writings_rounded % 5 === 0,
      "writings rounded and >= contributors",
    );
  }
});

Deno.test("get-pulse-heatmap: sanitizes untrusted x-request-id before logging", async () => {
  const vector = await getVector("heatmap_7d_base");
  const junkRequestId = `${RAW_TEST_IP}-${"x".repeat(120)}`;

  const { result: res, logs } = await captureConsole(() =>
    handleGetPulseHeatmap(
      makeGet(
        { window: "7d" },
        { headers: { "x-request-id": junkRequestId, "cf-ipcountry": "IN" } },
      ),
      baseDeps({
        now: () => new Date(vector.response.generated_at as string),
        listHeatmapCells: async () => vectorCells(vector),
      }),
    )
  );
  assertEq(res.status, 200, "status");
  const logText = logs.join("\n");
  assert(!logText.includes(RAW_TEST_IP), "junk IP request id not logged");
  assert(!logText.includes("x".repeat(80)), "long junk request id not logged");
  assert(logText.includes("pulse_heatmap_ok"), "safe event still logged");
  const logEntry = JSON.parse(
    logs.find((line) => line.includes('"event":"pulse_heatmap_ok"'))!,
  );
  assert(
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
      .test(logEntry.request_id),
    "server UUID generated for unsafe request id",
  );

  const bareIpRequestId = "203.0.113.9";
  const { result: bareIpRes, logs: bareIpLogs } = await captureConsole(() =>
    handleGetPulseHeatmap(
      makeGet(
        { window: "7d" },
        {
          headers: {
            "x-request-id": bareIpRequestId,
            "cf-ipcountry": "IN",
          },
        },
      ),
      baseDeps({
        now: () => new Date(vector.response.generated_at as string),
        listHeatmapCells: async () => vectorCells(vector),
      }),
    )
  );
  assertEq(bareIpRes.status, 200, "bare IP request id status");
  const bareIpLogText = bareIpLogs.join("\n");
  assert(
    !bareIpLogText.includes(bareIpRequestId),
    "bare IPv4-shaped x-request-id never logged verbatim",
  );
  const bareIpEntry = JSON.parse(
    bareIpLogs.find((line) => line.includes('"event":"pulse_heatmap_ok"'))!,
  );
  assert(
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
      .test(bareIpEntry.request_id),
    "server UUID generated for bare IP request id",
  );
  assert(
    bareIpEntry.request_id !== bareIpRequestId,
    "bare IP request id replaced",
  );

  const validRequestId = "req.valid_01-A";
  const { result: validRes, logs: validLogs } = await captureConsole(() =>
    handleGetPulseHeatmap(
      makeGet(
        { window: "7d" },
        {
          headers: {
            "x-request-id": validRequestId,
            "cf-ipcountry": "IN",
          },
        },
      ),
      baseDeps({
        now: () => new Date(vector.response.generated_at as string),
        listHeatmapCells: async () => vectorCells(vector),
      }),
    )
  );
  assertEq(validRes.status, 200, "valid request id status");
  const validEntry = JSON.parse(
    validLogs.find((line) => line.includes('"event":"pulse_heatmap_ok"'))!,
  );
  assertEq(
    validEntry.request_id,
    validRequestId,
    "safe client request id preserved",
  );
});

Deno.test("get-pulse-heatmap: malformed upstream rows and throwing deps return safe 500", async () => {
  const baseRow: PulseHeatmapCellRow = {
    topic_id: "climate",
    region_code: "IN-MH",
    region_level: "region",
    period_key: "7d",
    contributors_rounded: 20,
    writings_rounded: 20,
  };
  const malformedRows: PulseHeatmapCellRow[] = [
    { ...baseRow, contributors_rounded: 19 },
    { ...baseRow, contributors_rounded: 22 },
    { ...baseRow, writings_rounded: 15 },
    { ...baseRow, contributors_rounded: 25, writings_rounded: 20 },
    { ...baseRow, writings_rounded: 23 },
    { ...baseRow, period_key: "30d" },
    { ...baseRow, region_level: "subregion" },
    { ...baseRow, topic_id: "   " },
    { ...baseRow, region_code: "" },
  ];

  for (const row of malformedRows) {
    const { result: res, logs } = await captureConsole(() =>
      handleGetPulseHeatmap(
        makeGet(
          { window: "7d" },
          {
            headers: { "x-request-id": "req-malformed" },
          },
        ),
        baseDeps({
          now: () => FIXED_NOW,
          listHeatmapCells: async () => [row],
        }),
      )
    );
    const text = await res.text();
    assertEq(res.status, 500, `malformed ${JSON.stringify(row)} status`);
    assertEq(
      JSON.parse(text).error.code,
      "internal_error",
      "malformed upstream code",
    );
    assertEq(
      JSON.stringify(JSON.parse(text)),
      JSON.stringify({
        error: {
          code: "internal_error",
          message: "Unable to load pulse heatmap right now.",
        },
      }),
      "generic 500 error shape",
    );
    assert(
      !text.includes("19") && !text.includes("22") && !text.includes("23") &&
        !text.includes("25"),
      "response does not echo raw counts",
    );
    assert(
      logs.join("\n").includes("pulse_heatmap_internal_error"),
      "internal error logged safely",
    );
    assert(
      !logs.join("\n").includes("19") && !logs.join("\n").includes("22"),
      "logs do not echo raw counts",
    );
  }

  const secretMarker = "SECRET_RAW_COUNT_17";
  const { result: thrownRes, logs: thrownLogs } = await captureConsole(() =>
    handleGetPulseHeatmap(
      makeGet(
        { window: "7d" },
        { headers: { "x-request-id": "req-throw" } },
      ),
      baseDeps({
        now: () => FIXED_NOW,
        listHeatmapCells: () =>
          Promise.reject(
            new Error(`boom ${RAW_TEST_IP} ${secretMarker}`),
          ),
      }),
    )
  );
  const thrownText = await thrownRes.text();
  const thrownLogText = thrownLogs.join("\n");
  assertEq(thrownRes.status, 500, "throwing dep status");
  assertEq(
    JSON.parse(thrownText).error.code,
    "internal_error",
    "throwing dep code",
  );
  assert(!thrownText.includes(RAW_TEST_IP), "500 response omits raw IP");
  assert(!thrownText.includes(secretMarker), "500 response omits secret");
  assert(!thrownLogText.includes(RAW_TEST_IP), "500 logs omit raw IP");
  assert(!thrownLogText.includes(secretMarker), "500 logs omit secret");
  assert(!thrownLogText.includes("17"), "logs omit raw count digits");
});

Deno.test("get-pulse-heatmap: rejects malformed trend rows with generic 500 and no count echo", async () => {
  const catalogTopics = await loadCatalogTopics();
  const malformedRows: PulseHeatmapTrendRow[] = [
    { period_key: "2026-52", contributors_rounded: 20, writings_rounded: 20 },
    { period_key: "2025-W53", contributors_rounded: 20, writings_rounded: 20 },
    { period_key: "2026-W50", contributors_rounded: 15, writings_rounded: 20 },
    { period_key: "2026-W50", contributors_rounded: 22, writings_rounded: 25 },
    { period_key: "2026-W50", contributors_rounded: 20, writings_rounded: 15 },
    { period_key: "2026-W50", contributors_rounded: 20, writings_rounded: 22 },
    { period_key: "2026-W50", contributors_rounded: 25, writings_rounded: 20 },
  ];

  for (const row of malformedRows) {
    const { result: res, logs } = await captureConsole(() =>
      handleGetPulseHeatmap(
        makeGet(
          { window: "30d", topic_id: "climate" },
          { headers: { "x-request-id": "req-trend-bad" } },
        ),
        baseDeps({
          now: () => FIXED_NOW,
          listTopics: async () => catalogTopics,
          listHeatmapCells: async () => [],
          listTrend: async () => [row],
        }),
      )
    );
    const text = await res.text();
    const logText = logs.join("\n");
    assertEq(res.status, 500, `malformed trend ${JSON.stringify(row)} status`);
    assertJsonEqual(
      JSON.parse(text),
      {
        error: {
          code: "internal_error",
          message: "Unable to load pulse heatmap right now.",
        },
      },
      "malformed trend generic 500 shape",
    );
    assert(
      logText.includes("pulse_heatmap_internal_error"),
      "malformed trend logged safely",
    );
    for (
      const marker of [
        row.period_key,
        String(row.contributors_rounded),
        String(row.writings_rounded),
      ]
    ) {
      assert(
        !text.includes(marker) && !logText.includes(marker),
        `malformed trend value not echoed: ${marker}`,
      );
    }
  }
});

Deno.test("get-pulse-heatmap: rejects duplicate complete trend period keys with generic 500", async () => {
  const catalogTopics = await loadCatalogTopics();
  const duplicateRows: PulseHeatmapTrendRow[] = [
    { period_key: "2026-W49", contributors_rounded: 20, writings_rounded: 20 },
    { period_key: "2026-W50", contributors_rounded: 25, writings_rounded: 25 },
    { period_key: "2026-W49", contributors_rounded: 20, writings_rounded: 20 },
  ];
  const { result: res, logs } = await captureConsole(() =>
    handleGetPulseHeatmap(
      makeGet(
        { window: "30d", topic_id: "climate" },
        { headers: { "x-request-id": "req-trend-dup" } },
      ),
      baseDeps({
        now: () => FIXED_NOW,
        listTopics: async () => catalogTopics,
        listHeatmapCells: async () => [],
        listTrend: async () => duplicateRows,
      }),
    )
  );
  const text = await res.text();
  const logText = logs.join("\n");
  assertEq(res.status, 500, "duplicate trend status");
  assertJsonEqual(
    JSON.parse(text),
    {
      error: {
        code: "internal_error",
        message: "Unable to load pulse heatmap right now.",
      },
    },
    "duplicate trend generic 500 shape",
  );
  assert(!text.includes("25") && !text.includes("2026-W49"), "no trend echo in body");
  assert(
    !logText.includes("25") && !logText.includes("2026-W49"),
    "no trend echo in logs",
  );
});

Deno.test("get-pulse-heatmap: trend returns ascending last 12 complete weeks", async () => {
  const catalogTopics = await loadCatalogTopics();
  const rows: PulseHeatmapTrendRow[] = [];
  for (let week = 1; week <= 15; week++) {
    rows.push({
      period_key: `2026-W${String(week).padStart(2, "0")}`,
      contributors_rounded: 20,
      writings_rounded: week % 2 === 0 ? 25 : 20,
    });
  }

  const res = await handleGetPulseHeatmap(
    makeGet(
      { window: "30d", topic_id: "climate" },
      { headers: { "cf-ipcountry": "IN" } },
    ),
    baseDeps({
      now: () => new Date("2026-12-30T12:00:00.250Z"),
      listTopics: async () => catalogTopics,
      listHeatmapCells: async () => [],
      listTrend: async () => [...rows].reverse(),
    }),
  );
  assertEq(res.status, 200, "status");
  const body = await res.json();
  assertEq(body.trend.length, 12, "trend capped at latest 12 complete weeks");
  assertJsonEqual(
    body.trend,
    rows.slice(3),
    "ascending last-12 complete-week selection",
  );
  assertEq(body.trend[0].period_key, "2026-W04", "oldest kept week");
  assertEq(body.trend[11].period_key, "2026-W15", "newest kept week");
});

// ---------------------------------------------------------------------------
// Caller framing, suppression notice, and top regions
// ---------------------------------------------------------------------------

Deno.test("get-pulse-heatmap: unknown caller ZZ always reports suppressed_notice", async () => {
  const vector = await getVector("heatmap_7d_base");
  const res = await handleGetPulseHeatmap(
    makeGet({ window: "7d" }),
    baseDeps({
      now: () => new Date(vector.response.generated_at as string),
      listHeatmapCells: async () => vectorCells(vector),
    }),
  );
  assertEq(res.status, 200, "status");
  const body = await res.json();
  assertEq(body.suppressed_notice, true, "ZZ suppressed notice");
  assertEq(body.cells.length, 3, "cells still returned");

  const xxRes = await handleGetPulseHeatmap(
    makeGet(
      { window: "7d" },
      { headers: { "cf-ipcountry": "XX" } },
    ),
    baseDeps({
      now: () => new Date(vector.response.generated_at as string),
      listHeatmapCells: async () => vectorCells(vector),
    }),
  );
  assertEq((await xxRes.json()).suppressed_notice, true, "XX -> ZZ suppressed");
});

Deno.test("get-pulse-heatmap: empty drill-down still includes trend/top_regions arrays", async () => {
  const vector = await getVector("heatmap_30d_topic_drilldown");
  const res = await handleGetPulseHeatmap(
    makeGet(
      { window: "30d", topic_id: "climate" },
      { headers: { "cf-ipcountry": "IN" } },
    ),
    baseDeps({
      now: () => new Date(vector.response.generated_at as string),
      listTopics: async () => await loadCatalogTopics(),
      listHeatmapCells: async () => [],
      listTrend: async () => [],
    }),
  );
  assertEq(res.status, 200, "status");
  const body = await res.json();
  assertEq(body.cells.length, 0, "empty cells");
  assertEq(body.suppressed_notice, true, "suppressed notice");
  assertJsonEqual(body.trend, [], "empty trend array present");
  assertJsonEqual(body.top_regions, [], "empty top_regions array present");
});

Deno.test("get-pulse-heatmap: top_regions sorted by contributors, level, code and capped at 5", async () => {
  const vector = await getVector("heatmap_30d_topic_drilldown");
  const cells: PulseHeatmapCellRow[] = [
    { topic_id: "climate", region_code: "US-CA", region_level: "region", period_key: "30d", contributors_rounded: 20, writings_rounded: 20 },
    { topic_id: "climate", region_code: "US-NY", region_level: "region", period_key: "30d", contributors_rounded: 20, writings_rounded: 25 },
    { topic_id: "climate", region_code: "IN-MH", region_level: "region", period_key: "30d", contributors_rounded: 25, writings_rounded: 30 },
    { topic_id: "climate", region_code: "GB-LND", region_level: "region", period_key: "30d", contributors_rounded: 30, writings_rounded: 30 },
    { topic_id: "climate", region_code: "US", region_level: "country", period_key: "30d", contributors_rounded: 20, writings_rounded: 20 },
    { topic_id: "climate", region_code: "CA", region_level: "country", period_key: "30d", contributors_rounded: 20, writings_rounded: 20 },
    { topic_id: "climate", region_code: "DE", region_level: "country", period_key: "30d", contributors_rounded: 20, writings_rounded: 20 },
  ];

  const res = await handleGetPulseHeatmap(
    makeGet(
      { window: "30d", topic_id: "climate" },
      { headers: { "cf-ipcountry": "IN" } },
    ),
    baseDeps({
      now: () => new Date(vector.response.generated_at as string),
      listTopics: async () => await loadCatalogTopics(),
      listHeatmapCells: async () => cells,
      listTrend: async () => [],
    }),
  );
  assertEq(res.status, 200, "status");
  const body = await res.json();
  assertEq(body.top_regions.length, 5, "top regions capped at 5");
  assertJsonEqual(
    body.top_regions.map((entry: { region_code: string }) => entry.region_code),
    ["GB-LND", "IN-MH", "US-CA", "US-NY", "CA"],
    "top regions tie-break ordering",
  );
});

// ---------------------------------------------------------------------------
// ISO-week helper parity
// ---------------------------------------------------------------------------

Deno.test("iso_week: formatUtcIsoWeekKey matches PostgreSQL IYYY-WIW across year boundaries", () => {
  const cases: Array<[string, string]> = [
    ["2026-12-30T12:00:00Z", "2026-W53"],
    ["2020-12-31T23:59:59Z", "2020-W53"],
    ["2021-01-03T12:00:00Z", "2020-W53"],
    ["2021-01-04T00:00:00Z", "2021-W01"],
    ["2021-12-31T12:00:00Z", "2021-W52"],
    ["2022-01-02T12:00:00Z", "2021-W52"],
    ["2023-01-01T12:00:00Z", "2022-W52"],
    ["2024-01-01T00:00:00Z", "2024-W01"],
    ["2024-12-30T12:00:00Z", "2025-W01"],
    ["2025-01-01T00:00:00Z", "2025-W01"],
    ["2026-01-01T00:00:00Z", "2026-W01"],
  ];
  for (const [input, expected] of cases) {
    assertEq(
      formatUtcIsoWeekKey(new Date(input)),
      expected,
      `ISO week for ${input}`,
    );
  }

  assertEq(isValidUtcIsoWeekKey("2020-W53"), true, "2020-W53 valid");
  assertEq(isValidUtcIsoWeekKey("2021-W52"), true, "2021-W52 valid");
  assertEq(isValidUtcIsoWeekKey("2021-W53"), false, "2021-W53 invalid");
  assertEq(isValidUtcIsoWeekKey("2024-W01"), true, "2024-W01 valid");
  assertEq(isValidUtcIsoWeekKey("2025-W01"), true, "2025-W01 valid");
  assertEq(isValidUtcIsoWeekKey("2025-W53"), false, "2025-W53 invalid");
  assertEq(isValidUtcIsoWeekKey("2026-W01"), true, "2026-W01 valid");
  assertEq(isValidUtcIsoWeekKey("2026-W53"), true, "2026-W53 valid");
  assertEq(isValidUtcIsoWeekKey("2026-W00"), false, "W00 invalid");
  assertEq(isValidUtcIsoWeekKey("2026-W54"), false, "W54 invalid");
  assertEq(isValidUtcIsoWeekKey("2026-52"), false, "bad format invalid");
});

Deno.test("iso_week: rejects ambiguous ISO years below 100", () => {
  assertEq(isValidUtcIsoWeekKey("0000-W01"), false, "year 0000 rejected");
  assertEq(isValidUtcIsoWeekKey("0050-W01"), false, "year 0050 rejected");
  assertEq(isValidUtcIsoWeekKey("0099-W53"), false, "year 0099 rejected");
  assertEq(isValidUtcIsoWeekKey("0100-W01"), true, "year 0100 boundary accepted");
});

// ---------------------------------------------------------------------------
// Service client data access
// ---------------------------------------------------------------------------

Deno.test("createSupabaseServiceClient heatmap methods query safe columns and map wire rows", async () => {
  const originalFetch = globalThis.fetch;
  const requests: Array<{ url: URL; method: string }> = [];
  const client = createSupabaseServiceClient({
    supabaseUrl: "https://example.supabase.co",
    serviceRoleKey: "service-role-test-key",
  });

  globalThis.fetch = async (input, init) => {
    const url = new URL(String(input));
    requests.push({ url, method: init?.method ?? "GET" });
    if (url.pathname.endsWith("/public_pulse_heatmap")) {
      return new Response(
        JSON.stringify([
          {
            topic_id: "climate",
            region_code: "IN-MH",
            region_level: "region",
            period_key: "7d",
            contributor_count_rounded: 25,
            writing_count_rounded: 30,
          },
        ]),
        { status: 200 },
      );
    }
    if (url.pathname.endsWith("/public_pulse_heatmap_trend")) {
      return new Response(
        JSON.stringify([
          {
            period_key: "2026-W50",
            contributor_count_rounded: 20,
            writing_count_rounded: 25,
          },
          {
            period_key: "2026-W49",
            contributor_count_rounded: 20,
            writing_count_rounded: 20,
          },
        ]),
        { status: 200 },
      );
    }
    throw new Error(`Unexpected URL ${url}`);
  };

  try {
    const cells = await client.listHeatmapCells("7d", "climate");
    assertEq(requests.length, 1, "cells request count");
    const cellUrl = requests[0].url;
    assertEq(requests[0].method, "GET", "cells GET");
    assertEq(
      cellUrl.pathname,
      "/rest/v1/public_pulse_heatmap",
      "cells view path",
    );
    assertEq(cellUrl.searchParams.get("period_key"), "eq.7d", "cells window");
    assertEq(cellUrl.searchParams.get("topic_id"), "eq.climate", "cells topic");
    assertEq(
      cellUrl.searchParams.get("select"),
      "topic_id,region_code,region_level,period_key,contributor_count_rounded,writing_count_rounded",
      "cells selects only rounded aggregate columns",
    );
    assertEq(
      cellUrl.searchParams.get("order"),
      "topic_id.asc,region_code.asc,period_key.asc,region_level.asc",
      "cells deterministic unique order",
    );
    assertEq(
      cellUrl.searchParams.get("limit"),
      String(HEATMAP_CELLS_PAGE_SIZE),
      "cells page size",
    );
    assertEq(cellUrl.searchParams.get("offset"), "0", "cells first page offset");
    assertJsonEqual(cells, [
      {
        topic_id: "climate",
        region_code: "IN-MH",
        region_level: "region",
        period_key: "7d",
        contributors_rounded: 25,
        writings_rounded: 30,
      },
    ], "cells mapped to wire names");

    const baseCells = await client.listHeatmapCells("30d", null);
    assertEq(requests.length, 2, "base cells request count");
    assertEq(baseCells.length, 1, "base cells length");
    assertEq(
      requests[1].url.searchParams.get("topic_id"),
      null,
      "no topic filter for base heatmap",
    );

    const trend = await client.listHeatmapTrend("climate", "2026-W53");
    assertEq(requests.length, 3, "trend request count");
    const trendUrl = requests[2].url;
    assertEq(requests[2].method, "GET", "trend GET");
    assertEq(
      trendUrl.pathname,
      "/rest/v1/public_pulse_heatmap_trend",
      "trend view path",
    );
    assertEq(trendUrl.searchParams.get("topic_id"), "eq.climate", "trend topic");
    assertEq(
      trendUrl.searchParams.get("period_key"),
      "lt.2026-W53",
      "trend bounded to complete weeks",
    );
    assertEq(
      trendUrl.searchParams.get("select"),
      "period_key,contributor_count_rounded,writing_count_rounded",
      "trend selects only rounded columns",
    );
    assertEq(
      trendUrl.searchParams.get("order"),
      "period_key.desc",
      "trend query newest first",
    );
    assertEq(trendUrl.searchParams.get("limit"), "12", "trend limit 12");
    assertJsonEqual(trend, [
      {
        period_key: "2026-W49",
        contributors_rounded: 20,
        writings_rounded: 20,
      },
      {
        period_key: "2026-W50",
        contributors_rounded: 20,
        writings_rounded: 25,
      },
    ], "trend reversed to ascending wire rows");
  } finally {
    globalThis.fetch = originalFetch;
  }
});

Deno.test("createSupabaseServiceClient.listHeatmapCells paginates beyond max_rows without truncation", async () => {
  const originalFetch = globalThis.fetch;
  const total = HEATMAP_CELLS_PAGE_SIZE + 205;
  const allRows = Array.from({ length: total }, (_, index) => ({
    topic_id: "climate",
    region_code: `R-${String(index).padStart(4, "0")}`,
    region_level: "region",
    period_key: "7d",
    contributor_count_rounded: 20,
    writing_count_rounded: 20,
  }));
  const offsets: number[] = [];
  const limits: string[] = [];
  const orders: Array<string | null> = [];
  const client = createSupabaseServiceClient({
    supabaseUrl: "https://example.supabase.co",
    serviceRoleKey: "service-role-test-key",
  });

  globalThis.fetch = async (input) => {
    const url = new URL(String(input));
    assertEq(
      url.pathname,
      "/rest/v1/public_pulse_heatmap",
      "pagination view path",
    );
    const offset = Number(url.searchParams.get("offset"));
    const limit = Number(url.searchParams.get("limit"));
    offsets.push(offset);
    limits.push(url.searchParams.get("limit") ?? "");
    orders.push(url.searchParams.get("order"));
    return new Response(
      JSON.stringify(allRows.slice(offset, offset + limit)),
      { status: 200 },
    );
  };

  try {
    const rows = await client.listHeatmapCells("7d", null);
    assertEq(rows.length, total, "all rows fetched across pages");
    assertJsonEqual(
      offsets,
      [0, HEATMAP_CELLS_PAGE_SIZE],
      "offsets advance across pages",
    );
    assert(
      limits.every((limit) => limit === String(HEATMAP_CELLS_PAGE_SIZE)),
      "consistent page size on every request",
    );
    assert(
      orders.every((order) =>
        order === "topic_id.asc,region_code.asc,period_key.asc,region_level.asc"
      ),
      "stable unique order on every page",
    );
    assertEq(rows[0].region_code, "R-0000", "first row preserved");
    assertEq(
      rows[total - 1].region_code,
      `R-${String(total - 1).padStart(4, "0")}`,
      "last row preserved",
    );
    assertEq(
      new Set(rows.map((row) => `${row.topic_id}|${row.region_code}`)).size,
      total,
      "no duplicates across pages",
    );
  } finally {
    globalThis.fetch = originalFetch;
  }
});

Deno.test("get-pulse-heatmap: shared constants match frozen contract", () => {
  assertEq(PULSE_HEATMAP_MIN_K, 20, "min k");
  assertJsonEqual(
    [...PULSE_HEATMAP_ROLLUP_ORDER],
    ["region", "country", "omit"],
    "rollup order",
  );
});
