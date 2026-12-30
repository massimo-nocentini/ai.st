"
I load `ai.st`, a pure-Smalltalk AI toolkit for Pharo (Pharo 12 to 15) with zero external Metacello dependencies:

- `AI-Core` (group `Core`): provider-agnostic HTTP transport (`AIZnHttpTransport`, `AIWebFetchHttpTransport`, `AIBlockHttpTransport`), pluggable JSON codec (`AISimdJsonCodec`, `AIStonJsonCodec`), multimodal content blocks (`AITextContent`, `AIImageContent`, `AIAudioContent`, `AIVideoContent`, `AIDocumentContent`, `AIInputBuilder`, `AIGeminiContentCodec`), token usage (`AIUsage`), and structured error hierarchy (`AIError`, `AIConfigurationError`, `AIValidationError`, `AIHttpError`, `AISafetyError`, `AIResponseFormatError`), with zero UI dependencies;
- `AI-Gemini-Decisions` (group `Gemini-Decisions`): idiomatic Smalltalk client for Google's Gemini Decisions API (`v1beta/decisions`) — composable rubrics (`GeminiDecisionRubric`), typed questions (`noul`, `choice`, `score`), calibrated answers, single-pass batched `GeminiDecisionReranker`, and isolated wire codec (`GeminiDecisionsCodec`);
- `AI-Embeddings` and `AI-Gemini-Embeddings` (groups `Embeddings`, `Gemini-Embeddings`): SIMD-accelerated `Float32Array` vector math (`AIVectorMath` using `MatrixVM` `primitiveGemmF32` and `FloatArrayPlugin` `dot:`), in-memory column-major slab store (`AIMemoryEmbeddingStore`), dynamic `SQLite` BLOB + FTS5 BM25 + Reciprocal Rank Fusion hybrid vector store (`AISQLiteEmbeddingStore`), and `GeminiEmbeddingsClient` (`:embedContent` and `:batchEmbedContents`);
- `AI-Structured` (group `Structured`): fluent JSON Schema DSL and order-preserving validator (`AISchema`), domain object mapper (`AIStructuredObjectMapper`), and `GeminiStructuredClient` (`:generateContent` with `responseJsonSchema`, defaulting to `gemini-3.5-flash-lite`);
- `AI-Gemini-Chat` (group `Gemini-Chat`): multi-turn Gemini `:generateContent` chat and tool-calling agent loop (`GeminiChatClient`, `GeminiChatSession`, `GeminiChatCodec`, `AIToolRegistry`, `AIMcpToolBridge`, `AIJsonValueSanitizer`) with fail-closed approval, per-round history commit, `thoughtSignature` preservation, and zero compile-time dependency on `mcp.st`;
- `AI-Collections` (group `Collections`): single-pass batched `Collection` extensions (`selectByDecision:threshold:`, `rejectByDecision:threshold:`, `groupedByDecision:criteria:`, `rerankedByDecision:top:`, `nearestByEmbeddingTo:top:`, `extractAllWithSchema:instructions:`);
- `AI-Gemini-Decisions-UI`, `AI-Toolkit-UI`, and `AI-Gemini-Chat-UI` (group `UI`): `Form` / `Morph` multimodal PNG bridges, Spec2 `AIChatPresenter` live image chat with inline non-modal tool approval bar, and Spec2 Inspector presentations;
- `AI-Lazy` and `AI-Lazy-Tests` (opt-in group `Lazy`, requires `lazy.st` already loaded in the image): batch-lazy `LazySequence` stages (`lazySelectByDecision:threshold:`, `lazyRejectByDecision:threshold:`, `lazyExtractWithSchema:instructions:`);
- group `headless`: all non-UI runtime packages (`Core`, `Gemini-Decisions`, `Gemini-Embeddings`, `Structured`, `Collections`, `Gemini-Chat`) plus all headless test suites (zero Spec2/Morphic UI dependencies);
- group `default`: `UI` plus `Tests`.
"
Class {
	#name : 'BaselineOfAI',
	#superclass : 'BaselineOf',
	#category : 'BaselineOfAI',
	#package : 'BaselineOfAI'
}

{ #category : 'baselines' }
BaselineOfAI >> baseline: spec [

	<baseline>
	spec for: #common do: [
		spec
			package: 'AI-Core';
			package: 'AI-Gemini-Decisions' with: [ spec requires: #( 'AI-Core' ) ];
			package: 'AI-Embeddings' with: [ spec requires: #( 'AI-Core' ) ];
			package: 'AI-Gemini-Embeddings'
			with: [ spec requires: #( 'AI-Core' 'AI-Embeddings' ) ];
			package: 'AI-Structured' with: [ spec requires: #( 'AI-Core' ) ];
			package: 'AI-Gemini-Chat'
			with: [ spec requires: #( 'AI-Core' 'AI-Structured' ) ];
			package: 'AI-Collections'
			with: [
				spec requires:
						#( 'AI-Gemini-Decisions' 'AI-Gemini-Embeddings' 'AI-Structured' ) ];
			package: 'AI-Gemini-Decisions-UI'
			with: [ spec requires: #( 'AI-Core' 'AI-Gemini-Decisions' ) ];
			package: 'AI-Toolkit-UI'
			with: [ spec requires: #( 'AI-Gemini-Decisions-UI' 'AI-Collections' ) ];
			package: 'AI-Gemini-Chat-UI'
			with: [ spec requires: #( 'AI-Gemini-Chat' 'AI-Gemini-Decisions-UI' ) ];
			package: 'AI-Lazy' with: [ spec requires: #( 'AI-Collections' ) ];
			package: 'AI-Core-Tests' with: [ spec requires: #( 'AI-Core' ) ];
			package: 'AI-Gemini-Decisions-Tests'
			with: [ spec requires: #( 'AI-Core' 'AI-Gemini-Decisions' ) ];
			package: 'AI-Embeddings-Tests'
			with: [
				spec requires:
						#( 'AI-Embeddings' 'AI-Gemini-Embeddings' 'AI-Gemini-Decisions' ) ];
			package: 'AI-Structured-Tests'
			with: [ spec requires: #( 'AI-Structured' ) ];
			package: 'AI-Gemini-Chat-Tests'
			with: [ spec requires: #( 'AI-Gemini-Chat' ) ];
			package: 'AI-Collections-Tests'
			with: [ spec requires: #( 'AI-Collections' ) ];
			package: 'AI-Gemini-Decisions-UI-Tests'
			with: [ spec requires: #( 'AI-Gemini-Decisions-UI' 'AI-Gemini-Decisions-Tests' ) ];
			package: 'AI-Toolkit-UI-Tests'
			with: [ spec requires: #( 'AI-Toolkit-UI' ) ];
			package: 'AI-Gemini-Chat-UI-Tests'
			with: [ spec requires: #( 'AI-Gemini-Chat-UI' 'AI-Gemini-Chat-Tests' ) ];
			package: 'AI-Lazy-Tests'
			with: [ spec requires: #( 'AI-Lazy' 'AI-Collections-Tests' ) ].

		spec
			group: 'Core' with: #( 'AI-Core' );
			group: 'Gemini-Decisions' with: #( 'AI-Core' 'AI-Gemini-Decisions' );
			group: 'Gemini-Decisions-UI'
			with: #( 'Gemini-Decisions' 'AI-Gemini-Decisions-UI' );
			group: 'Embeddings' with: #( 'AI-Core' 'AI-Embeddings' );
			group: 'Gemini-Embeddings'
			with: #( 'Embeddings' 'AI-Gemini-Embeddings' );
			group: 'Structured' with: #( 'AI-Core' 'AI-Structured' );
			group: 'Gemini-Chat'
			with: #( 'AI-Core' 'AI-Structured' 'AI-Gemini-Chat' );
			group: 'Gemini-Chat-UI'
			with: #( 'Gemini-Chat' 'AI-Gemini-Decisions-UI' 'AI-Gemini-Chat-UI' );
			group: 'Collections'
			with: #( 'Gemini-Decisions' 'Gemini-Embeddings' 'Structured' 'AI-Collections' );
			group: 'UI'
			with: #( 'Collections' 'Gemini-Chat' 'AI-Gemini-Decisions-UI' 'AI-Toolkit-UI'
				   'AI-Gemini-Chat-UI' );
			group: 'HeadlessTests'
			with: #( 'AI-Core-Tests' 'AI-Gemini-Decisions-Tests' 'AI-Embeddings-Tests'
				   'AI-Structured-Tests' 'AI-Collections-Tests' 'AI-Gemini-Chat-Tests' );
			group: 'Tests'
			with: #( 'HeadlessTests' 'AI-Gemini-Decisions-UI-Tests' 'AI-Toolkit-UI-Tests'
				   'AI-Gemini-Chat-UI-Tests' );
			group: 'Lazy' with: #( 'Collections' 'AI-Lazy' 'AI-Lazy-Tests' );
			group: 'headless' with: #( 'Collections' 'Gemini-Chat' 'HeadlessTests' );
			group: 'default' with: #( 'UI' 'Tests' ) ]
]
