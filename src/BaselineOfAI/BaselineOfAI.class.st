"
I load `ai.st`, a pure-Smalltalk AI toolkit for Pharo (Pharo 12 to 15) with zero external Metacello dependencies:

- `AI-Core` (group `Core`): provider-agnostic HTTP transport (`AIZnHttpTransport`, `AIBlockHttpTransport`), pluggable JSON codec (`AIStonJsonCodec`), multimodal content blocks (`AITextContent`, `AIImageContent`, `AIAudioContent`, `AIVideoContent`, `AIDocumentContent`, `AIInputBuilder`), token usage (`AIUsage`), and structured error hierarchy (`AIError`, `AIConfigurationError`, `AIValidationError`, `AIHttpError`, `AISafetyError`, `AIResponseFormatError`), with zero UI dependencies;
- `AI-Gemini-Decisions` (group `Gemini-Decisions`): idiomatic Smalltalk client for Google's Gemini Decisions API (`v1beta/decisions`) — composable rubrics (`GeminiDecisionRubric`), typed questions (`noul`, `choice`, `score`), calibrated answers (`GeminiYesNoAnswer`, `GeminiChoiceAnswer`, `GeminiScoreAnswer`) with confidence-guarded control flow, and an isolated wire codec (`GeminiDecisionsCodec`), with zero UI dependencies;
- `AI-Gemini-Decisions-UI` (group `Gemini-Decisions-UI`): `Form` / `Morph` multimodal PNG bridges and Spec2 Inspector calibrated probability-bar views for responses and answers;
- `AI-Core-Tests`, `AI-Gemini-Decisions-Tests`, and `AI-Gemini-Decisions-UI-Tests` (group `Tests`): comprehensive offline SUnit suites covering wire schemas, validation limits, multimodal inputs, control-flow helpers, error handling, and UI/Inspector views;
- group `headless`: `Gemini-Decisions` plus `AI-Core-Tests` and `AI-Gemini-Decisions-Tests` (zero Spec2/Morphic UI dependencies, ideal for headless servers or WebAssembly);
- group `default`: `Gemini-Decisions-UI` plus `Tests`.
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
			package: 'AI-Gemini-Decisions-UI'
			with: [ spec requires: #( 'AI-Core' 'AI-Gemini-Decisions' ) ];
			package: 'AI-Core-Tests' with: [ spec requires: #( 'AI-Core' ) ];
			package: 'AI-Gemini-Decisions-Tests'
			with: [ spec requires: #( 'AI-Core' 'AI-Gemini-Decisions' ) ];
			package: 'AI-Gemini-Decisions-UI-Tests'
			with: [ spec requires: #( 'AI-Gemini-Decisions-UI' 'AI-Gemini-Decisions-Tests' ) ].

		spec
			group: 'Core' with: #( 'AI-Core' );
			group: 'Gemini-Decisions' with: #( 'AI-Core' 'AI-Gemini-Decisions' );
			group: 'Gemini-Decisions-UI'
			with: #( 'Gemini-Decisions' 'AI-Gemini-Decisions-UI' );
			group: 'Tests'
			with: #( 'AI-Core-Tests' 'AI-Gemini-Decisions-Tests' 'AI-Gemini-Decisions-UI-Tests' );
			group: 'headless'
			with: #( 'Gemini-Decisions' 'AI-Core-Tests' 'AI-Gemini-Decisions-Tests' );
			group: 'default' with: #( 'Gemini-Decisions-UI' 'Tests' ) ]
]
