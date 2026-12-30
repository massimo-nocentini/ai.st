# ai.st

A clean, modular, pure-Smalltalk AI toolkit for Pharo (Pharo 12–15, native and WebAssembly, tailored for **Pharo Batteries** with zero hard external Metacello dependencies and zero C VM coupling).

It provides five composable layers:
1. **Google [Gemini Decisions API](https://aistudio.google.com/docs/decisions-api)** (`POST /v1beta/decisions`) — evaluating up to **1,000 batched typed questions** (`noul`, `choice`, `score`) over shared multimodal input (text, JSON, images, `Form`/`Morph` screenshots, audio, video, PDFs) in a single forward pass with **zero output tokens** and calibrated probabilities, including single-pass top-$K$ semantic reranking (`GeminiDecisionReranker`).
2. **Embeddings & Local SIMD / SQLite Hybrid Vector Search** (`AI-Embeddings`, `AI-Gemini-Embeddings`) — `GeminiEmbeddingsClient` (`:embedContent` & `:batchEmbedContents`, defaulting to `gemini-embedding-001` at `768` dims), `AIVectorMath` (`FloatArrayPlugin` `dot:` + `MatrixVM` 4×4-tiled SIMD `primitiveGemmF32`), `AIMemoryEmbeddingStore`, and `AISQLiteEmbeddingStore` (IEEE-754 little-endian `Float32Array` BLOBs in `SQLitePlugin` + SHA-256 content-hash deduplication + FTS5 `bm25()` + Reciprocal Rank Fusion + Decisions reranking).
3. **Structured Extraction** (`AI-Structured`) — `AISchema` fluent JSON Schema DSL and order-preserving validator, `AIStructuredObjectMapper`, and `GeminiStructuredClient` (`:generateContent` with `responseJsonSchema`, defaulting to `gemini-3.5-flash-lite` and skipping thinking parts automatically).
4. **Batched `Collection` & Opt-In `LazySequence` Extensions** (`AI-Collections`, opt-in group `Lazy` / `AI-Lazy`) — `selectByDecision:threshold:`, `rejectByDecision:threshold:`, `groupedByDecision:criteria:`, `rerankedByDecision:top:`, `nearestByEmbeddingTo:top:`, `extractAllWithSchema:instructions:`, and `lazySelectByDecision:threshold:`.
5. **Multi-Turn Gemini Chat & Consent-Gated Live Pharo MCP Agent** (`AI-Gemini-Chat`, `AI-Gemini-Chat-UI`) — `GeminiChatClient`, `GeminiChatSession`, `AIToolRegistry`, `AIMcpToolBridge`, and Spec2 `AIChatPresenter` (`Tools -> Gemini Live Image Chat`), preserving Gemini 3.x/4.x `thoughtSignature` tokens verbatim, supporting multimodal `functionResponse.parts` (`pharo_screenshot` PNGs), local `AISchema` tools, and zero-dependency dynamic bridging to [**`mcp.st`**](https://github.com/massimo-nocentini/mcp.st) (`MCPPharoServer` in-image loopback and external stdio/HTTP `MCPClient` servers) with fail-closed non-modal inline user consent.

![In-Image Gemini Live Image Chat & MCP Agent](docs/images/gallery-06-gemini-live-image-chat.png)

---

## Package Structure (`BaselineOfAI`)

| Package | Group | Dependencies | Purpose |
| :--- | :--- | :--- | :--- |
| `AI-Core` | `Core` | *(none)* | Provider-agnostic HTTP transport (`AIHttpTransport default`: auto-selects `AIWebFetchHttpTransport` on WebAssembly and `AIZnHttpTransport` natively, plus `AIBlockHttpTransport` for offline tests), strict RFC 8259 JSON codecs (`AISimdJsonCodec` auto-selected on Batteries, `AIStonJsonCodec` + `AIStrictJsonReader` fallback), multimodal content blocks (`AITextContent`, `AIImageContent`, `AIAudioContent`, `AIVideoContent`, `AIDocumentContent`, `AIInputBuilder`, `AIGeminiContentCodec`), `AIUsage`, and structured error hierarchy (`AIError`, `AIConfigurationError`, `AIValidationError`, `AIHttpError`, `AISafetyError`, `AIResponseFormatError`). |
| `AI-Gemini-Decisions` | `Gemini-Decisions` | `AI-Core` | Composable rubric DSL (`GeminiDecisionRubric`), typed questions (`GeminiYesNoQuestion`, `GeminiChoiceQuestion`, `GeminiScoreQuestion`), calibrated answers (`GeminiYesNoAnswer`, `GeminiChoiceAnswer`, `GeminiScoreAnswer`) with Smalltalk control-flow helpers, isolated `v1beta/decisions` wire codec (`GeminiDecisionsCodec`), stateless client (`GeminiDecisionsClient`), and single-request batched top-$K$ reranker (`GeminiDecisionReranker`). |
| `AI-Embeddings` | `Embeddings` | `AI-Core` | SIMD `Float32Array` cosine math (`AIVectorMath`: `FloatArrayPlugin` `dot:` + `MatrixVM` 4×4-tiled `primitiveGemmF32`), column-major `AIMemoryEmbeddingStore`, and persistent `AISQLiteEmbeddingStore` (SQLite BLOBs + FTS5 `bm25()` + Reciprocal Rank Fusion + 1-pass Decisions reranking). |
| `AI-Gemini-Embeddings` | `Gemini-Embeddings` | `AI-Core`, `AI-Embeddings` | `GeminiEmbeddingsClient` and `GeminiEmbeddingsCodec` (`:embedContent` & `:batchEmbedContents`, defaulting to `gemini-embedding-001` at `768` dims, with `gemini-embedding-2` task prefix formatting). |
| `AI-Structured` | `Structured` | `AI-Core` | `AISchema` JSON Schema builder/validator (`forClass:` `<aiField:...>` pragmas), safe `AIStructuredObjectMapper`, and `GeminiStructuredClient` (`:generateContent` with `responseJsonSchema`, defaulting to `gemini-3.5-flash-lite`). |
| `AI-Gemini-Chat` | `Gemini-Chat`, `headless` | `AI-Core`, `AI-Structured` | Multi-turn `:generateContent` chat & function-calling agent loop (`GeminiChatClient`, `GeminiChatSession`, `GeminiChatCodec`, `GeminiChatMessage`, `AIToolRegistry`, `AIMcpToolBridge`, `AIJsonValueSanitizer`) with verbatim `thoughtSignature` echoing, multimodal tool outputs, per-round atomic history commit, isolated turn-worker cancellation, and fail-closed tool consent. |
| `AI-Collections` | `Collections` | `AI-Gemini-Decisions`, `AI-Gemini-Embeddings`, `AI-Structured` | Single-pass batched `Collection` extensions (`selectByDecision:threshold:`, `rejectByDecision:threshold:`, `groupedByDecision:criteria:`, `rerankedByDecision:top:`, `nearestByEmbeddingTo:top:`, `extractAllWithSchema:instructions:`). |
| `AI-Lazy` | `Lazy` *(opt-in)* | `AI-Collections`, `lazy.st` | Chunked batch-lazy `LazySequence` stages (`lazySelectByDecision:threshold:`, `lazyRejectByDecision:threshold:`, `lazyExtractWithSchema:instructions:`). |
| `AI-Gemini-Decisions-UI`, `AI-Toolkit-UI` & `AI-Gemini-Chat-UI` | `UI` | `AI-Collections`, `AI-Gemini-Chat` | `Form` / `Morph` PNG multimodal bridges, Spec2 `AIChatPresenter` (`Tools -> Gemini Live Image Chat`) with inline non-modal `Approve`/`Deny` consent bar & vector `GeminiChatStatusPillRenderer` badges, and Spec2 Inspector views for decisions, embeddings, structured extraction, and chat sessions. |
| `AI-*-Tests` | `Tests`, `headless`, `Lazy` | *(matching runtime)* | Offline SUnit suites verifying all codecs (`AIStonJsonCodec` & `AISimdJsonCodec` parity), vector math, SQLite atomicity, JSON Schema validation, multi-turn chat/MCP function calling, cancellation races, batched `Collection`/`LazySequence` operators, and Spec2 UI views across Pharo 12–15. |

### Batteries Integration
- **JSON**: `AIJsonCodec default` automatically uses **`SimdJSON`** (`AISimdJsonCodec`) when loaded with an active backend in a Batteries image, and falls back seamlessly to built-in `STONJSON` (`AIStonJsonCodec`) on stock Pharo.
- **Native & WebAssembly (`91/91` SUnit tests passing directly on `pharo.wasm`)**: `AIHttpTransport default` resolves dynamically on each call — automatically selecting **`AIWebFetchHttpTransport`** (via `WebFetchPlugin` / browser `fetch()`, zero `WebFetchZinc install` needed!) when running on WebAssembly, and **`AIZnHttpTransport`** (`ZnClient`) on native VMs. Inside `pharo-web.wasm` (`world.html`), all five `ai.st` layers run with Wasm SIMD128 (`SimdJSONPlugin`, `FloatArrayPlugin`, `MatrixVM`), in-Wasm `SQLitePlugin` FTS5 + `exportBytes`/`fromBytes`, in-image `MCPPharoServer` (`MCPLoopbackTransport`), and outbound CORS `MCPStreamableHttpClientTransport` (`WebFetch`).
- **Headless / Server / Wasm**: load group `'headless'` to get `AI-Core`, `AI-Gemini-Decisions`, `AI-Embeddings`, `AI-Gemini-Embeddings`, `AI-Structured`, `AI-Collections`, `AI-Gemini-Chat`, and all non-UI tests with zero Spec2/Morphic UI dependencies.

---

## Installation

### Full (Desktop / Batteries)
```smalltalk
Metacello new
	baseline: 'AI';
	repository: 'github://massimo-nocentini/ai.st:master/src';
	load.
```

### Headless (Zero UI Dependencies)
```smalltalk
Metacello new
	baseline: 'AI';
	repository: 'github://massimo-nocentini/ai.st:master/src';
	load: 'headless'.
```

---

## Quickstart

Set `GEMINI_API_KEY` in your environment (or pass an explicit key via `withApiKey: '...'`).

### 1. Multi-Turn Live Image Chat & MCP Agent (`AIChatPresenter` / `GeminiChatSession`)
```smalltalk
"Open the interactive Spec2 chat workbench (World Menu -> Tools -> Gemini Live Image Chat):"
AIChatPresenter open.

"Or script a consent-gated live Pharo MCP agent session (requires mcp.st loaded):"
session := GeminiChatSession forLivePharoWithProfile: #development.
session toolApprovalBlock: [ :call :decl |
	decl isReadOnly or: [ call toolName = 'pharo_run_tests' ] ].

answer := session send:
	'Search for AIVectorMath, inspect its methods, and run AI-Embeddings-Tests in-image.'.
```

### 2. Reusable Composable Rubric & Calibrated Control Flow (`GeminiDecisionsClient`)
```smalltalk
rubric := GeminiDecisionRubric new
	yesNo: #is_damaged instructions: 'Did the item arrive damaged?';
	choose: #queue instructions: 'Which support queue?' criteria: {
		#billing      -> 'Payment, invoice, or refund questions.'.
		#replacements -> 'Damaged, missing, or wrong items.'.
		#general      -> 'Product questions and account updates.' };
	score: #urgency instructions: 'Customer urgency' rubric: #(
		'Routine question'
		'Needs timely follow-up'
		'Blocking or time-critical' );
	yourself.

result := GeminiDecisionsClient default
	evaluate: rubric
	on: 'The blue mug I ordered on Monday arrived cracked on Wednesday.'.

(result at: #is_damaged)
	threshold: 0.85
	ifTrue: [ 'Open replacement' ]
	ifFalse: [ 'Close as non-damaged' ]
	ifUncertain: [ 'Escalate to human review' ].
```

### 3. Embeddings + Local SQLite FTS5 Hybrid Vector Search & Reranking
```smalltalk
store := AISQLiteEmbeddingStore open: 'pharo-docs.sqlite'.
store indexAll: architectureDocs key: #first text: #second metadata: nil.

matches := store
	hybridSearchAndRerank: 'Float32Array SIMD cosine FTS5'
	candidates: 20
	top: 4.
```

### 4. Schema-Constrained Structured Extraction & Batched `Collection` Pipelines
```smalltalk
schema := AISchema forClass: AISampleBugDiagnosis.
diagnosis := GeminiStructuredClient default
	extract: schema
	as: AISampleBugDiagnosis
	instructions: 'Extract affected VM subsystem, severity, and stack frame count.'
	on: 'Crash in SpurPlanningCompactor>>#forwardMobileObjects (14 stack frames).'.

regressions := vmIssues
	selectByDecision: 'Is this a reproducible VM memory or JIT regression?'
	threshold: 0.85.
```

---

## Visual Gallery & Runnable Examples

Every feature pillar and multimodal query type is documented with `1920×1080` live screenshots in [**docs/gallery.md**](docs/gallery.md):

![1. Gemini Decisions API & Multimodal Inputs](docs/images/gallery-01-decisions-and-multimodal.png)

![2. Embeddings + SQLite FTS5 BM25 Hybrid Vector Search & SIMD Cosine Inspector](docs/images/gallery-02-embeddings-hybrid-search.png)

![3. Schema-Constrained Structured JSON Extraction & Hydrated Smalltalk Objects](docs/images/gallery-03-structured-extraction.png)

![4. Idiomatic Collection & LazySequence AI Pipelines](docs/images/gallery-04-collections-and-lazy-pipelines.png)

![5. Browser WebAssembly Live Image Chat & Hybrid Remote + In-Image MCP](docs/images/gallery-07-wasm-live-image-chat-mcp.png)

![6. Browser WebAssembly SQLite FTS5, SIMD128 Vector Search & Structured Extraction](docs/images/gallery-08-wasm-sqlite-simd-and-structured.png)

---

## License

MIT — see [LICENSE](LICENSE).
