"
I am a stateless REST client for Google's Gemini Embeddings API (`:embedContent` and `:batchEmbedContents` on `generativelanguage.googleapis.com/v1beta`).

- By default I target `gemini-embedding-001` with `outputDimensionality: 768` and automatic L2 normalization (`Float32Array`), read `GEMINI_API_KEY` from the environment, and use `AIHttpTransport default` (`AIWebFetchHttpTransport` on WebAssembly, `AIZnHttpTransport` natively) + `AIJsonCodec default` (`AISimdJsonCodec` on Batteries, `AIStonJsonCodec` on stock Pharo).
- `embedAll:taskType:` automatically chunks collections larger than 100 items into consecutive `:batchEmbedContents` calls.
- Inject an `AIBlockHttpTransport` via `transport:` for 100% offline deterministic unit testing.
"
Class {
	#name : 'GeminiEmbeddingsClient',
	#superclass : 'Object',
	#instVars : [
		'model',
		'apiKey',
		'apiKeyResolver',
		'baseEndpointUrl',
		'outputDimensionality',
		'normalizeVectors',
		'maxBatchSize',
		'transport',
		'jsonCodec',
		'wireCodec',
		'timeoutSeconds',
		'extraHeaders'
	],
	#classInstVars : [
		'defaultInstance'
	],
	#category : 'AI-Gemini-Embeddings-Client',
	#package : 'AI-Gemini-Embeddings',
	#tag : 'Client'
}

{ #category : 'configuration' }
GeminiEmbeddingsClient class >> apiKeyFromEnvironment [

	^ [ OSEnvironment current at: 'GEMINI_API_KEY' ifAbsent: [ nil ] ]
		  on: Error
		  do: [ nil ]
]

{ #category : 'accessing' }
GeminiEmbeddingsClient class >> default [

	^ defaultInstance ifNil: [ defaultInstance := self new ]
]

{ #category : 'accessing' }
GeminiEmbeddingsClient class >> default: aClient [

	defaultInstance := aClient
]

{ #category : 'constants' }
GeminiEmbeddingsClient class >> defaultBaseEndpointUrl [

	^ 'https://generativelanguage.googleapis.com/v1beta'
]

{ #category : 'constants' }
GeminiEmbeddingsClient class >> defaultModel [

	^ 'gemini-embedding-001'
]

{ #category : 'constants' }
GeminiEmbeddingsClient class >> defaultOutputDimensionality [

	^ 768
]

{ #category : 'accessing' }
GeminiEmbeddingsClient class >> resetDefault [

	defaultInstance := nil
]

{ #category : 'instance creation' }
GeminiEmbeddingsClient class >> withApiKey: anApiKeyString [

	^ self new
		  apiKey: anApiKeyString;
		  yourself
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> apiKey [

	^ apiKey
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> apiKey: aString [

	apiKey := aString
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> apiKeyResolver [

	^ apiKeyResolver ifNil: [ [ self class apiKeyFromEnvironment ] ]
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> apiKeyResolver: aZeroArgBlock [

	apiKeyResolver := aZeroArgBlock
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> baseEndpointUrl [

	^ baseEndpointUrl
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> baseEndpointUrl: aUrlString [

	baseEndpointUrl := aUrlString
]

{ #category : 'private' }
GeminiEmbeddingsClient >> buildHttpRequestForAction: actionString payload: aPayloadDictionary [

	| resolvedKey url headers jsonBody request |
	resolvedKey := self resolveApiKey.
	(baseEndpointUrl isNil or: [ baseEndpointUrl isEmpty ]) ifTrue: [
		AIConfigurationError signal: 'GeminiEmbeddingsClient baseEndpointUrl must not be empty.' ].
	url := (baseEndpointUrl endsWith: '/')
		       ifTrue: [ baseEndpointUrl allButLast ]
		       ifFalse: [ baseEndpointUrl ].
	url := url , '/' , (wireCodec qualifiedModelNameFor: model) , ':' , actionString.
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

{ #category : 'embedding' }
GeminiEmbeddingsClient >> embed: anInput [

	^ self embed: anInput taskType: nil title: nil
]

{ #category : 'embedding' }
GeminiEmbeddingsClient >> embed: anInput taskType: aTaskTypeOrNil [

	^ self embed: anInput taskType: aTaskTypeOrNil title: nil
]

{ #category : 'embedding' }
GeminiEmbeddingsClient >> embed: anInput taskType: aTaskTypeOrNil title: aTitleOrNil [

	| payload request response |
	payload := wireCodec
		           encodeEmbedRequestForModel: model
		           input: anInput
		           taskType: aTaskTypeOrNil
		           title: aTitleOrNil
		           outputDimensionality: outputDimensionality.
	request := self buildHttpRequestForAction: 'embedContent' payload: payload.
	response := self transport send: request.
	^ wireCodec
		  decodeEmbedHttpResponse: response
		  jsonCodec: self jsonCodec
		  normalize: normalizeVectors
]

{ #category : 'embedding' }
GeminiEmbeddingsClient >> embedAll: aCollection [

	^ self embedAll: aCollection taskType: nil titles: nil
]

{ #category : 'embedding' }
GeminiEmbeddingsClient >> embedAll: aCollection taskType: aTaskTypeOrNil [

	^ self embedAll: aCollection taskType: aTaskTypeOrNil titles: nil
]

{ #category : 'embedding' }
GeminiEmbeddingsClient >> embedAll: aCollection taskType: aTaskTypeOrNil titles: aTitleCollectionOrNil [

	| items total results start end chunk chunkTitles payload request response |
	items := aCollection asArray.
	total := items size.
	total = 0 ifTrue: [ ^ #(  ) ].
	(aTitleCollectionOrNil notNil and: [ aTitleCollectionOrNil size ~= total ]) ifTrue: [
		AIValidationError signal: 'Titles collection size must match inputs collection size.' ].
	results := OrderedCollection new: total.
	start := 1.
	[ start <= total ] whileTrue: [
		end := (start + maxBatchSize - 1) min: total.
		chunk := items copyFrom: start to: end.
		chunkTitles := aTitleCollectionOrNil ifNotNil: [
			               aTitleCollectionOrNil asArray copyFrom: start to: end ].
		payload := wireCodec
			           encodeBatchEmbedRequestForModel: model
			           inputs: chunk
			           taskType: aTaskTypeOrNil
			           titles: chunkTitles
			           outputDimensionality: outputDimensionality.
		request := self buildHttpRequestForAction: 'batchEmbedContents' payload: payload.
		response := self transport send: request.
		results addAll: (wireCodec
				 decodeBatchEmbedHttpResponse: response
				 expectedCount: chunk size
				 jsonCodec: self jsonCodec
				 normalize: normalizeVectors).
		start := end + 1 ].
	^ results asArray
]

{ #category : 'embedding' }
GeminiEmbeddingsClient >> effectiveDocumentTaskType [

	^ self supportsTaskType
		  ifTrue: [ 'RETRIEVAL_DOCUMENT' ]
		  ifFalse: [ 'EMB2_DOCUMENT' ]
]

{ #category : 'embedding' }
GeminiEmbeddingsClient >> effectiveQueryTaskType [

	^ self supportsTaskType
		  ifTrue: [ 'RETRIEVAL_QUERY' ]
		  ifFalse: [ 'EMB2_QUERY' ]
]

{ #category : 'embedding' }
GeminiEmbeddingsClient >> embedCodeQuery: anInput [

	self supportsTaskType ifFalse: [
		^ self
			  embed: (self formatEmbedding2Input: anInput prefix: 'task: code retrieval | query: ')
			  taskType: nil
			  title: nil ].
	^ self embed: anInput taskType: 'CODE_RETRIEVAL_QUERY' title: nil
]

{ #category : 'embedding' }
GeminiEmbeddingsClient >> embedDocument: anInput [

	^ self embedDocument: anInput title: nil
]

{ #category : 'embedding' }
GeminiEmbeddingsClient >> embedDocument: anInput title: aTitleOrNil [

	self supportsTaskType ifFalse: [
		^ self
			  embed: (self formatEmbedding2Document: anInput title: aTitleOrNil)
			  taskType: nil
			  title: nil ].
	^ self embed: anInput taskType: 'RETRIEVAL_DOCUMENT' title: aTitleOrNil
]

{ #category : 'embedding' }
GeminiEmbeddingsClient >> embedDocuments: aCollection [

	self supportsTaskType ifFalse: [
		^ self
			  embedAll: (aCollection collect: [ :item |
					   self formatEmbedding2Document: item title: nil ])
			  taskType: nil
			  titles: nil ].
	^ self embedAll: aCollection taskType: 'RETRIEVAL_DOCUMENT' titles: nil
]

{ #category : 'embedding' }
GeminiEmbeddingsClient >> embedQuery: anInput [

	self supportsTaskType ifFalse: [
		^ self
			  embed: (self formatEmbedding2Input: anInput prefix: 'task: search result | query: ')
			  taskType: nil
			  title: nil ].
	^ self embed: anInput taskType: 'RETRIEVAL_QUERY' title: nil
]

{ #category : 'private' }
GeminiEmbeddingsClient >> formatEmbedding2Document: anInput title: aTitleOrNil [

	| titleLabel |
	titleLabel := (aTitleOrNil notNil and: [ aTitleOrNil asString notEmpty ])
		              ifTrue: [ aTitleOrNil asString ]
		              ifFalse: [ 'none' ].
	^ self
		  formatEmbedding2Input: anInput
		  prefix: 'title: ' , titleLabel , ' | text: '
]

{ #category : 'private' }
GeminiEmbeddingsClient >> formatEmbedding2Input: anInput prefix: aPrefixString [

	anInput isString ifTrue: [ ^ aPrefixString , anInput ].
	(anInput isKindOf: AITextContent) ifTrue: [
		^ AITextContent text: aPrefixString , anInput text ].
	^ anInput
]

{ #category : 'testing' }
GeminiEmbeddingsClient >> supportsTaskType [
	"Multimodal gemini-embedding-2* models do not accept taskType, unlike gemini-embedding-001."

	| short |
	short := wireCodec shortModelNameFor: model.
	^ (short asLowercase beginsWith: 'gemini-embedding-2') not
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> extraHeaders [

	^ extraHeaders
]

{ #category : 'configuring' }
GeminiEmbeddingsClient >> headerAt: aHeaderName put: aHeaderValue [

	extraHeaders at: aHeaderName asString put: aHeaderValue asString
]

{ #category : 'initialization' }
GeminiEmbeddingsClient >> initialize [

	super initialize.
	model := self class defaultModel.
	baseEndpointUrl := self class defaultBaseEndpointUrl.
	outputDimensionality := self class defaultOutputDimensionality.
	normalizeVectors := true.
	maxBatchSize := GeminiEmbeddingsCodec maxBatchRequests.
	transport := nil.
	jsonCodec := nil.
	wireCodec := GeminiEmbeddingsCodec new.
	timeoutSeconds := 30.
	extraHeaders := OrderedDictionary new
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> jsonCodec [

	^ jsonCodec ifNil: [ AIJsonCodec default ]
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> jsonCodec: anAIJsonCodec [

	jsonCodec := anAIJsonCodec
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> maxBatchSize [

	^ maxBatchSize
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> maxBatchSize: anInteger [

	(anInteger isInteger and: [
		 anInteger between: 1 and: GeminiEmbeddingsCodec maxBatchRequests ]) ifFalse: [
		AIValidationError signal:
			'maxBatchSize must be between 1 and '
			, GeminiEmbeddingsCodec maxBatchRequests printString , '.' ].
	maxBatchSize := anInteger
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> model [

	^ model
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> model: aModelString [

	model := aModelString
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> normalizeVectors [

	^ normalizeVectors
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> normalizeVectors: aBoolean [

	normalizeVectors := aBoolean == true
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> outputDimensionality [

	^ outputDimensionality
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> outputDimensionality: anIntegerOrNil [

	outputDimensionality := anIntegerOrNil
]

{ #category : 'private' }
GeminiEmbeddingsClient >> resolveApiKey [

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
GeminiEmbeddingsClient >> timeoutSeconds [

	^ timeoutSeconds
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> timeoutSeconds: aNumber [

	timeoutSeconds := aNumber
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> transport [

	^ transport ifNil: [ AIHttpTransport default ]
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> transport: anAIHttpTransport [

	transport := anAIHttpTransport
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> wireCodec [

	^ wireCodec
]

{ #category : 'accessing' }
GeminiEmbeddingsClient >> wireCodec: aCodec [

	wireCodec := aCodec
]
