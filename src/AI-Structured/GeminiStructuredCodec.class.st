"
I isolate Google's Gemini Structured Outputs `:generateContent` JSON wire schema (`generationConfig.responseMimeType = 'application/json'`, `responseJsonSchema`, optional `thinkingConfig.thinkingLevel`, `systemInstruction`).

When decoding candidates:
- I check `promptFeedback` safety blocks first.
- I inspect `finishReason`: safety/recitation stops signal `AISafetyError`, and `MAX_TOKENS` truncation signals `AIResponseFormatError` before parsing half-written JSON.
- I skip thinking parts (`part['thought'] = true`) emitted by Gemini 3.x thinking models, concatenate remaining text parts, decode through `AIJsonCodec` (`SimdJSON` on Batteries), and normalize/validate against `AISchema` so `OrderedDictionary` key ordering matches schema declaration order.
"
Class {
	#name : 'GeminiStructuredCodec',
	#superclass : 'Object',
	#instVars : [
		'contentCodec'
	],
	#category : 'AI-Structured-Client',
	#package : 'AI-Structured',
	#tag : 'Client'
}

{ #category : 'constants' }
GeminiStructuredCodec class >> safetyFinishReasons [

	^ #( 'SAFETY' 'RECITATION' 'BLOCKLIST' 'PROHIBITED_CONTENT' 'SPII' 'IMAGE_SAFETY' )
]

{ #category : 'decoding' }
GeminiStructuredCodec >> decodeHttpResponse: anAIHttpResponse model: aModelString schema: anAISchema targetClass: aClassOrBlockOrNil jsonCodec: anAIJsonCodec [

	| parsed candidates candidate finishReason content parts rawJson decoded normalized materialized usage |
	anAIHttpResponse isSuccess ifFalse: [
		contentCodec signalHttpErrorFor: anAIHttpResponse jsonCodec: anAIJsonCodec ].
	parsed := anAIJsonCodec decode: anAIHttpResponse body.
	(parsed isNil or: [ parsed isDictionary not ]) ifTrue: [
		AIResponseFormatError signal: 'Gemini generateContent response must be a JSON object.' ].
	contentCodec checkPromptFeedback: parsed httpResponse: anAIHttpResponse.
	candidates := parsed at: 'candidates' ifAbsent: [ #(  ) ].
	(candidates isCollection and: [ candidates notEmpty ]) ifFalse: [
		AIResponseFormatError signal: 'Gemini generateContent response contains no candidates.' ].
	candidate := candidates first.
	candidate isDictionary ifFalse: [
		AIResponseFormatError signal: 'Gemini candidate entry must be a JSON object.' ].
	finishReason := (candidate at: 'finishReason' ifAbsent: [
		                 candidate at: 'finish_reason' ifAbsent: [ 'STOP' ] ]) asString.
	(self class safetyFinishReasons includes: finishReason asUppercase) ifTrue: [
		(AISafetyError
			 statusCode: anAIHttpResponse statusCode
			 apiErrorCode: finishReason
			 apiErrorMessage: 'Candidate stopped due to ' , finishReason
			 responseBody: anAIHttpResponse body
			 headers: anAIHttpResponse headers) signal ].
	finishReason asUppercase = 'MAX_TOKENS' ifTrue: [
		AIResponseFormatError signal:
			'Gemini structured JSON output was truncated by MAX_TOKENS before completion.' ].
	content := candidate at: 'content' ifAbsent: [
		           AIResponseFormatError signal:
			           'Gemini candidate is missing ''content'' (finishReason=' , finishReason , ').' ].
	parts := (content isDictionary
		          ifTrue: [ content at: 'parts' ifAbsent: [ #(  ) ] ]
		          ifFalse: [ #(  ) ]).
	rawJson := String streamContents: [ :stream |
		           parts do: [ :part |
			           (part isDictionary and: [
				            (part at: 'thought' ifAbsent: [ false ]) ~= true ]) ifTrue: [
				           (part at: 'text' ifAbsent: [ nil ]) ifNotNil: [ :txt |
					           stream nextPutAll: txt asString ] ] ] ].
	rawJson isEmpty ifTrue: [
		AIResponseFormatError signal:
			'Gemini candidate returned no non-thought text parts for structured output.' ].
	decoded := anAIJsonCodec decode: rawJson.
	normalized := anAISchema
		              ifNil: [ decoded ]
		              ifNotNil: [ anAISchema validateAndNormalize: decoded ].
	materialized := AIStructuredObjectMapper
		                materialize: normalized
		                as: aClassOrBlockOrNil
		                schema: anAISchema.
	usage := AIUsage fromGeminiUsageMetadata:
		         (parsed at: 'usageMetadata' ifAbsent: [
			          parsed at: 'usage_metadata' ifAbsent: [ nil ] ]).
	^ GeminiStructuredResponse new
		  data: normalized;
		  value: materialized;
		  rawJson: rawJson;
		  schema: anAISchema;
		  finishReason: finishReason;
		  usage: usage;
		  model: aModelString;
		  rawDictionary: parsed;
		  yourself
]

{ #category : 'encoding' }
GeminiStructuredCodec >> encodeRequestForInput: anInput schema: anAISchema instructions: instructionsOrNil temperature: tempOrNil maxOutputTokens: maxTokensOrNil thinkingLevel: thinkingLevelOrNil [

	| payload genConfig schemaDict |
	anAISchema ifNil: [
		AIValidationError signal: 'Structured extraction requires an AISchema (or JSON Schema Dictionary).' ].
	schemaDict := (anAISchema isKindOf: AISchema)
		              ifTrue: [ anAISchema asJsonSchemaDictionary ]
		              ifFalse: [
			              anAISchema isDictionary
				              ifTrue: [ anAISchema ]
				              ifFalse: [
					              AIValidationError signal:
						              'Schema must be an AISchema or JSON Schema Dictionary.' ] ].
	payload := OrderedDictionary new.
	(instructionsOrNil notNil and: [ instructionsOrNil asString notEmpty ]) ifTrue: [
		payload
			at: 'systemInstruction'
			put: (contentCodec encodeContent: instructionsOrNil asString) ].
	payload at: 'contents' put: { (contentCodec encodeUserContent: anInput) }.
	genConfig := OrderedDictionary new.
	genConfig at: 'responseMimeType' put: 'application/json'.
	genConfig at: 'responseJsonSchema' put: schemaDict.
	tempOrNil ifNotNil: [ genConfig at: 'temperature' put: tempOrNil asFloat ].
	maxTokensOrNil ifNotNil: [ genConfig at: 'maxOutputTokens' put: maxTokensOrNil asInteger ].
	thinkingLevelOrNil ifNotNil: [ :lvl |
		genConfig
			at: 'thinkingConfig'
			put: (OrderedDictionary new
					 at: 'thinkingLevel' put: lvl asString asUppercase;
					 yourself) ].
	payload at: 'generationConfig' put: genConfig.
	^ payload
]

{ #category : 'initialization' }
GeminiStructuredCodec >> initialize [

	super initialize.
	contentCodec := AIGeminiContentCodec new
]

{ #category : 'encoding' }
GeminiStructuredCodec >> qualifiedModelNameFor: aModelString [

	(aModelString isNil or: [ aModelString isString not or: [ aModelString isEmpty ] ])
		ifTrue: [ AIConfigurationError signal: 'Gemini structured model must be a non-empty String.' ].
	((aModelString beginsWith: 'models/') or: [ aModelString beginsWith: 'tunedModels/' ])
		ifTrue: [ ^ aModelString ].
	^ 'models/' , aModelString
]
