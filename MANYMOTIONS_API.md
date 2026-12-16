# ManyMotions for Mac: backend contract

This app is a GPLv3 fork of Palmier Pro (upstream: github.com/palmier-io/palmier-pro).
Palmier's cloud (Clerk + Convex) is replaced by the ManyMotions server (repo `video-ugc-ai`, Next.js).
This file is the single source of truth for that contract. Both sides follow it exactly.

Base URL: `https://manymotions.com/api/mac/v1` (Info.plist key `ManyMotionsAPIBaseURL`; dev builds may point to `https://dev.manymotions.com/api/mac/v1` or `http://localhost:3000/api/mac/v1`).

Auth: every call except `/samples*` sends `Authorization: Bearer <token>`. The token is a normal ManyMotions API key (`cw_live_…`, table `api_keys`, named "ManyMotions for Mac") minted by the connect flow. The app stores it in the Keychain.

Errors: non-2xx with JSON `{"error":{"code":"<code>","message":"<human text>"}}`.
Codes the app reacts to: `unauthenticated` (401 → show sign-in), `insufficient_credits` (402 → out-of-credits UI), `paid_plan_required` (403), `not_found` (404), `invalid_request` (400), `rate_limited` (429), `internal` (500).

## 1. Sign-in (browser hand-off)

1. App generates a random `state` (32+ url-safe chars) and opens
   `https://manymotions.com/mac/connect?state=<state>`.
2. The page requires a logged-in ManyMotions session (normal web login, Google included; redirect back after login).
   It shows "Connect ManyMotions for Mac to <email>?" with a Connect button (POST, same-origin, CSRF-safe).
3. On Connect the server mints an API key (name "ManyMotions for Mac", all scopes the endpoints below need) and redirects the browser to
   `manymotions://auth?token=<cw_live_…>&state=<state>`.
   The page also shows a fallback: "If the app didn't open, copy this code" with the token, and the app has a "Paste code" field.
4. App checks `state`, stores the token, calls `GET /account`.
Sign out: `POST /auth/signout` revokes that key (best effort), app deletes it from the Keychain.

## 2. Account and billing

`GET /account` →
```json
{"user":{"email":"a@b.c","name":"Ann","image":"https://…|null","tier":"none|pro|max",
  "currentPeriodEnd":1765000000000,"cancelAtPeriodEnd":false,
  "spentCreditsThisPeriod":0,"purchasedCredits":12345},
 "plan":{"tier":"pro","monthlyPriceUsd":29,"monthlyBudgetCredits":0}}
```
- `purchasedCredits` = the user's current spendable ManyMotions credit balance; `spentCreditsThisPeriod` = 0 and `plan.monthlyBudgetCredits` = 0, so the app's `remaining = budget + purchased − spent` equals the real balance.
- `tier`: `pro` when the user has an active paid ManyMotions subscription (any plan), `max` for the top plan (Agency or equivalent), else `none`. `plan` is null when tier is `none`.
- `currentPeriodEnd` in ms since epoch, null when no subscription.

`GET /billing/plans` → `[{"tier":"pro","monthlyPriceUsd":29,"discountedMonthlyPriceUsd":null,"monthlyBudgetCredits":3000}, …]` (from the real ManyMotions plans; `monthlyBudgetCredits` = credits granted per month by that plan).

`POST /billing/checkout {"tier":"pro"}` → `{"url":"https://manymotions.com/…"}` (page where the user subscribes to that plan).
`POST /billing/topoff {"dollars":20}` → `{"url":"https://manymotions.com/…"}` (credit top-up page; $5–$1000).
`POST /billing/portal` → `{"url":"https://manymotions.com/…"}` (manage subscription / billing).
The app opens these URLs in the default browser (host allowlist: manymotions.com, www.manymotions.com, dev.manymotions.com, checkout.stripe.com, billing.stripe.com, whop.com).

`POST /feedback {"message","mayContact","appVersion","osVersion","email"?,"screenshotPngBase64"?}` → `{"ok":true}` (stored where website feedback goes; screenshot max 5 MB).

## 3. Uploads

`POST /uploads {"contentType":"video/mp4","filename":"clip.mp4","size":12345}` →
`{"uploadUrl":"https://…presigned…","method":"PUT","headers":{"Content-Type":"video/mp4"},"fileUrl":"https://…public-or-long-lived GET url…","expiresAt":1765000000000}`
App PUTs the raw bytes to `uploadUrl` with exactly `headers`, then uses `fileUrl` as the reference URL in generation params. Max 500 MB. `fileUrl` stays readable at least 7 days (`expiresAt` = when the app must re-upload).

## 4. Model catalogue

`GET /models?catalogVersion=4` → `[CatalogEntry]` using the app's existing `CatalogEntry` JSON shape (see `Sources/PalmierPro/Generation/Catalog/`) built from ManyMotions Media Forge models:
`id` (= ManyMotions model id the server understands in `/generations`), `kind` (`video|image|audio|upscale`), `displayName`, `providerIconKey`, `providerName`, `description`, `allowedEndpoints`, `responseShape`, `uiCapabilities`, pricing fields in **ManyMotions credits** (`creditsPerSecond`, `audioDiscountRate`, `creditsPerImage`, `qualities`, `audioPricing`, `creditsPerSecondUpscale`, `upscalePricing`), `paidOnly`.
The app's estimate (`CostEstimator`) must equal what `/generations` charges. Excluded: Higgsfield app-only models.

Optional caps (client note 14): `video.caps.sourceVideoModes`, `video.caps.targetLanguages`, `image.caps.supportsTransparentBackground`, `audio.caps.modes`, plus `audio.caps.minSeconds` / `maxSeconds` (source length). Today GPT Image entries carry `supportsTransparentBackground: true` (same price), no generator lists `sourceVideoModes` or `targetLanguages`.

### 4a. Cloud tools

Catalogue entries with ids `manymotions/…`, of the usual kinds, priced like every other entry (fields above):

| id | kind / caps | params the server reads | result |
|---|---|---|---|
| `manymotions/remove-object/video` | video, `requiresSourceVideo`, `supportsPrompt`, `maxSourceVideoSeconds: 5`, `maxReferenceVideos: 1` (`referenceTagNoun: "Mask"`), `creditsPerSecond {"":105}` | `sourceVideoURL`, `duration` (billing seconds), and either `prompt` (what to remove) or a mask video (white = remove) as `referenceVideoURLs[0]` or `maskURL` | video (mp4) |
| `manymotions/remove-background/video` | video, `requiresSourceVideo`, `supportsPrompt: false`, `maxSourceVideoSeconds: 30`, `{"":37.5}` | `sourceVideoURL`, `duration` | ProRes 4444 `.mov` with alpha, sound kept |
| `manymotions/smart-mask/video` | video, `requiresSourceVideo`, `supportsPrompt`, `maxSourceVideoSeconds: 60`, `{"":14.0625}` | `sourceVideoURL`, `duration`, `prompt` (what to track, comma-separated for several) | black-and-white mask video (white = object) |
| `manymotions/remove-object/image` | image, `supportsImageReference`, `maxImages: 1`, `creditsPerImage {"":5}` | `imageURLs[0]` = picture, and `prompt` or a mask as `imageURLs[1]` / `maskURL` | PNG |
| `manymotions/remove-background/image` | image, `supportsTransparentBackground`, `{"":13.5}` | `imageURLs[0]` | PNG with alpha |
| `manymotions/stem-separation` | audio, `category: "cleanup"`, `inputs: ["audio","video"]`, `modes: ["stem-separation"]`, `minSeconds 1`, `maxSeconds 600`, `audioPricing {"mode":"perSecond","rate":2.5}` | `mode: "stem-separation"`, `sourceURL` (audio or video), `durationSeconds` | `resultStems` roles `voice`, `music`, `sfx` |
| `manymotions/music-stems` | same, `minSeconds 10`, `rate 0.525` | same | `resultStems` roles `voice`, `drums`, `bass`, `other` |

Source-media tools charge the seconds the app sends (`duration` / `durationSeconds`); the server probes the file and answers 400 if it is longer by more than 1 s. `params.mode`, `params.targetLanguage` and `params.transparentBackground` are refused (400) on entries that do not list them.

## 5. Generations

`POST /generations {"model":"<catalog id>","params":{…BackendGenerationParams JSON exactly as the app encodes it…},"projectId":"<uuid>"?}` → `{"jobId":"<id>"}`
Charges credits up front (402 `insufficient_credits` if not enough), runs the job through Media Forge, refunds on failure.
`POST /generations/enhance {"sourceJobId"}` → `{"jobId"}` (re-run a `draft:true` video at full quality; may return 400 `invalid_request` if unsupported).
`GET /generations/<jobId>` →
`{"_id":"…","status":"queued|running|succeeded|failed","resultUrls":["https://…"],"errorMessage":null,"costCredits":120,"refundedCredits":0,"completedAt":1765000000000}`
Stem separation jobs also return `"resultStems":[{"role":"voice","url":"https://…"},{"role":"music","url":"https://…"},{"role":"sfx","url":"https://…"}]` (`resultUrls` = the same URLs in that order). Stem jobs take two provider passes and only advance while the app polls.
The app polls every 2 s while the job is active (backs off to 5 s after 2 minutes). Server must advance/refresh provider status on GET.
`GET /generations/activity?projectId=<uuid>` → `[{"id","kind":"generation|failed|refund","model","credits","createdAt"}]` newest first, max 200.

## 5a. Voices

`GET /voices?model=<audio model id>&query=&gender=female|male&language=en&page=1` (no auth needed, like `/models`) →
`{"voices":[{"id":"George","name":"George","gender":"male","language":"en","accent":"british","age":"middle_aged","description":"Warm, captivating storyteller","category":"premade","previewUrl":"https://…mp3"}],"hasMore":false}`
`id` is the value to send as `params.voice`. Every query word must appear in name, description, accent, gender or language; pages of 20, `page` 1-50. Unknown model → 400 `invalid_request`; a model without voices → empty list. Today: the 12 voices of `fal-ai/elevenlabs/tts/eleven-v3` (`supportsVoiceSearch` is not set: the catalogue's `voices` list stays the full set of accepted ids).

## 6. Agent (built-in chat)

`POST /agent/stream` with headers `Authorization`, `content-type: application/json`, `accept: text/event-stream`, optional `X-MM-Conversation-Id`, `X-MM-Project-Id`.
Body: an **Anthropic Messages API request** (model, max_tokens, stream:true, system, messages, tools, thinking?, output_config?) exactly as `AnthropicRequestBody.build` makes it.
Response: an **Anthropic Messages SSE stream** (`message_start`, `content_block_start/delta/stop` with `text_delta` and `input_json_delta` for tool_use, `message_delta` with `stop_reason` + usage, `message_stop`, `error`).
Server may run the model through any provider. Today (16 Dec 2026): the same backend as the online ManyMotions agents first, our Claude proxy (sonnet / opus / haiku; tools bridged as text and re-emitted as real `tool_use` blocks with ids `toolu_px_…`, one `input_json_delta` per tool, usage figures estimated), and Claude via fal OpenRouter chat-completions as the fallback when the proxy fails before answering. Thinking blocks are optional; neither backend sends any. The stream may contain `ping` events and SSE comment lines (`: backend=proxy|fal`); clients ignore both. Screenshots only reach the model on the turn whose user message carries them when the proxy serves the turn.
Models the app offers: `claude-sonnet-5` (default), `claude-opus-5`, `claude-haiku-5-5`. Billing, charged after each turn: proxy turns cost a flat 10 credits (the online Media Studio agent's price per iteration); fal turns cost the provider cost → credits at the ManyMotions agent rate; a turn that fails mid-stream on the proxy is not charged. 402 before starting if balance < 20 credits.
Errors before the stream starts use the JSON error envelope (with the proxy configured the stream starts at once, so a provider error then arrives as an SSE `error` event); errors mid-stream are an SSE `error` event `{"type":"error","error":{"type":"<code>","message":"…"}}`.

### 6a. Mimi
The agent is **Mimi**, the same assistant as the chat on the ManyMotions dashboard, with the same memory. The server prepends Mimi's persona and the user's name, plan, approximate credits and remembered facts to the app's `system` (the app's instructions follow unchanged). It also adds a server-side tool `remember_about_user` and strips it from the stream: the app never receives that tool_use, and a turn that only remembered ends with `stop_reason: "end_turn"`. Nothing changes in the request the app sends.
- `GET /mimi` → `{ "name": "Mimi", "firstName": "Ilai" | null, "facts": 3, "starters": ["Make a 15 s ad from my clips", …] }` (the panel's greeting; the app also has the starters built in).
- `GET /mimi/memory` → `{ "facts": ["…"] }` (oldest first, max 60).
- `POST /mimi/memory` `{ "fact": "Brand colours are teal and black" }` → `{ "result": "Saved." | "Already remembered.", "facts": 4 }`. 1-300 characters, 30 per minute.

## 7. Cloud transcription

`POST /transcriptions {"fileUrl","durationSeconds","languageMode":"auto|specific","language"?,"projectId"?}` → `{"jobId"}` (charged per minute, price in `GET /models` is not used; server returns 402 if short).
`GET /transcriptions/<id>` → `{"id","status":"queued|running|succeeded|failed","errorMessage"?,"resultUrl"?}`; `resultUrl` serves the app's `TranscriptionResult` JSON.

## 8. Samples (no auth)

`GET /samples` → `[{"slug","title","posterUrl"}]` (may be empty).
`GET /samples/resolve?slug=` → same shape as Palmier's `/v1/samples/resolve`.

## 9. Updates

Sparkle feed: `https://manymotions.com/mac/appcast.xml`. DMG: `https://manymotions.com/mac/download` → latest DMG. Source code (GPLv3 obligation): `https://manymotions.com/mac/source` → public repo.

## Client notes

Written by the Mac client (branch `manymotions`). Items marked **server** need a decision or change on the server side.

1. **server — Haiku model id.** `claude-haiku-5-5` is not an Anthropic model id. The app offers `claude-haiku-5-5` (Haiku 5.5) next to `claude-sonnet-5` (default) and `claude-opus-5`, and sends that id in the `/agent/stream` body. Please accept `claude-haiku-5-5` (or tell us the id to send).
2. **server — `/models` without a token.** The catalogue is fetched at launch (and every 10 min) before the user may be signed in. The app sends `Authorization` only when it has a key. Please serve `GET /models` without auth too, otherwise the model pickers stay empty until sign-in (the app refetches right after sign-in and sign-out).
3. **Agent request body.** Hosted turns send exactly `AnthropicRequestBody.build`: it always includes `thinking: {"type":"adaptive","display":"summarized"}` and `output_config: {"effort": "low|medium|high|xhigh|max"}`, plus `max_tokens: 64000`. The server must drop or translate fields its provider does not support. Extra headers sent with every agent request (all optional to read): `X-MM-Conversation-Id`, `X-MM-Trace-Id`, `X-MM-Span-Id`, `X-MM-Input-Message-Id`, `X-MM-Output-Message-Id`, `X-MM-Project-Id`, `X-MM-Agent-Telemetry` (`0`/`1`). The app refreshes `/account` after every agent turn.
4. **401 anywhere signs the app out.** Any `unauthenticated` response deletes the stored key and shows the sign-in UI, so a 401 must only mean "this key is invalid or revoked".
5. **Pasted code = the token.** The paste-code fallback stores the pasted string as the API key and calls `GET /account`; there is no `state` check on that path (only on the `manymotions://auth` callback).
6. **Connect page URL** is derived from the API base URL's origin: `<scheme>://<host>[:port]/mac/connect?state=…` (so a `http://localhost:3000/api/mac/v1` build opens `http://localhost:3000/mac/connect`).
7. **Generation polling.** `GET /generations/<id>` is polled every 2 s (5 s after 2 min) until `succeeded|failed`. A 404 `not_found` marks the placeholders failed; transport errors and 5xx keep polling; 401 stops polling and the job resumes on the next project open. `/account` is refreshed after submit and after the terminal status.
8. **Activity** (`/generations/activity`) is polled every 5 s while the Project Activity popover is open.
9. **Uploads.** `size` is the file size in bytes (integer). The app honours the returned `method` (default `PUT`) and sends exactly the returned `headers`. `expiresAt` is read as ms since epoch and the URL is reused until then.
10. **Transcriptions.** The app no longer sends Palmier's `"model":"cloud"` field; body is exactly `fileUrl`, `durationSeconds`, `languageMode`, `language` (only when `specific`), `projectId` (when known). Polled like generations; `resultUrl` is fetched without auth.
11. **Error codes.** Unknown `error.code` values are mapped by HTTP status (401 → unauthenticated, 402 → insufficient_credits, 403 → paid_plan_required, 404 → not_found, 429 → rate_limited, other 4xx → invalid_request, 5xx → internal). The `message` is shown to the user verbatim.
12. **Billing URL allowlist** in the app: manymotions.com, www.manymotions.com, dev.manymotions.com, checkout.stripe.com, billing.stripe.com, whop.com (https only). Any other host is refused.
13. **server — stem separation.** The app's Agent accepts `generate_audio` with `sourceClipId` (separate a timeline clip into voice, music, and effects). No catalogue audio model offers it yet, so the app answers "not available yet" without sending anything. To enable it: list a model whose `caps.modes` contains `"stem-separation"`, accept `params.mode: "stem-separation"` with `sourceURL` (the clip's visible span, uploaded by the app), and return one result URL per stem with its role, e.g. `resultStems: [{"role":"voice","url":…},{"role":"music","url":…},{"role":"sfx","url":…}]`. The app will then place each stem on its own audio track as one undoable step.
13a. **server — done (15/12/2026).** Two models offer `stem-separation`: `manymotions/stem-separation` (voice, music, sfx; listed first) and `manymotions/music-stems` (voice, drums, bass, other). Send `{"kind":"audio","mode":"stem-separation","sourceURL":…,"durationSeconds":…}`; read `resultStems`. See §4a and §5.
14. **server — new optional caps and params.** The catalogue may now carry `video.caps.sourceVideoModes` (e.g. `["edit","extend"]`), `video.caps.targetLanguages` (dubbing models), `image.caps.supportsTransparentBackground`, and `audio.caps.modes`. When the user picks them the app sends `params.mode` (video and audio), `params.targetLanguage` (video), and `params.transparentBackground` (image) in `POST /generations`. Models without these caps are refused in the app before any request.
14a. **server — done (15/12/2026).** The caps above are in the catalogue where a model supports them (§4 and §4a); the server refuses the params on models that do not list them. `GET /voices` is live (§5a).
15. **Client — voices, stems, cloud masks (batch 3b).** `search_voices` calls `GET /voices` (§5a) with `Authorization` only when signed in, and also lists the model's catalogue `voices` (untagged standard voices) on page 1 when no gender/language filter is set. A model counts as searchable when `caps.supportsVoiceSearch` is true or it lists `voices`; ids outside the catalogue `voices` list are accepted only when `supportsVoiceSearch` is explicitly true. A 404 or transport error is reported to the agent as `libraryUnavailable` with the standard voices still listed. `generate_audio` with `sourceClipId` now submits `{"kind":"audio","mode":"stem-separation","sourceURL","durationSeconds"}` (the clip's visible span, audio extracted from video), creates one placeholder per expected stem (3, or 4 for `manymotions/music-stems`), places each on its own audio track at the clip's start in one undo step, and names them from `resultStems` roles when the job finishes (falls back to `resultUrls` order). `manage_masks` `engine: "cloud"` runs `manymotions/smart-mask/video`: the clip's source span is exported at 720p, uploaded, submitted with `prompt`, `duration`, `sourceVideoDuration`, and `sourceVideoURL`, polled, and the returned black-and-white video becomes a normal mask version. A cloud mask never restarts by itself after the app reopens (it would charge again). The object/background removal entries are used through the generic `generate_video` / `generate_image` path with the catalogue caps (mask via the first reference).
