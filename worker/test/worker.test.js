import test from "node:test";
import assert from "node:assert/strict";
import worker from "../src/index.js";

const BASE = "https://proxy.example.workers.dev";
const goodBody = JSON.stringify({
  contents: [{ parts: [{ text: "hello" }] }],
  generationConfig: { maxOutputTokens: 100 },
});

function makeEnv(overrides = {}) {
  return {
    GEMINI_API_KEY: "SECRET-TEST-KEY",
    ALLOWED_MODELS: "gemini-3.5-flash-lite,gemini-3.8-flash",
    LIMITER: { limit: async () => ({ success: true }) },
    ...overrides,
  };
}

function post(path, body = goodBody, headers = {}) {
  return new Request(BASE + path, { method: "POST", body, headers: { "Content-Type": "application/json", ...headers } });
}

// Replace global fetch for one test and record what the Worker sends upstream.
async function withFakeUpstream(responder, fn) {
  const original = globalThis.fetch;
  const calls = [];
  globalThis.fetch = async (url, init) => {
    calls.push({ url, init });
    return responder(url, init);
  };
  try {
    await fn(calls);
  } finally {
    globalThis.fetch = original;
  }
}

test("health check", async () => {
  const res = await worker.fetch(new Request(BASE + "/health"), makeEnv());
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { ok: true });
});

test("forwards a valid request and attaches the secret key server-side", async () => {
  await withFakeUpstream(() => new Response('{"candidates":[]}', { status: 200 }), async (calls) => {
    const res = await worker.fetch(post("/v1beta/models/gemini-3.5-flash-lite:generateContent"), makeEnv());
    assert.equal(res.status, 200);
    assert.equal(calls.length, 1);
    assert.equal(calls[0].url, "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent");
    assert.equal(calls[0].init.headers["x-goog-api-key"], "SECRET-TEST-KEY");
    assert.equal(calls[0].init.body, goodBody);          // forwarded unchanged
  });
});

test("never leaks the key in any response", async () => {
  await withFakeUpstream(() => new Response('{"error":{"message":"boom"}}', { status: 500 }), async () => {
    const res = await worker.fetch(post("/v1beta/models/gemini-3.8-flash:generateContent"), makeEnv());
    const text = await res.text();
    assert.ok(!text.includes("SECRET-TEST-KEY"));
    for (const [, value] of res.headers) assert.ok(!value.includes("SECRET-TEST-KEY"));
  });
});

test("passes upstream status and Retry-After through so the app can back off", async () => {
  await withFakeUpstream(
    () => new Response('{"error":{"message":"busy"}}', { status: 429, headers: { "retry-after": "7" } }),
    async () => {
      const res = await worker.fetch(post("/v1beta/models/gemini-3.8-flash:generateContent"), makeEnv());
      assert.equal(res.status, 429);
      assert.equal(res.headers.get("retry-after"), "7");
    });
});

test("unknown model returns 404 and never calls Google", async () => {
  await withFakeUpstream(() => new Response("{}"), async (calls) => {
    const res = await worker.fetch(post("/v1beta/models/gemini-expensive-pro:generateContent"), makeEnv());
    assert.equal(res.status, 404);
    assert.equal(calls.length, 0);
  });
});

test("wrong path, wrong method", async () => {
  const notFound = await worker.fetch(post("/v1beta/models/x:streamGenerateContent"), makeEnv());
  assert.equal(notFound.status, 404);
  const get = await worker.fetch(new Request(BASE + "/v1beta/models/gemini-3.8-flash:generateContent"), makeEnv());
  assert.equal(get.status, 405);
});

test("rate limited clients get 429 with Retry-After and Google is not called", async () => {
  const env = makeEnv({ LIMITER: { limit: async () => ({ success: false }) } });
  await withFakeUpstream(() => new Response("{}"), async (calls) => {
    const res = await worker.fetch(post("/v1beta/models/gemini-3.8-flash:generateContent"), env);
    assert.equal(res.status, 429);
    assert.equal(res.headers.get("retry-after"), "10");
    assert.equal(calls.length, 0);
  });
});

test("rate limiter is keyed by client IP", async () => {
  let seenKey;
  const env = makeEnv({ LIMITER: { limit: async ({ key }) => { seenKey = key; return { success: true }; } } });
  await withFakeUpstream(() => new Response("{}"), async () => {
    await worker.fetch(post("/v1beta/models/gemini-3.8-flash:generateContent", goodBody, { "cf-connecting-ip": "203.0.113.9" }), env);
  });
  assert.equal(seenKey, "203.0.113.9");
});

test("invalid JSON and disallowed fields are rejected with 400", async () => {
  await withFakeUpstream(() => new Response("{}"), async (calls) => {
    const bad = await worker.fetch(post("/v1beta/models/gemini-3.8-flash:generateContent", "not json"), makeEnv());
    assert.equal(bad.status, 400);

    const withTools = JSON.stringify({ ...JSON.parse(goodBody), tools: [{ googleSearch: {} }] });
    const rejected = await worker.fetch(post("/v1beta/models/gemini-3.8-flash:generateContent", withTools), makeEnv());
    assert.equal(rejected.status, 400);
    assert.equal(calls.length, 0);
  });
});

test("oversized payload is rejected before reaching Google", async () => {
  await withFakeUpstream(() => new Response("{}"), async (calls) => {
    const huge = "x".repeat(1_600_000);
    const res = await worker.fetch(post("/v1beta/models/gemini-3.8-flash:generateContent", huge), makeEnv());
    assert.equal(res.status, 413);
    assert.equal(calls.length, 0);
  });
});

test("returns 500 if the secret was never configured", async () => {
  const res = await worker.fetch(post("/v1beta/models/gemini-3.8-flash:generateContent"), makeEnv({ GEMINI_API_KEY: undefined }));
  assert.equal(res.status, 500);
});

test("upstream timeout becomes 504", async () => {
  await withFakeUpstream(() => { throw new DOMException("timed out", "TimeoutError"); }, async () => {
    const res = await worker.fetch(post("/v1beta/models/gemini-3.8-flash:generateContent"), makeEnv());
    assert.equal(res.status, 504);
  });
});
