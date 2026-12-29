"
I am a stateless REST client for Gemini Structured Outputs (`POST /v1beta/models/{model}:generateContent` with `responseMimeType: 'application/json'` and `responseJsonSchema`).

- By default I target `gemini-3.5-flash-lite` (avoiding the retired `gemini-2.5-flash` alias), read `GEMINI_API_KEY` from the environment, and use `AIHttpTransport default` + `AIJsonCodec default` (`SimdJSON` on Batteries).
- Use `extract:on:`, `extract:instructions:on:`, or `extract:as:instructions:on:` to receive validated, schema-ordered `OrderedDictionary` data or Smalltalk domain instances.
"
Class {
	#name : 'GeminiStructuredClient',
	#superclass : 'Object',
	#instVars : [
		'model',
		'apiKey',
		'apiKeyResolver',
		'baseEndpointUrl',
		'temperature',
		'maxOutputTokens',
		'thinkingLevel',
		'transport',
		'jsonCodec',
		'wireCodec',
		'timeoutSeconds',
		'extraHeaders'
	],
	#classInstVars : [
		'defaultInstance'
	],
	#category : 'AI-Structured-Client',
	#package : 'AI-Structured',
	#tag : 'Client'
}

{ #category : 'configuration' }
GeminiStructuredClient class >> apiKeyFromEnvironment [

	^ [ OSEnvironment current at: 'GEMINI_API_KEY' ifAbsent: [ nil ] ]
		  on: Error
		  do: [ nil ]
]

{ #category : 'accessing' }
GeminiStructuredClient class >> default [

	^ defaultInstance ifNil: [ defaultInstance := self new ]
]

{ #category : 'accessing' }
GeminiStructuredClient class >> default: aClient [

	defaultInstance := aClient
]

{ #category : 'constants' }
GeminiStructuredClient class >> defaultBaseEndpointUrl [

	^ 'https://generativelanguage.googleapis.com/v1beta'
]

{ #category : 'constants' }
GeminiStructuredClient class >> defaultModel [

	^ 'gemini-3.5-flash-lite'
]

{ #category : 'accessing' }
GeminiStructuredClient class >> resetDefault [

	defaultInstance := nil
]

{ #category : 'instance creation' }
GeminiStructuredClient class >> withApiKey: anApiKeyString [

	^ self new
		  apiKey: anApiKeyString;
		  yourself
]

{ #category : 'accessing' }
GeminiStructuredClient >> apiKey [

	^ apiKey
]

{ #category : 'accessing' }
GeminiStructuredClient >> apiKey: aString [

	apiKey := aString
]

{ #category : 'accessing' }
GeminiStructuredClient >> apiKeyResolver [

	^ apiKeyResolver ifNil: [ [ self class apiKeyFromEnvironment ] ]
]

{ #category : 'accessing' }
GeminiStructuredClient >> apiKeyResolver: aZeroArgBlock [

	apiKeyResolver := aZeroArgBlock
]

{ #category : 'accessing' }
GeminiStructuredClient >> baseEndpointUrl [

	^ baseEndpointUrl
]

{ #category : 'accessing' }
GeminiStructuredClient >> baseEndpointUrl: aUrlString [

	baseEndpointUrl := aUrlString
]

{ #category : 'private' }
GeminiStructuredClient >> buildHttpRequestForPayload: aPayloadDictionary [

	| resolvedKey url headers jsonBody request |
	resolvedKey := self resolveApiKey.
	(baseEndpointUrl isNil or: [ baseEndpointUrl isEmpty ]) ifTrue: [
		AIConfigurationError signal: 'GeminiStructuredClient baseEndpointUrl must not be empty.' ].
	url := (baseEndpointUrl endsWith: '/')
		       ifTrue: [ baseEndpointUrl allButLast ]
		       ifFalse: [ baseEndpointUrl ].
	url := url , '/' , (wireCodec qualifiedModelNameFor: model) , ':generateContent'.
	headers := OrderedDictionary new.
	headers at: 'x-goog-api-key' put: resolvedKey.
	headers at: 'Content-Type' put: 'application/json'.
	extraHeaders keysAndValuesDo: [ :k :v | headers at: k put: v ].
	jsonBody := self jsonCodec encode: aPayloadDictionary.
	request := AIHttpRequest
		           postJsonTo: url
		           body: jsonBody
		           headers: headers.
	request timeoutSeconds: timeoutSeconds.
	^ request
]

{ #category : 'extracting' }
GeminiStructuredClient >> extract: anAISchema as: aClassOrBlock instructions: instructionsOrNil on: anInput [

	^ (self
		   extractResponse: anAISchema
		   as: aClassOrBlock
		   instructions: instructionsOrNil
		   on: anInput) value
]

{ #category : 'extracting' }
GeminiStructuredClient >> extract: anAISchema as: aClassOrBlock on: anInput [

	^ self
		  extract: anAISchema
		  as: aClassOrBlock
		  instructions: nil
		  on: anInput
]

{ #category : 'extracting' }
GeminiStructuredClient >> extract: anAISchema instructions: instructionsOrNil on: anInput [

	^ (self
		   extractResponse: anAISchema
		   as: nil
		   instructions: instructionsOrNil
		   on: anInput) value
]

{ #category : 'extracting' }
GeminiStructuredClient >> extract: anAISchema on: anInput [

	^ self extract: anAISchema instructions: nil on: anInput
]

{ #category : 'extracting' }
GeminiStructuredClient >> extractClass: aDomainClass instructions: instructionsOrNil on: anInput [

	^ self
		  extract: (AISchema forClass: aDomainClass)
		  as: aDomainClass
		  instructions: instructionsOrNil
		  on: anInput
]

{ #category : 'extracting' }
GeminiStructuredClient >> extractResponse: anAISchema as: aClassOrBlockOrNil instructions: instructionsOrNil on: anInput [

	| normalizedSchema payload request response |
	normalizedSchema := (anAISchema isKindOf: AISchema)
		                    ifTrue: [ anAISchema ]
		                    ifFalse: [ AISchema fromJsonSchemaDictionary: anAISchema ].
	payload := wireCodec
		           encodeRequestForInput: anInput
		           schema: normalizedSchema
		           instructions: instructionsOrNil
		           temperature: temperature
		           maxOutputTokens: maxOutputTokens
		           thinkingLevel: thinkingLevel.
	request := self buildHttpRequestForPayload: payload.
	response := self transport send: request.
	^ wireCodec
		  decodeHttpResponse: response
		  model: model
		  schema: normalizedSchema
		  targetClass: aClassOrBlockOrNil
		  jsonCodec: self jsonCodec
]

{ #category : 'accessing' }
GeminiStructuredClient >> extraHeaders [

	^ extraHeaders
]

{ #category : 'configuring' }
GeminiStructuredClient >> headerAt: aHeaderName put: aHeaderValue [

	extraHeaders at: aHeaderName asString put: aHeaderValue asString
]

{ #category : 'initialization' }
GeminiStructuredClient >> initialize [

	super initialize.
	model := self class defaultModel.
	baseEndpointUrl := self class defaultBaseEndpointUrl.
	temperature := nil.
	maxOutputTokens := nil.
	thinkingLevel := nil.
	transport := nil.
	jsonCodec := nil.
	wireCodec := GeminiStructuredCodec new.
	timeoutSeconds := 60.
	extraHeaders := OrderedDictionary new
]

{ #category : 'accessing' }
GeminiStructuredClient >> jsonCodec [

	^ jsonCodec ifNil: [ AIJsonCodec default ]
]

{ #category : 'accessing' }
GeminiStructuredClient >> jsonCodec: anAIJsonCodec [

	jsonCodec := anAIJsonCodec
]

{ #category : 'accessing' }
GeminiStructuredClient >> maxOutputTokens [

	^ maxOutputTokens
]

{ #category : 'accessing' }
GeminiStructuredClient >> maxOutputTokens: anIntegerOrNil [

	maxOutputTokens := anIntegerOrNil
]

{ #category : 'accessing' }
GeminiStructuredClient >> model [

	^ model
]

{ #category : 'accessing' }
GeminiStructuredClient >> model: aModelString [

	model := aModelString
]

{ #category : 'private' }
GeminiStructuredClient >> resolveApiKey [

	| resolved |
	resolved := (apiKey notNil and: [ apiKey notEmpty ])
		            ifTrue: [ apiKey ]
		            ifFalse: [ self apiKeyResolver value ].
	(resolved isNil or: [ resolved isEmpty ]) ifTrue: [
		AIConfigurationError signal:
			'Missing Gemini API key. Configure client apiKey: or set the GEMINI_API_KEY environment variable.' ].
	^ resolved
]

{ #category : 'accessing' }
GeminiStructuredClient >> temperature [

	^ temperature
]

{ #category : 'accessing' }
GeminiStructuredClient >> temperature: aFloatOrNil [

	temperature := aFloatOrNil
]

{ #category : 'accessing' }
GeminiStructuredClient >> thinkingLevel [

	^ thinkingLevel
]

{ #category : 'accessing' }
GeminiStructuredClient >> thinkingLevel: aLevelOrNil [

	thinkingLevel := aLevelOrNil
]

{ #category : 'accessing' }
GeminiStructuredClient >> timeoutSeconds [

	^ timeoutSeconds
]

{ #category : 'accessing' }
GeminiStructuredClient >> timeoutSeconds: aNumber [

	timeoutSeconds := aNumber
]

{ #category : 'accessing' }
GeminiStructuredClient >> transport [

	^ transport ifNil: [ AIHttpTransport default ]
]

{ #category : 'accessing' }
GeminiStructuredClient >> transport: anAIHttpTransport [

	transport := anAIHttpTransport
]

{ #category : 'accessing' }
GeminiStructuredClient >> wireCodec [

	^ wireCodec
]

{ #category : 'accessing' }
GeminiStructuredClient >> wireCodec: aCodec [

	wireCodec := aCodec
]
