# ai.st

A clean, modular, pure-Smalltalk AI toolkit for Pharo (Pharo 12–15, tailored for our **Pharo Batteries** image with zero hard external dependencies).

It provides a zero-VM-coupling Smalltalk AI toolkit across four composable layers:
1. **Google [Gemini Decisions API](https://aistudio.google.com/docs/decisions-api)** (`POST /v1beta/decisions`) — evaluating up to **1,000 batched typed questions** (`noul`, `choice`, `score`) over shared multimodal input (text, JSON, images, `Form`/`Morph` screenshots, audio, video, PDFs) in a single forward pass with **zero output tokens** and calibrated probabilities, including single-pass top-$K$ semantic reranking (`GeminiDecisionReranker`).
2. **Embeddings & Local SIMD / SQLite Hybrid Vector Search** (`AI-Embeddings`, `AI-Gemini-Embeddings`) — `GeminiEmbeddingsClient` (`:embedContent` & `:batchEmbedContents`, defaulting to `gemini-embedding-001` at `768` dims), `AIVectorMath` (`FloatArrayPlugin` `dot:` + `MatrixVM` 4x4-tiled SIMD `primitiveGemmF32`), `AIMemoryEmbeddingStore`, and `AISQLiteEmbeddingStore` (IEEE-754 little-endian `Float32Array` BLOBs in `SQLitePlugin` + SHA-256 content-hash deduplication + FTS5 `bm25()` + Reciprocal Rank Fusion + Decisions reranking).
3. **Structured Extraction** (`AI-Structured`) — `AISchema` fluent JSON Schema DSL and order-preserving validator, `AIStructuredObjectMapper`, and `GeminiStructuredClient` (`:generateContent` with `responseJsonSchema`, defaulting to `gemini-3.5-flash-lite` and skipping thinking parts automatically).
4. **Batched `Collection` & Opt-In `LazySequence` Extensions** (`AI-Collections`, opt-in group `Lazy` / `AI-Lazy`) — `selectByDecision:threshold:`, `rejectByDecision:threshold:`, `groupedByDecision:criteria:`, `rerankedByDecision:top:`, `nearestByEmbeddingTo:top:`, `extractAllWithSchema:instructions:`, and `lazySelectByDecision:threshold:`.

---

## Package Structure (`BaselineOfAI`)

| Package | Group | Dependencies | Purpose |
| :--- | :--- | :--- | :--- |
| `AI-Core` | `Core` | *(none)* | Provider-agnostic HTTP transport (`AIHttpTransport default`: auto-selects `AIWebFetchHttpTransport` on WebAssembly and `AIZnHttpTransport` natively, plus `AIBlockHttpTransport` for offline tests), strict RFC 8259 JSON codecs (`AISimdJsonCodec` auto-selected on Batteries, `AIStonJsonCodec` + `AIStrictJsonReader` fallback), multimodal content blocks (`AITextContent`, `AIImageContent`, `AIAudioContent`, `AIVideoContent`, `AIDocumentContent`, `AIInputBuilder`, `AIGeminiContentCodec`), `AIUsage`, and structured error hierarchy (`AIError`, `AIConfigurationError`, `AIValidationError`, `AIHttpError`, `AISafetyError`, `AIResponseFormatError`). |
| `AI-Gemini-Decisions` | `Gemini-Decisions` | `AI-Core` | Composable rubric DSL (`GeminiDecisionRubric`), typed questions (`GeminiYesNoQuestion`, `GeminiChoiceQuestion`, `GeminiScoreQuestion`), calibrated answers (`GeminiYesNoAnswer`, `GeminiChoiceAnswer`, `GeminiScoreAnswer`) with Smalltalk control-flow helpers, isolated `v1beta/decisions` wire codec (`GeminiDecisionsCodec`), stateless client (`GeminiDecisionsClient`), and single-request batched top-$K$ reranker (`GeminiDecisionReranker`). |
| `AI-Embeddings` | `Embeddings` | `AI-Core` | SIMD `Float32Array` cosine math (`AIVectorMath`: `FloatArrayPlugin` `dot:` + `MatrixVM` 4×4-tiled `primitiveGemmF32`), column-major `AIMemoryEmbeddingStore`, and persistent `AISQLiteEmbeddingStore` (SQLite BLOBs + FTS5 `bm25()` + Reciprocal Rank Fusion + 1-pass Decisions reranking). |
| `AI-Gemini-Embeddings` | `Gemini-Embeddings` | `AI-Core`, `AI-Embeddings` | `GeminiEmbeddingsClient` and `GeminiEmbeddingsCodec` (`:embedContent` & `:batchEmbedContents`, defaulting to `gemini-embedding-001` at `768` dims, with `gemini-embedding-2` task prefix formatting). |
| `AI-Structured` | `Structured` | `AI-Core` | `AISchema` JSON Schema builder/validator (`forClass:` `<aiField:...>` pragmas), safe `AIStructuredObjectMapper`, and `GeminiStructuredClient` (`:generateContent` with `responseJsonSchema`, defaulting to `gemini-3.5-flash-lite`). |
| `AI-Collections` | `Collections` | `AI-Gemini-Decisions`, `AI-Gemini-Embeddings`, `AI-Structured` | Single-pass batched `Collection` extensions (`selectByDecision:threshold:`, `rejectByDecision:threshold:`, `groupedByDecision:criteria:`, `rerankedByDecision:top:`, `nearestByEmbeddingTo:top:`, `extractAllWithSchema:instructions:`). |
| `AI-Lazy` | `Lazy` *(opt-in)* | `AI-Collections`, `lazy.st` | Chunked batch-lazy `LazySequence` stages (`lazySelectByDecision:threshold:`, `lazyRejectByDecision:threshold:`, `lazyExtractWithSchema:instructions:`). |
| `AI-Gemini-Decisions-UI` & `AI-Toolkit-UI` | `UI` | `AI-Collections` | `Form` / `Morph` PNG multimodal bridges and Spec2 Inspector calibrated probability-bar, hybrid similarity-bar, embedding store, and structured-extraction views. |
| `AI-*-Tests` | `Tests`, `headless`, `Lazy` | *(matching runtime)* | Offline SUnit suites verifying all codecs, vector math, SQLite atomicity/reopen, JSON Schema validation, object mapping, batched `Collection`/`LazySequence` operators, and Spec2 UI views across Pharo 12–15. |

### Batteries Integration
- **JSON**: `AIJsonCodec default` automatically uses **`SimdJSON`** (`AISimdJsonCodec`) when loaded with an active backend in a Batteries image, and falls back seamlessly to built-in `STONJSON` (`AIStonJsonCodec`) on stock Pharo.
- **Native & WebAssembly**: `AIHttpTransport default` resolves dynamically on each call — automatically selecting **`AIWebFetchHttpTransport`** (via `WebFetchPlugin` / browser `fetch()`, zero `WebFetchZinc install` needed!) when running on WebAssembly, and **`AIZnHttpTransport`** (`ZnClient`) on native VMs. Because the Gemini Decisions API allows direct CORS `POST` with `x-goog-api-key`, all query types work straight from the browser Batteries image once you configure `GeminiDecisionsClient default apiKey: '...'`. For offline testing or custom proxies, inject an `AIBlockHttpTransport`.
- **Headless / Server / Wasm**: load group `'headless'` to get `AI-Core`, `AI-Gemini-Decisions`, and all non-UI tests with zero Spec2/Morphic UI dependencies.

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

Set `GEMINI_API_KEY` in your environment (or pass an explicit key via `GeminiDecisionsClient withApiKey: '...'`).

### 1. Reusable Composable Rubric & Calibrated Control Flow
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

(result at: #queue)
	minConfidence: 0.75
	route: {
		#replacements -> [ 'Route to replacements' ].
		#billing      -> [ 'Route to billing' ] }
	otherwise: [ 'Route to human triage' ].

(result at: #urgency) normalizedScore. "0.0 to 1.0"
```

### 2. Multimodal Inputs (`Form`, `Morph`, PDF, Audio, Video, Structured JSON)
```smalltalk
input := AIInputBuilder build: [ :b |
	b
		jsonLine: (OrderedDictionary new at: 'order_id' put: 8821; yourself);
		line: 'UI screenshot attached:';
		morph: World resolution: 'low' ].

answer := GeminiDecisionsClient default
	yesNo: 'Does the screenshot show an overlapping dialog or clipped text?'
	on: input.
```

### 3. Single-Pass Batched Top-K Semantic Reranking (e.g. `fzf.st` candidates)
Evaluates up to 1,000 candidates in **one single API call** instead of looping per item:
```smalltalk
ranked := GeminiDecisionsClient default reranker
	rank: topCandidates
	query: 'Smith-Waterman fuzzy search'
	using: [ :each | each printString ].

ranked first candidate.
ranked first score.
```

### 4. 100% Offline Testing with `AIBlockHttpTransport`
```smalltalk
transport := AIBlockHttpTransport returningJson:
	'{"answers":{"ok":{"type":"noul","noul":0.97,"confidence":0.97}}}'.

client := (GeminiDecisionsClient withApiKey: 'offline-test')
	transport: transport;
	yourself.

(client yesNo: 'Is this valid?' on: 'sample') probability. "0.97"
```

---

## Visual Gallery & Runnable Examples

Every query type (`noul`, `choice`, `score`, batched multi-question, single-pass reranker, image/`Form`/`Morph`, PDF, audio/video, and live Chromium WebAssembly) is documented with live screenshots in [**docs/gallery.md**](docs/gallery.md) and packaged as executable offline/live `<example>` methods in `GeminiDecisionsExamples`:

```smalltalk
GeminiDecisionsExamples multiQuestionBatchExample inspect.
GeminiDecisionsExamples rerankerExample inspect.
GeminiDecisionsExamples multimodalImageExample inspect.
GeminiDecisionsExamples wasmBrowserExample inspect.
```

![Multi-question GeminiDecisionRubric and calibrated Spec2 Inspector](docs/images/ai-decisions-overview.png)

![Embeddings + SQLite FTS5 BM25 Hybrid Vector Search & SIMD Cosine Inspector](docs/images/ai-embeddings-hybrid-inspector.png)

![Schema-Constrained Structured JSON Extraction & Hydrated Smalltalk Objects](docs/images/ai-structured-extraction-inspector.png)

![Live Chromium WebAssembly execution via AIWebFetchHttpTransport](docs/images/ai-query-wasm-browser.png)

---

## License

MIT — see [LICENSE](LICENSE).
