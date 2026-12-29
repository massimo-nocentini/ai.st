"
I isolate Google's Gemini Embeddings REST wire schema (`POST /v1beta/models/{model}:embedContent` and `:batchEmbedContents`), normalizing returned `values` arrays into L2-normalized `Float32Array` vectors (essential when using Matryoshka `outputDimensionality` truncation such as `768` or `1536`).
"
Class {
	#name : 'GeminiEmbeddingsCodec',
	#superclass : 'Object',
	#instVars : [
		'contentCodec'
	],
	#category : 'AI-Gemini-Embeddings-Client',
	#package : 'AI-Gemini-Embeddings',
	#tag : 'Client'
}

{ #category : 'constants' }
GeminiEmbeddingsCodec class >> maxBatchRequests [

	^ 100
]

{ #category : 'constants' }
GeminiEmbeddingsCodec class >> supportedTaskTypes [

	^ #( 'TASK_TYPE_UNSPECIFIED' 'RETRIEVAL_QUERY' 'RETRIEVAL_DOCUMENT' 'SEMANTIC_SIMILARITY' 'CLASSIFICATION' 'CLUSTERING' 'QUESTION_ANSWERING' 'FACT_VERIFICATION' 'CODE_RETRIEVAL_QUERY' )
]

{ #category : 'decoding' }
GeminiEmbeddingsCodec >> decodeBatchEmbedHttpResponse: anAIHttpResponse expectedCount: expectedInteger jsonCodec: anAIJsonCodec normalize: normalizeBoolean [

	| parsed rawList vectors |
	anAIHttpResponse isSuccess ifFalse: [
		contentCodec signalHttpErrorFor: anAIHttpResponse jsonCodec: anAIJsonCodec ].
	parsed := anAIJsonCodec decode: anAIHttpResponse body.
	(parsed isNil or: [ parsed isDictionary not ]) ifTrue: [
		AIResponseFormatError signal: 'Gemini batchEmbedContents response must be a JSON object.' ].
	rawList := parsed at: 'embeddings' ifAbsent: [
		           AIResponseFormatError signal:
			           'Gemini batchEmbedContents response is missing ''embeddings'' array.' ].
	(rawList isCollection and: [ rawList isDictionary not ]) ifFalse: [
		AIResponseFormatError signal: 'Gemini ''embeddings'' field must be a JSON array.' ].
	rawList size = expectedInteger ifFalse: [
		AIResponseFormatError signal:
			'Gemini batchEmbedContents returned ' , rawList size printString
			, ' embeddings for ' , expectedInteger printString , ' requests.' ].
	vectors := Array new: expectedInteger.
	rawList withIndexDo: [ :embeddingDict :idx |
		vectors at: idx put: (self decodeEmbeddingObject: embeddingDict normalize: normalizeBoolean) ].
	^ vectors
]

{ #category : 'decoding' }
GeminiEmbeddingsCodec >> decodeEmbedHttpResponse: anAIHttpResponse jsonCodec: anAIJsonCodec normalize: normalizeBoolean [

	| parsed embeddingDict |
	anAIHttpResponse isSuccess ifFalse: [
		contentCodec signalHttpErrorFor: anAIHttpResponse jsonCodec: anAIJsonCodec ].
	parsed := anAIJsonCodec decode: anAIHttpResponse body.
	(parsed isNil or: [ parsed isDictionary not ]) ifTrue: [
		AIResponseFormatError signal: 'Gemini embedContent response must be a JSON object.' ].
	embeddingDict := parsed at: 'embedding' ifAbsent: [
		                 AIResponseFormatError signal:
			                 'Gemini embedContent response is missing ''embedding'' object.' ].
	^ self decodeEmbeddingObject: embeddingDict normalize: normalizeBoolean
]

{ #category : 'decoding' }
GeminiEmbeddingsCodec >> decodeEmbeddingObject: aDictionary normalize: normalizeBoolean [

	| values |
	(aDictionary isNil or: [ aDictionary isDictionary not ]) ifTrue: [
		AIResponseFormatError signal: 'Gemini embedding entry must be a JSON object.' ].
	values := aDictionary at: 'values' ifAbsent: [
		          AIResponseFormatError signal: 'Gemini embedding entry is missing ''values'' array.' ].
	^ normalizeBoolean
		  ifTrue: [ AIVectorMath normalizedCopyOf: values ]
		  ifFalse: [ AIVectorMath coerceFloat32Array: values ]
]

{ #category : 'encoding' }
GeminiEmbeddingsCodec >> encodeBatchEmbedRequestForModel: aModelString inputs: anInputCollection taskType: aTaskTypeOrNil titles: aTitleCollectionOrNil outputDimensionality: aDimOrNil [

	| items requests |
	items := anInputCollection asArray.
	items isEmpty ifTrue: [
		AIValidationError signal: 'batchEmbedContents requires at least 1 input.' ].
	items size > self class maxBatchRequests ifTrue: [
		AIValidationError signal:
			'Gemini batchEmbedContents supports at most '
			, self class maxBatchRequests printString , ' inputs per call (got '
			, items size printString , ').' ].
	(aTitleCollectionOrNil notNil and: [ aTitleCollectionOrNil size ~= items size ]) ifTrue: [
		AIValidationError signal: 'Titles collection size must match inputs collection size.' ].
	requests := items withIndexCollect: [ :input :idx |
		            | title |
		            title := aTitleCollectionOrNil ifNotNil: [ aTitleCollectionOrNil at: idx ].
		            self
			            encodeEmbedRequestForModel: aModelString
			            input: input
			            taskType: aTaskTypeOrNil
			            title: title
			            outputDimensionality: aDimOrNil ].
	^ OrderedDictionary new
		  at: 'requests' put: requests;
		  yourself
]

{ #category : 'encoding' }
GeminiEmbeddingsCodec >> encodeEmbedRequestForModel: aModelString input: anInput taskType: aTaskTypeOrNil title: aTitleOrNil outputDimensionality: aDimOrNil [

	| payload modelResource normalizedTask |
	modelResource := self qualifiedModelNameFor: aModelString.
	payload := OrderedDictionary new.
	payload at: 'model' put: modelResource.
	payload at: 'content' put: (contentCodec encodeContent: anInput).
	aTaskTypeOrNil ifNotNil: [ :tt |
		normalizedTask := tt asString asUppercase.
		(self class supportedTaskTypes includes: normalizedTask) ifFalse: [
			AIValidationError signal: 'Unsupported Gemini embedding taskType: ' , tt asString ].
		payload at: 'taskType' put: normalizedTask ].
	(aTitleOrNil notNil and: [ aTitleOrNil asString notEmpty ]) ifTrue: [
		payload at: 'title' put: aTitleOrNil asString ].
	aDimOrNil ifNotNil: [ :dim |
		(dim isInteger and: [ dim >= 1 ]) ifFalse: [
			AIValidationError signal: 'outputDimensionality must be a positive Integer.' ].
		payload at: 'outputDimensionality' put: dim ].
	^ payload
]

{ #category : 'initialization' }
GeminiEmbeddingsCodec >> initialize [

	super initialize.
	contentCodec := AIGeminiContentCodec new
]

{ #category : 'encoding' }
GeminiEmbeddingsCodec >> qualifiedModelNameFor: aModelString [

	| trimmed |
	(aModelString isNil or: [ aModelString isString not or: [ aModelString isEmpty ] ])
		ifTrue: [ AIConfigurationError signal: 'Gemini embedding model must be a non-empty String.' ].
	trimmed := aModelString.
	((trimmed beginsWith: 'models/') or: [ trimmed beginsWith: 'tunedModels/' ]) ifTrue: [
		^ trimmed ].
	^ 'models/' , trimmed
]

{ #category : 'encoding' }
GeminiEmbeddingsCodec >> shortModelNameFor: aModelString [

	| qualified |
	qualified := self qualifiedModelNameFor: aModelString.
	(qualified beginsWith: 'models/') ifTrue: [
		^ qualified allButFirst: 'models/' size ].
	^ qualified
]
