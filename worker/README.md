# expense-gemini-proxy

Cloudflare Worker that holds the Gemini API key so the iOS app never ships it.

## Run the tests (no Cloudflare account needed)
    cd worker
    node --test

## Deploy
    cd worker
    npm install
    npx wrangler login
    npx wrangler deploy                      # first deploy asks you to pick a workers.dev subdomain
    npx wrangler secret put GEMINI_API_KEY   # paste your NEW key (input is hidden)

## Smoke test (replace the URL)
    curl https://expense-gemini-proxy.YOURNAME.workers.dev/health

    curl -s -X POST "https://expense-gemini-proxy.YOURNAME.workers.dev/v1beta/models/gemini-3.5-flash-lite:generateContent" \
      -H "Content-Type: application/json" \
      -d '{"contents":[{"parts":[{"text":"Reply with the word ok"}]}],"generationConfig":{"maxOutputTokens":20}}'

## Local development
Create `worker/.dev.vars` (git-ignored) containing `GEMINI_API_KEY=your-key`, then run `npx wrangler dev`.

## What the Worker enforces
- Only POST /v1beta/models/<allowed-model>:generateContent (models listed in wrangler.toml)
- Body must contain only `contents` (1 entry, max 2 parts: text and/or a JPEG/PNG) and `generationConfig`
  with `maxOutputTokens` <= 1024. No tools, system instructions or file references.
- Max body about 1.5 MB, 10 requests per minute per IP (per Cloudflare location)
- Request bodies are never logged
