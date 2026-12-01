import test from "node:test";
import assert from "node:assert/strict";
import { validateRequestBody, isAllowedModel } from "../src/validate.js";

const good = () => ({
  contents: [{ parts: [{ text: "Analyze this receipt" }] }],
  generationConfig: { maxOutputTokens: 512, temperature: 0, responseMimeType: "application/json" },
});

test("accepts the request shape the iOS app sends (text only)", () => {
  assert.equal(validateRequestBody(good()), null);
});

test("accepts text plus a small JPEG", () => {
  const body = good();
  body.contents[0].parts.push({ inlineData: { mimeType: "image/jpeg", data: "QUJD" } });
  assert.equal(validateRequestBody(body), null);
});

test("rejects unknown top-level fields such as tools or systemInstruction", () => {
  for (const field of ["tools", "systemInstruction", "safetySettings", "cachedContent"]) {
    const body = good();
    body[field] = {};
    assert.match(validateRequestBody(body), /Field not allowed/);
  }
});

test("rejects missing or huge maxOutputTokens", () => {
  const missing = good();
  delete missing.generationConfig.maxOutputTokens;
  assert.match(validateRequestBody(missing), /maxOutputTokens/);

  const huge = good();
  huge.generationConfig.maxOutputTokens = 100000;
  assert.match(validateRequestBody(huge), /maxOutputTokens/);
});

test("rejects file references and function calls inside parts", () => {
  const body = good();
  body.contents[0].parts.push({ fileData: { fileUri: "gs://x" } });
  assert.match(validateRequestBody(body), /Unsupported part type/);
});

test("rejects non-image data and oversized images", () => {
  const pdf = good();
  pdf.contents[0].parts.push({ inlineData: { mimeType: "application/pdf", data: "QUJD" } });
  assert.match(validateRequestBody(pdf), /Image type/);

  const big = good();
  big.contents[0].parts.push({ inlineData: { mimeType: "image/jpeg", data: "A".repeat(1_300_000) } });
  assert.match(validateRequestBody(big), /Image too large/);
});

test("rejects too much text, too many parts, and multi-turn contents", () => {
  const longText = good();
  longText.contents[0].parts[0].text = "x".repeat(20_001);
  assert.match(validateRequestBody(longText), /Text part too long/);

  const manyParts = good();
  manyParts.contents[0].parts = [{ text: "a" }, { text: "b" }, { text: "c" }];
  assert.match(validateRequestBody(manyParts), /parts must contain/);

  const twoTurns = good();
  twoTurns.contents.push({ parts: [{ text: "again" }] });
  assert.match(validateRequestBody(twoTurns), /exactly one/);
});

test("rejects non-object bodies", () => {
  for (const bad of [null, [], "text", 5]) assert.match(validateRequestBody(bad), /JSON object/);
});

test("model allow-list", () => {
  const csv = "gemini-3.5-flash-lite, gemini-3.8-flash";
  assert.equal(isAllowedModel("gemini-3.8-flash", csv), true);
  assert.equal(isAllowedModel("gemini-pro-ultra-expensive", csv), false);
  assert.equal(isAllowedModel("anything", ""), false);
});
