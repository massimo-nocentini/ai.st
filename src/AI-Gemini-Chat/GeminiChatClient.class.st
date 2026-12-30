"
I am the REST client for multi-turn Gemini `:generateContent` chat and tool-calling workflows (`POST /v1beta/models/{model}:generateContent`).

Security & Runtime Defaults:
- Defaults to `gemini-3.5-flash-lite` with `timeoutSeconds = 120` and `supportsMultimodalFunctionResponses = true`.
- Evaluates `apiKeyResolver` transiently per request whenever `apiKey` is not explicitly configured on the instance, so saving a Pharo image never persists `GEMINI_API_KEY` from the host environment.
- Works identically on native desktop/headless Pharo (`AIZnHttpTransport`) and browser WebAssembly (`AIWebFetchHttpTransport`).
"
Class {
	#name : 'GeminiChatClient',
	#superclass : 'Object',
	#instVars : [
		'model',
		'apiKey',
		'apiKeyResolver',
		'baseEndpointUrl',
		'temperature',
		'maxOutputTokens',
		'thinkingLevel',
		'supportsMultimodalFunctionResponses',
		'transport',
		'jsonCodec',
		'wireCodec',
		'timeoutSeconds',
		'extraHeaders'
	],
	#classInstVars : [
		'defaultInstance'
	],
	#category : 'AI-Gemini-Chat-Client',
	#package : 'AI-Gemini-Chat',
	#tag : 'Client'
}

{ #category : 'configuration' }
GeminiChatClient class >> apiKeyFromEnvironment [

	^ [ OSEnvironment current at: 'GEMINI_API_KEY' ifAbsent: [ nil ] ]
		  on: Error
		  do: [ nil ]
]

{ #category : 'accessing' }
GeminiChatClient class >> default [

	^ defaultInstance ifNil: [ defaultInstance := self new ]
]

{ #category : 'accessing' }
GeminiChatClient class >> default: aClient [

	defaultInstance := aClient
]

{ #category : 'constants' }
GeminiChatClient class >> defaultBaseEndpointUrl [

	^ 'https://generativelanguage.googleapis.com/v1beta'
]

{ #category : 'constants' }
GeminiChatClient class >> defaultModel [

	^ 'gemini-3.5-flash-lite'
]

{ #category : 'accessing' }
GeminiChatClient class >> resetDefault [

	defaultInstance := nil
]

{ #category : 'instance creation' }
GeminiChatClient class >> withApiKey: anApiKeyString [

	^ self new
		  apiKey: anApiKeyString;
		  yourself
]

{ #category : 'accessing' }
GeminiChatClient >> apiKey [

	^ apiKey
]

{ #category : 'accessing' }
GeminiChatClient >> apiKey: aStringOrNil [

	apiKey := aStringOrNil
]

{ #category : 'accessing' }
GeminiChatClient >> apiKeyResolver [

	^ apiKeyResolver ifNil: [ [ self class apiKeyFromEnvironment ] ]
]

{ #category : 'accessing' }
GeminiChatClient >> apiKeyResolver: aZeroArgBlock [

	apiKeyResolver := aZeroArgBlock
]

{ #category : 'accessing' }
GeminiChatClient >> baseEndpointUrl [

	^ baseEndpointUrl
]

{ #category : 'accessing' }
GeminiChatClient >> baseEndpointUrl: aUrlString [

	baseEndpointUrl := aUrlString
]

{ #category : 'private' }
GeminiChatClient >> buildHttpRequestForPayload: aPayloadDictionary modelName: aModelString [

	| resolvedKey url headers sanitized jsonBody request |
	resolvedKey := self resolveApiKey.
	(baseEndpointUrl isNil or: [ baseEndpointUrl isEmpty ]) ifTrue: [
		AIConfigurationError signal:
			'GeminiChatClient baseEndpointUrl must not be empty.' ].
	url := (baseEndpointUrl endsWith: '/')
		       ifTrue: [ baseEndpointUrl allButLast ]
		       ifFalse: [ baseEndpointUrl ].
	url := url , '/' , (wireCodec qualifiedModelNameFor: aModelString)
	       , ':generateContent'.
	headers := OrderedDictionary new.
	headers at: 'x-goog-api-key' put: resolvedKey.
	headers at: 'Content-Type' put: 'application/json'.
	extraHeaders keysAndValuesDo: [ :k :v | headers at: k put: v ].
	sanitized := AIJsonValueSanitizer sanitizeForJsonEncoding: aPayloadDictionary.
	jsonBody := self jsonCodec encode: sanitized.
	request := AIHttpRequest
		           postJsonTo: url
		           body: jsonBody
		           headers: headers.
	request timeoutSeconds: timeoutSeconds.
	^ request
]

{ #category : 'accessing' }
GeminiChatClient >> extraHeaders [

	^ extraHeaders
]

{ #category : 'configuring' }
GeminiChatClient >> headerAt: aHeaderName put: aHeaderValue [

	extraHeaders at: aHeaderName asString put: aHeaderValue asString
]

{ #category : 'initialization' }
GeminiChatClient >> initialize [

	super initialize.
	model := self class defaultModel.
	apiKey := nil.
	apiKeyResolver := nil.
	baseEndpointUrl := self class defaultBaseEndpointUrl.
	temperature := nil.
	maxOutputTokens := nil.
	thinkingLevel := nil.
	supportsMultimodalFunctionResponses := true.
	transport := nil.
	jsonCodec := nil.
	wireCodec := GeminiChatCodec new.
	timeoutSeconds := 120.
	extraHeaders := OrderedDictionary new
]

{ #category : 'accessing' }
GeminiChatClient >> jsonCodec [

	^ jsonCodec ifNil: [ AIJsonCodec default ]
]

{ #category : 'accessing' }
GeminiChatClient >> jsonCodec: anAIJsonCodec [

	jsonCodec := anAIJsonCodec
]

{ #category : 'accessing' }
GeminiChatClient >> maxOutputTokens [

	^ maxOutputTokens
]

{ #category : 'accessing' }
GeminiChatClient >> maxOutputTokens: anIntegerOrNil [

	maxOutputTokens := anIntegerOrNil
]

{ #category : 'accessing' }
GeminiChatClient >> model [

	^ model
]

{ #category : 'accessing' }
GeminiChatClient >> model: aModelString [

	model := aModelString
]

{ #category : 'sessions' }
GeminiChatClient >> newSession [

	^ GeminiChatSession on: self
]

{ #category : 'private' }
GeminiChatClient >> resolveApiKey [
	"Never cache the environment variable into `apiKey` so saving the Pharo image never persists secrets."

	| resolved |
	resolved := (apiKey notNil and: [ apiKey notEmpty ])
		            ifTrue: [ apiKey ]
		            ifFalse: [ self apiKeyResolver value ].
	(resolved isNil or: [ resolved isEmpty ]) ifTrue: [
		AIConfigurationError signal:
			'Missing Gemini API key. Configure client apiKey: or set the GEMINI_API_KEY environment variable.' ].
	^ resolved
]

{ #category : 'sending' }
GeminiChatClient >> sendChatPayload: aPayloadDictionary modelName: aModelString toolRegistry: anAIToolRegistryOrNil [

	| effectiveModel request response |
	effectiveModel := aModelString ifNil: [ model ].
	request := self
		           buildHttpRequestForPayload: aPayloadDictionary
		           modelName: effectiveModel.
	response := self transport send: request.
	^ wireCodec
		  decodeHttpResponse: response
		  model: effectiveModel
		  toolRegistry: anAIToolRegistryOrNil
		  jsonCodec: self jsonCodec
]

{ #category : 'sending' }
GeminiChatClient >> sendChatPayload: aPayloadDictionary toolRegistry: anAIToolRegistryOrNil [

	^ self
		  sendChatPayload: aPayloadDictionary
		  modelName: model
		  toolRegistry: anAIToolRegistryOrNil
]

{ #category : 'accessing' }
GeminiChatClient >> supportsMultimodalFunctionResponses [

	^ supportsMultimodalFunctionResponses == true
]

{ #category : 'accessing' }
GeminiChatClient >> supportsMultimodalFunctionResponses: aBoolean [

	supportsMultimodalFunctionResponses := aBoolean == true
]

{ #category : 'accessing' }
GeminiChatClient >> temperature [

	^ temperature
]

{ #category : 'accessing' }
GeminiChatClient >> temperature: aFloatOrNil [

	temperature := aFloatOrNil
]

{ #category : 'accessing' }
GeminiChatClient >> thinkingLevel [

	^ thinkingLevel
]

{ #category : 'accessing' }
GeminiChatClient >> thinkingLevel: aLevelOrNil [

	thinkingLevel := aLevelOrNil
]

{ #category : 'accessing' }
GeminiChatClient >> timeoutSeconds [

	^ timeoutSeconds
]

{ #category : 'accessing' }
GeminiChatClient >> timeoutSeconds: aNumber [

	timeoutSeconds := aNumber
]

{ #category : 'accessing' }
GeminiChatClient >> transport [

	^ transport ifNil: [ AIHttpTransport default ]
]

{ #category : 'accessing' }
GeminiChatClient >> transport: anAIHttpTransport [

	transport := anAIHttpTransport
]

{ #category : 'accessing' }
GeminiChatClient >> wireCodec [

	^ wireCodec
]

{ #category : 'accessing' }
GeminiChatClient >> wireCodec: aGeminiChatCodec [

	wireCodec := aGeminiChatCodec
]
