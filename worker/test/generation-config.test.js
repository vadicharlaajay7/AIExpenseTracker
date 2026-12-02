import test from "node:test";
import assert from "node:assert/strict";
import { validateRequestBody } from "../src/validate.js";

const body = (config) => ({
  contents: [{ parts: [{ text: "receipt text" }] }],
  generationConfig: config,
});

// The exact keys the iOS app sends (see ProxyContractTests).
const appConfig = () => ({
  responseMimeType: "application/json",
  responseSchema: { type: "OBJECT" },
  temperature: 0,
  thinkingConfig: { thinkingLevel: "minimal" },
  maxOutputTokens: 1024,
});

test("accepts exactly what the app sends, with maxOutputTokens at the 1024 limit", () => {
  assert.equal(validateRequestBody(body(appConfig())), null);
});

test("rejects 1025 and 0 output tokens", () => {
  assert.match(validateRequestBody(body({ ...appConfig(), maxOutputTokens: 1025 })), /maxOutputTokens/);
  assert.match(validateRequestBody(body({ ...appConfig(), maxOutputTokens: 0 })), /maxOutputTokens/);
});

test("rejects extra generationConfig fields that could raise cost", () => {
  for (const field of ["candidateCount", "responseLogprobs", "stopSequences", "topK"]) {
    assert.match(validateRequestBody(body({ ...appConfig(), [field]: 8 })), /generationConfig field not allowed/);
  }
});

test("rejects missing or non-object generationConfig", () => {
  assert.match(validateRequestBody({ contents: [{ parts: [{ text: "x" }] }] }), /generationConfig is required/);
  assert.match(validateRequestBody(body("nope")), /generationConfig is required/);
});

test("a redacted receipt with 40 line items of schema output budget still fits the body limits", () => {
  const text = "[PHONE] ".repeat(200) + "Milk 28.00\n".repeat(60);
  assert.equal(validateRequestBody({ contents: [{ parts: [{ text }] }], generationConfig: appConfig() }), null);
});
