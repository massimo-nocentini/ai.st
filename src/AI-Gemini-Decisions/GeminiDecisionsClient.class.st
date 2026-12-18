"
I am a stateless REST client for Google's Gemini Decisions API (`POST https://generativelanguage.googleapis.com/v1beta/decisions`).

- By default I target `gemini-decision-2`, read `GEMINI_API_KEY` from the OS environment when no explicit key is configured, use `AIZnHttpTransport` (which also works in WebAssembly Batteries images via `WebFetch`), and use `AIJsonCodec default` (`AISimdJsonCodec` on Batteries, `AIStonJsonCodec` on stock Pharo).
- Inject an `AIBlockHttpTransport` via `transport:` to run 100% offline unit tests or plug in a custom proxy/BYOK transport.

Example:
```smalltalk
result := GeminiDecisionsClient default
	evaluate: rubric
	on: 'The blue mug arrived cracked.'.
```
"
Class {
	#name : 'GeminiDecisionsClient',
	#superclass : 'Object',
	#instVars : [
		'model',
		'apiKey',
		'apiKeyResolver',
		'endpointUrl',
		'transport',
		'jsonCodec',
		'wireCodec',
		'timeoutSeconds',
		'extraHeaders'
	],
	#classInstVars : [
		'defaultInstance'
	],
	#category : 'AI-Gemini-Decisions-Client',
	#package : 'AI-Gemini-Decisions',
	#tag : 'Client'
}

{ #category : 'configuration' }
GeminiDecisionsClient class >> apiKeyFromEnvironment [

	^ [ OSEnvironment current at: 'GEMINI_API_KEY' ifAbsent: [ nil ] ]
		  on: Error
		  do: [ nil ]
]

{ #category : 'accessing' }
GeminiDecisionsClient class >> default [

	^ defaultInstance ifNil: [ defaultInstance := self new ]
]

{ #category : 'accessing' }
GeminiDecisionsClient class >> default: aClient [

	defaultInstance := aClient
]

{ #category : 'constants' }
GeminiDecisionsClient class >> defaultEndpointUrl [

	^ 'https://generativelanguage.googleapis.com/v1beta/decisions'
]

{ #category : 'constants' }
GeminiDecisionsClient class >> defaultModel [

	^ 'gemini-decision-2'
]

{ #category : 'constants' }
GeminiDecisionsClient class >> decision1Model [

	^ 'gemini-decision-1'
]

{ #category : 'constants' }
GeminiDecisionsClient class >> decision2Model [

	^ 'gemini-decision-2'
]

{ #category : 'accessing' }
GeminiDecisionsClient class >> resetDefault [

	defaultInstance := nil
]

{ #category : 'instance creation' }
GeminiDecisionsClient class >> withApiKey: anApiKeyString [

	^ self new
		  apiKey: anApiKeyString;
		  yourself
]

{ #category : 'accessing' }
GeminiDecisionsClient >> apiKey [

	^ apiKey
]

{ #category : 'accessing' }
GeminiDecisionsClient >> apiKey: aString [

	apiKey := aString
]

{ #category : 'accessing' }
GeminiDecisionsClient >> apiKeyResolver [

	^ apiKeyResolver ifNil: [ [ self class apiKeyFromEnvironment ] ]
]

{ #category : 'accessing' }
GeminiDecisionsClient >> apiKeyResolver: aZeroArgBlock [

	apiKeyResolver := aZeroArgBlock
]

{ #category : 'evaluating' }
GeminiDecisionsClient >> ask: aGeminiDecisionQuestion on: anInput [

	| rubric response |
	rubric := GeminiDecisionRubric new
		          addQuestion: aGeminiDecisionQuestion;
		          yourself.
	response := self evaluate: rubric on: anInput.
	^ response at: aGeminiDecisionQuestion key
]

{ #category : 'private' }
GeminiDecisionsClient >> buildHttpRequestForPayload: aPayloadDictionary [

	| resolvedKey headers jsonBody request |
	resolvedKey := self resolveApiKey.
	(endpointUrl isNil or: [ endpointUrl isEmpty ]) ifTrue: [
		AIConfigurationError signal: 'GeminiDecisionsClient endpointUrl must not be empty.' ].
	headers := OrderedDictionary new.
	headers at: 'x-goog-api-key' put: resolvedKey.
	headers at: 'Content-Type' put: 'application/json'.
	extraHeaders keysAndValuesDo: [ :k :v | headers at: k put: v ].
	jsonBody := self jsonCodec encode: aPayloadDictionary.
	request := AIHttpRequest
		           postJsonTo: endpointUrl
		           body: jsonBody
		           headers: headers.
	request timeoutSeconds: timeoutSeconds.
	^ request
]

{ #category : 'evaluating' }
GeminiDecisionsClient >> choose: instructionsString criteria: aCriteria on: anInput [

	^ self
		  ask: (GeminiChoiceQuestion
				   key: 'q'
				   instructions: instructionsString
				   criteria: aCriteria)
		  on: anInput
]

{ #category : 'accessing' }
GeminiDecisionsClient >> endpointUrl [

	^ endpointUrl
]

{ #category : 'accessing' }
GeminiDecisionsClient >> endpointUrl: aUrlString [

	endpointUrl := aUrlString
]

{ #category : 'evaluating' }
GeminiDecisionsClient >> evaluate: aGeminiDecisionRubric on: anInput [

	| payload request response |
	payload := wireCodec
		           encodeRequestForModel: model
		           input: anInput
		           rubric: aGeminiDecisionRubric.
	request := self buildHttpRequestForPayload: payload.
	response := self transport send: request.
	^ wireCodec
		  decodeHttpResponse: response
		  model: model
		  rubric: aGeminiDecisionRubric
		  jsonCodec: self jsonCodec
]

{ #category : 'accessing' }
GeminiDecisionsClient >> extraHeaders [

	^ extraHeaders
]

{ #category : 'configuring' }
GeminiDecisionsClient >> headerAt: aHeaderName put: aHeaderValue [

	extraHeaders at: aHeaderName asString put: aHeaderValue asString
]

{ #category : 'initialization' }
GeminiDecisionsClient >> initialize [

	super initialize.
	model := self class defaultModel.
	endpointUrl := self class defaultEndpointUrl.
	transport := nil.
	jsonCodec := nil.
	wireCodec := GeminiDecisionsCodec new.
	timeoutSeconds := 30.
	extraHeaders := OrderedDictionary new
]

{ #category : 'accessing' }
GeminiDecisionsClient >> jsonCodec [

	^ jsonCodec ifNil: [ AIJsonCodec default ]
]

{ #category : 'accessing' }
GeminiDecisionsClient >> jsonCodec: anAIJsonCodec [

	jsonCodec := anAIJsonCodec
]

{ #category : 'accessing' }
GeminiDecisionsClient >> model [

	^ model
]

{ #category : 'accessing' }
GeminiDecisionsClient >> model: aModelString [

	model := aModelString
]

{ #category : 'evaluating' }
GeminiDecisionsClient >> reranker [

	^ GeminiDecisionReranker on: self
]

{ #category : 'private' }
GeminiDecisionsClient >> resolveApiKey [

	| resolved |
	resolved := (apiKey notNil and: [ apiKey notEmpty ])
		            ifTrue: [ apiKey ]
		            ifFalse: [ self apiKeyResolver value ].
	(resolved isNil or: [ resolved isEmpty ]) ifTrue: [
		AIConfigurationError signal:
			'Missing Gemini API key. Configure client apiKey: or set the GEMINI_API_KEY environment variable.' ].
	^ resolved
]

{ #category : 'evaluating' }
GeminiDecisionsClient >> score: instructionsString rubric: aLevelCollection on: anInput [

	^ self
		  ask: (GeminiScoreQuestion
				   key: 'q'
				   instructions: instructionsString
				   rubric: aLevelCollection)
		  on: anInput
]

{ #category : 'accessing' }
GeminiDecisionsClient >> timeoutSeconds [

	^ timeoutSeconds
]

{ #category : 'accessing' }
GeminiDecisionsClient >> timeoutSeconds: aNumber [

	timeoutSeconds := aNumber
]

{ #category : 'accessing' }
GeminiDecisionsClient >> transport [

	^ transport ifNil: [ AIHttpTransport default ]
]

{ #category : 'accessing' }
GeminiDecisionsClient >> transport: anAIHttpTransport [

	transport := anAIHttpTransport
]

{ #category : 'configuring' }
GeminiDecisionsClient >> useDecision1 [

	model := self class decision1Model
]

{ #category : 'configuring' }
GeminiDecisionsClient >> useDecision2 [

	model := self class decision2Model
]

{ #category : 'accessing' }
GeminiDecisionsClient >> wireCodec [

	^ wireCodec
]

{ #category : 'accessing' }
GeminiDecisionsClient >> wireCodec: aCodec [

	wireCodec := aCodec
]

{ #category : 'evaluating' }
GeminiDecisionsClient >> yesNo: instructionsString on: anInput [

	^ self
		  ask: (GeminiYesNoQuestion key: 'q' instructions: instructionsString)
		  on: anInput
]
