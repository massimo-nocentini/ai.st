# `ai.st` — Complete Gemini Decisions API Query & UI Gallery

Every query type, multimodal input modality, and runtime environment supported by `POST https://generativelanguage.googleapis.com/v1beta/decisions`, rendered live in Pharo 15 Batteries (**ModernMorphic** Light & Dark, **Noto Sans / Noto Sans Mono**, **Material Symbols**).

All runnable Smalltalk chunks below are also packaged as executable `<example>` methods on [`GeminiDecisionsExamples`](../src/AI-Gemini-Decisions-UI/GeminiDecisionsExamples.class.st).

---

## 1. Yes / No (`noul`) Query
Evaluates a binary statement with optional `trueDescription:` / `falseDescription:` criteria, returning calibrated `probability` (`[0.0, 1.0]`), `probabilityNo`, `confidence`, and symmetric threshold branching (`threshold:ifTrue:ifFalse:ifUncertain:`):

```smalltalk
GeminiDecisionsExamples yesNoExample inspect.
```

![Yes/No (noul) Query](images/ai-query-noul.png)

---

## 2. Closed-Set Single Select (`choice`) Query
Selects one option from 2–255 mutually exclusive criteria, returning a normalized probability distribution summing to `1.0` sorted descending and confidence-guarded semantic routing (`minConfidence:route:otherwise:`):

```smalltalk
GeminiDecisionsExamples choiceExample inspect.
```

![Single-Select (choice) Query](images/ai-query-choice.png)

---

## 3. Ordered Rubric Scale (`score`) Query
Rates input across 2–255 ordered rubric levels (`0..K-1`), returning probability-weighted expected `score`, `normalizedScore` (`[0, 1]`), `bestLevelIndex`, `bestLevelDescription`, `highestLevelProbability`, and Gemini Decision 2 spread-aware `confidence`:

```smalltalk
GeminiDecisionsExamples scoreExample inspect.
```

![Ordered Rubric (score) Query](images/ai-query-score.png)

---

## 4. Multi-Question Batched Query & Typed Answer Inspectors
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

## 5. Single-Pass Batched Top-K Semantic Reranker (`GeminiDecisionReranker`)
Scores and sorts up to 1,000 candidates (such as top-K `fzf.st` matches) in **1 single API call** instead of looping per item:

```smalltalk
ranked := GeminiDecisionsExamples rerankerExample.
ranked inspect.
ranked first answer inspect.
```

![Single-Pass Batched Reranker (Modern Dark)](images/ai-decisions-reranker-dark.png)

---

## 6. Multimodal Image / Pharo `Form` & `Morph` Query
Sends local images, URLs, or live Pharo `Form` / `Morph` screenshots (`World asAIImageContentWithResolution: 'medium'`, PNG-encoded automatically) with `low` / `medium` / `high` / `ultra_high` resolution control:

```smalltalk
GeminiDecisionsExamples multimodalImageExample inspect.
```

![Multimodal Image / Form / Morph Query](images/ai-query-multimodal-image.png)

---

## 7. Multimodal PDF Document Query (`application/pdf`)
Evaluates PDFs (up to 50 MB inline or via Files API URI) across text, tables, charts, and layout with `resolution: 'low'` and `contentLayers:` token controls:

```smalltalk
GeminiDecisionsExamples multimodalPdfExample inspect.
```

![Multimodal PDF Document Query](images/ai-query-multimodal-pdf.png)

---

## 8. Multimodal Audio & Video Queries (`audio/*`, `video/*`, YouTube)
Evaluates speech tone/topic directly from audio without transcription, and compares HTTPS MP4 clips and public YouTube URLs in a single request:

```smalltalk
GeminiDecisionsExamples multimodalAudioExample inspect.
GeminiDecisionsExamples multimodalVideoComparisonExample inspect.
```

![Multimodal Audio & Video Queries](images/ai-query-multimodal-audio-video.png)

---

## 9. Live WebAssembly Execution in Chromium (`world.html` + `AIWebFetchHttpTransport`)
Captured directly from headless Chromium running `pharo-web.wasm` (`world.html`). `GeminiDecisionsClient` automatically selects `AIWebFetchHttpTransport` (zero `WebFetchZinc install` needed), sends a real `POST https://generativelanguage.googleapis.com/v1beta/decisions` through `WebFetchPlugin` and browser `fetch()`, and renders the calibrated `GeminiDecisionResponse` Inspector inside the Wasm canvas:

```smalltalk
GeminiDecisionsExamples wasmBrowserExample inspect.
```

![Live Chromium WebAssembly Execution](images/ai-query-wasm-browser.png)
