"
I am an `AIHttpTransport` backed by a Smalltalk block `[ :anAIHttpRequest | anAIHttpResponse ]`.
I record every sent `AIHttpRequest` so unit tests and record/replay harnesses can assert exact URLs, headers, and JSON payloads completely offline.
"
Class {
	#name : 'AIBlockHttpTransport',
	#superclass : 'AIHttpTransport',
	#instVars : [
		'handlerBlock',
		'recordedRequests'
	],
	#category : 'AI-Core-Transport',
	#package : 'AI-Core',
	#tag : 'Transport'
}

{ #category : 'instance creation' }
AIBlockHttpTransport class >> on: aBlock [

	^ self new
		  handlerBlock: aBlock;
		  yourself
]

{ #category : 'instance creation' }
AIBlockHttpTransport class >> returningJson: aJsonString [

	^ self on: [ :request | AIHttpResponse ok: aJsonString ]
]

{ #category : 'instance creation' }
AIBlockHttpTransport class >> returningStatus: anInteger body: aBodyString [

	^ self on: [ :request | AIHttpResponse statusCode: anInteger body: aBodyString ]
]

{ #category : 'accessing' }
AIBlockHttpTransport >> handlerBlock [

	^ handlerBlock
]

{ #category : 'accessing' }
AIBlockHttpTransport >> handlerBlock: aBlock [

	handlerBlock := aBlock
]

{ #category : 'initialization' }
AIBlockHttpTransport >> initialize [

	super initialize.
	recordedRequests := OrderedCollection new
]

{ #category : 'accessing' }
AIBlockHttpTransport >> lastRequest [

	^ recordedRequests ifEmpty: [ nil ] ifNotEmpty: [ recordedRequests last ]
]

{ #category : 'accessing' }
AIBlockHttpTransport >> recordedRequests [

	^ recordedRequests
]

{ #category : 'initialization' }
AIBlockHttpTransport >> reset [

	recordedRequests removeAll
]

{ #category : 'sending' }
AIBlockHttpTransport >> send: anAIHttpRequest [

	| result |
	recordedRequests add: anAIHttpRequest.
	handlerBlock ifNil: [
		AIConfigurationError signal: 'AIBlockHttpTransport has no handlerBlock configured.' ].
	result := handlerBlock cull: anAIHttpRequest.
	(result isKindOf: AIHttpResponse) ifTrue: [ ^ result ].
	result isString ifTrue: [ ^ AIHttpResponse ok: result ].
	AIResponseFormatError signal:
		'AIBlockHttpTransport handler must return an AIHttpResponse or JSON String.'
]
