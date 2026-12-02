// Pure validation helpers (no Cloudflare APIs), so they can be unit-tested with plain Node.

export const MAX_BODY_BYTES = 1_500_000;      // whole request body
export const MAX_TEXT_CHARS = 20_000;         // prompt + OCR text
export const MAX_IMAGE_BASE64_CHARS = 1_200_000;
export const MAX_OUTPUT_TOKENS = 1024;

const ALLOWED_TOP_LEVEL = new Set(["contents", "generationConfig"]);
const ALLOWED_CONTENT_KEYS = new Set(["parts", "role"]);
const ALLOWED_PART_KEYS = new Set(["text", "inlineData"]);
const ALLOWED_MIME = new Set(["image/jpeg", "image/png"]);
const ALLOWED_GENERATION_KEYS = new Set([
  "responseMimeType", "responseSchema", "temperature", "thinkingConfig", "maxOutputTokens",
]);

export function isAllowedModel(model, allowedCsv) {
  const allowed = (allowedCsv || "").split(",").map((s) => s.trim()).filter(Boolean);
  return allowed.includes(model);
}

/** Returns an error message string, or null if the body is acceptable. */
export function validateRequestBody(body) {
  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    return "Body must be a JSON object";
  }

  for (const key of Object.keys(body)) {
    if (!ALLOWED_TOP_LEVEL.has(key)) return `Field not allowed: ${key}`;
  }

  if (!Array.isArray(body.contents) || body.contents.length !== 1) {
    return "contents must contain exactly one entry";
  }

  const content = body.contents[0];
  if (typeof content !== "object" || content === null) return "Invalid contents entry";
  for (const key of Object.keys(content)) {
    if (!ALLOWED_CONTENT_KEYS.has(key)) return `Field not allowed in contents: ${key}`;
  }

  const parts = content.parts;
  if (!Array.isArray(parts) || parts.length < 1 || parts.length > 2) {
    return "parts must contain 1 or 2 entries";
  }

  for (const part of parts) {
    if (typeof part !== "object" || part === null) return "Invalid part";
    for (const key of Object.keys(part)) {
      if (!ALLOWED_PART_KEYS.has(key)) return `Unsupported part type: ${key}`;
    }
    if (part.text !== undefined) {
      if (typeof part.text !== "string" || part.text.length > MAX_TEXT_CHARS) return "Text part too long";
    }
    if (part.inlineData !== undefined) {
      const { mimeType, data } = part.inlineData ?? {};
      if (!ALLOWED_MIME.has(mimeType)) return "Image type not allowed";
      if (typeof data !== "string" || data.length === 0 || data.length > MAX_IMAGE_BASE64_CHARS) {
        return "Image too large";
      }
    }
  }

  const config = body.generationConfig;
  if (typeof config !== "object" || config === null || Array.isArray(config)) {
    return "generationConfig is required";
  }
  for (const key of Object.keys(config)) {
    if (!ALLOWED_GENERATION_KEYS.has(key)) return `generationConfig field not allowed: ${key}`;
  }

  const maxTokens = config.maxOutputTokens;
  if (typeof maxTokens !== "number" || maxTokens < 1 || maxTokens > MAX_OUTPUT_TOKENS) {
    return `generationConfig.maxOutputTokens is required and must be between 1 and ${MAX_OUTPUT_TOKENS}`;
  }

  return null;
}
