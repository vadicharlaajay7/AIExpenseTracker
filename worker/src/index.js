import { MAX_BODY_BYTES, isAllowedModel, validateRequestBody } from "./validate.js";

const UPSTREAM = "https://generativelanguage.googleapis.com";
const MODEL_PATH = /^\/v1beta\/models\/([A-Za-z0-9._-]+):generateContent$/;

// Errors use Gemini's own shape ({ error: { message } }) so the iOS app can show them unchanged.
function errorResponse(status, message, extraHeaders = {}) {
  return new Response(JSON.stringify({ error: { message } }), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store", ...extraHeaders },
  });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (request.method === "GET" && url.pathname === "/health") {
      return new Response(JSON.stringify({ ok: true }), { headers: { "Content-Type": "application/json" } });
    }
    if (request.method !== "POST") return errorResponse(405, "Method not allowed");

    const match = MODEL_PATH.exec(url.pathname);
    if (!match) return errorResponse(404, "Not found");

    // 404 (not 403) so the app's fallback logic simply moves on to its next model.
    const model = match[1];
    if (!isAllowedModel(model, env.ALLOWED_MODELS)) return errorResponse(404, "Model not available");

    if (!env.GEMINI_API_KEY) return errorResponse(500, "Server is not configured");

    const declaredLength = Number(request.headers.get("content-length") || 0);
    if (declaredLength > MAX_BODY_BYTES) return errorResponse(413, "Payload too large");

    // Rate limit per client IP. Cheap, and runs before we read the body.
    const clientIp = request.headers.get("cf-connecting-ip") || "unknown";
    const { success } = await env.LIMITER.limit({ key: clientIp });
    if (!success) return errorResponse(429, "Too many requests. Try again shortly.", { "Retry-After": "10" });

    const text = await request.text();
    if (text.length > MAX_BODY_BYTES) return errorResponse(413, "Payload too large");

    let body;
    try {
      body = JSON.parse(text);
    } catch {
      return errorResponse(400, "Body is not valid JSON");
    }

    const problem = validateRequestBody(body);
    if (problem) return errorResponse(400, problem);

    // Forward the original text unchanged (cheaper than re-serializing) with the secret key attached.
    // The request body is never logged: receipts are personal financial data.
    let upstream;
    try {
      upstream = await fetch(`${UPSTREAM}/v1beta/models/${model}:generateContent`, {
        method: "POST",
        headers: { "Content-Type": "application/json", "x-goog-api-key": env.GEMINI_API_KEY },
        body: text,
        signal: AbortSignal.timeout(25_000),
      });
    } catch {
      return errorResponse(504, "Upstream timed out");
    }

    const headers = { "Content-Type": "application/json", "Cache-Control": "no-store" };
    const retryAfter = upstream.headers.get("retry-after");
    if (retryAfter) headers["Retry-After"] = retryAfter;

    return new Response(upstream.body, { status: upstream.status, headers });
  },
};
