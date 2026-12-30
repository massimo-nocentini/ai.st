# `ai.st` — Complete Smalltalk AI & Live MCP Visual Gallery

Every capability across **`ai.st`** and its zero-coupling two-way bridge to [**`mcp.st`**](https://github.com/massimo-nocentini/mcp.st), rendered live at `1920×1080` in Pharo 15 Batteries (**ModernMorphic**, **Noto Sans / Noto Sans Mono**, **Material Symbols**).

---

## Part I — 8-Scene Toolkit Showcase (Native & Browser WebAssembly, `ModernMorphic` Light Theme)

### 1. Calibrated Gemini Decisions API (`noul` / `choice` / `score`) & Multimodal Inputs
Evaluates 6 typed rubric questions in **one 0-output-token HTTP request** over multimodal content (`JSON` + text + live Pharo `Form` / `Morph` PNGs, PDFs, audio, and video), inspected via the custom Spec2 `Decisions` and `Distribution` probability-bar tabs:

![1. Gemini Decisions API & Multimodal Inputs](images/gallery-01-decisions-and-multimodal.png)

---

### 2. Embeddings, SIMD `Float32Array` & SQLite FTS5 Hybrid RRF Vector Search
Zero-external-DB local vector store combining SHA-256 incremental `:batchEmbedContents` syncing (`gemini-embedding-001`), column-major `Float32Array` SIMD cosine similarity (`MatrixVM` `primitiveGemmF32` & `FloatArrayPlugin` `dot:`), SQLite FTS5 `bm25()` lexical search, Reciprocal Rank Fusion ($k = 60$), and single-pass `GeminiDecisionReranker` reranking:

![2. Embeddings + SIMD Float32Array & SQLite FTS5 Hybrid Search](images/gallery-02-embeddings-hybrid-search.png)

---

### 3. Schema-Constrained Structured JSON Extraction & Smalltalk Hydration
Derives strict JSON Schema from Smalltalk classes (`AISchema forClass:`) or fluent `AISchema` builders, invokes `:generateContent` (`gemini-3.5-flash-lite`) with `responseJsonSchema`, validates via `SimdJSON`, and hydrates directly into Smalltalk domain objects (`AIStructuredObjectMapper`):

![3. Schema-Constrained Structured JSON Extraction](images/gallery-03-structured-extraction.png)

---

### 4. Idiomatic `Collection` & Early-Stopping `LazySequence` AI Pipelines
Smalltalk-native batched collection operators (`selectByDecision:threshold:`, `rejectByDecision:threshold:`, `groupedByDecision:criteria:`, `rerankedByDecision:top:`, `nearestByEmbeddingTo:top:`, `extractAllWithSchema:instructions:`) and early-stopping `lazy.st` cursor stages (`lazySelectByDecision:threshold:`, `lazyExtractWithSchema:instructions:`):

![4. Idiomatic Collection & LazySequence AI Pipelines](images/gallery-04-collections-and-lazy-pipelines.png)

---

### 5. Two-Way Model Context Protocol Server, Client & Workbench ([`mcp.st`](https://github.com/massimo-nocentini/mcp.st))
Dual-protocol MCP (`2026-07-28` stateless `server/discover` & `2025-11-25` stateful sessions) over Streamable HTTP (`127.0.0.1` + Bearer auth) and non-blocking POSIX `TFWorker` / `LibUV` stdio pipes, with `MCPWorkbenchPresenter` (`Tools -> MCP Server Workbench`) inspecting live JSON-RPC 2.0 traffic and the 11 annotated Pharo tools:

![5. Two-Way Model Context Protocol Workbench](images/gallery-05-two-way-mcp-workbench.png)

---

### 6. Multi-Turn In-Image Gemini Chat & Consent-Gated Live Pharo MCP Agent
`AIChatPresenter` (`Tools -> Gemini Live Image Chat`) driving a live multi-turn session with verbatim `thoughtSignature` echoing — hot-compiling `AIVectorMath class>>#cosineDistanceBetween:and:`, defining and running an SUnit `TestCase` in-image (`1/1 passed`), evaluating a live `AIMemoryEmbeddingStore` `Float32Array` SIMD query (`obj_1`), inspecting its live heap slots (`pharo_inspect`), and pausing on the spoof-proof non-modal inline `Approve` / `Deny` consent bar:

![6. In-Image Gemini Live Image Chat & MCP Agent](images/gallery-06-gemini-live-image-chat.png)

---

### 7. Browser WebAssembly (`world.html` + `pharo-web.wasm`): Live Image Chat & Hybrid Remote + In-Image MCP
Captured live inside Chromium running `world.html` (`pharo-web.wasm`). `AIChatPresenter` sends real browser CORS `fetch()` calls via `AIWebFetchHttpTransport`, bridging **both** a remote Streamable HTTP `MCPClient` (`MCPStreamableHttpClientTransport` via `WebFetch` calling `wasm_runtime_docs`) and the in-image `MCPPharoServer` (`MCPLoopbackTransport`) — hot-compiling `AIWebFetchHttpTransport class>>#wasmRuntimeBadge`, defining and running `AIWasmLiveAgentTest` SUnit live in WebAssembly (`1/1 passed` in `2 ms`), inspecting live Wasm heap handle `obj_1`, and pausing Turn 3 on the inline `Approve` / `Deny` consent bar:

![7. Browser WebAssembly Live Image Chat & Hybrid MCP](images/gallery-07-wasm-live-image-chat-mcp.png)

---

### 8. Browser WebAssembly (`world.html` + `pharo-web.wasm`): Wasm SQLite FTS5, SIMD128 Vector Search & Structured Extraction
Captured live inside Chromium `world.html` (`pharo-web.wasm`). `AISQLiteEmbeddingStore memory` combines `:batchEmbedContents` over `AIWebFetchHttpTransport`, in-Wasm `SQLitePlugin` FTS5 `bm25()`, Wasm SIMD128 `Float32Array` cosine (`MatrixVM` / `FloatArrayPlugin`), RRF, single-pass `/v1beta/decisions` reranking, and portable `store exportBytes` (`32,768` bytes), alongside `GeminiStructuredClient` + Wasm `SimdJSONPlugin` hydrating `AISampleBugDiagnosis`:

![8. Browser WebAssembly SQLite FTS5, SIMD128 & Structured Extraction](images/gallery-08-wasm-sqlite-simd-and-structured.png)

---

## Part II — Detailed Gemini Decisions API & WebAssembly Gallery

All runnable Smalltalk chunks below are packaged as executable `<example>` methods on [`GeminiDecisionsExamples`](../src/AI-Gemini-Decisions-UI/GeminiDecisionsExamples.class.st).

### 1. Yes / No (`noul`) Query
Evaluates a binary statement with optional `trueDescription:` / `falseDescription:` criteria, returning calibrated `probability` (`[0.0, 1.0]`), `probabilityNo`, `confidence`, and symmetric threshold branching (`threshold:ifTrue:ifFalse:ifUncertain:`):

```smalltalk
GeminiDecisionsExamples yesNoExample inspect.
```

![Yes/No (noul) Query](images/ai-query-noul.png)

---

### 2. Closed-Set Single Select (`choice`) Query
Selects one option from 2–255 mutually exclusive criteria, returning a normalized probability distribution summing to `1.0` sorted descending and confidence-guarded semantic routing (`minConfidence:route:otherwise:`):

```smalltalk
GeminiDecisionsExamples choiceExample inspect.
```

![Single-Select (choice) Query](images/ai-query-choice.png)

---

### 3. Ordered Rubric Scale (`score`) Query
Rates input across 2–255 ordered rubric levels (`0..K-1`), returning probability-weighted expected `score`, `normalizedScore` (`[0, 1]`), `bestLevelIndex`, `bestLevelDescription`, `highestLevelProbability`, and Gemini Decision 2 spread-aware `confidence`:

```smalltalk
GeminiDecisionsExamples scoreExample inspect.
```

![Ordered Rubric (score) Query](images/ai-query-score.png)

---

### 4. Multi-Question Batched Query & Typed Answer Inspectors
Evaluates up to 1,000 independent mixed questions (`noul`, `choice`, `score`) in **one forward pass** over shared input (`AIInputBuilder` with `jsonLine:` + `line:`), with **0 output tokens**:

```smalltalk
resp := GeminiDecisionsExamples multiQuestionBatchExample.
resp inspect.
(resp at: #is_defect) inspect.
(resp at: #next_action) inspect.
(resp at: #churn_risk) inspect.
```

![Multi-Question Batched Query](images/ai-decisions-overview.png)

![Typed Answer Inspectors (Probability, Distribution, Rubric)](images/ai-decisions-inspectors.png)

---

### 5. Single-Pass Batched Top-K Semantic Reranker (`GeminiDecisionReranker`)
Scores and sorts up to 1,000 candidates (such as top-K `fzf.st` matches) in **1 single API call** instead of looping per item:

```smalltalk
ranked := GeminiDecisionsExamples rerankerExample.
ranked inspect.
ranked first answer inspect.
```

![Single-Pass Batched Reranker (Modern Dark)](images/ai-decisions-reranker-dark.png)

---

### 6. Multimodal Image / Pharo `Form` & `Morph` Query
Sends local images, URLs, or live Pharo `Form` / `Morph` screenshots (`World asAIImageContentWithResolution: 'medium'`, PNG-encoded automatically) with `low` / `medium` / `high` / `ultra_high` resolution control:

```smalltalk
GeminiDecisionsExamples multimodalImageExample inspect.
```

![Multimodal Image / Form / Morph Query](images/ai-query-multimodal-image.png)

---

### 7. Multimodal PDF Document Query (`application/pdf`)
Evaluates PDFs (up to 50 MB inline or via Files API URI) across text, tables, charts, and layout with `resolution: 'low'` and `contentLayers:` token controls:

```smalltalk
GeminiDecisionsExamples multimodalPdfExample inspect.
```

![Multimodal PDF Document Query](images/ai-query-multimodal-pdf.png)

---

### 8. Multimodal Audio & Video Queries (`audio/*`, `video/*`, YouTube)
Evaluates speech tone/topic directly from audio without transcription, and compares HTTPS MP4 clips and public YouTube URLs in a single request:

```smalltalk
GeminiDecisionsExamples multimodalAudioExample inspect.
GeminiDecisionsExamples multimodalVideoComparisonExample inspect.
```

![Multimodal Audio & Video Queries](images/ai-query-multimodal-audio-video.png)

---

### 9. Live WebAssembly Execution in Chromium (`world.html` + `AIWebFetchHttpTransport`)
Captured directly from headless Chromium running `pharo-web.wasm` (`world.html`). `GeminiDecisionsClient` automatically selects `AIWebFetchHttpTransport` (zero `WebFetchZinc install` needed), sends a real `POST https://generativelanguage.googleapis.com/v1beta/decisions` through `WebFetchPlugin` and browser `fetch()`, and renders the calibrated `GeminiDecisionResponse` Inspector inside the Wasm canvas:

```smalltalk
GeminiDecisionsExamples wasmBrowserExample inspect.
```

![Live Chromium WebAssembly Execution](images/ai-query-wasm-browser.png)
