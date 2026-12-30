"
I represent a single decoded `:generateContent` HTTP round returned by `GeminiChatCodec`, holding the `GeminiChatMessage` (`role = 'model'`), `finishReason`, optional `finishMessage`, `isTruncated` flag (`true` on `MAX_TOKENS`), `AIUsage` token metadata, and `model`.
"
Class {
	#name : 'GeminiChatResponse',
	#superclass : 'Object',
	#instVars : [
		'message',
		'finishReason',
		'finishMessage',
		'isTruncated',
		'usage',
		'model',
		'rawDictionary'
	],
	#category : 'AI-Gemini-Chat-Model',
	#package : 'AI-Gemini-Chat',
	#tag : 'Model'
}

{ #category : 'accessing' }
GeminiChatResponse >> finishMessage [

	^ finishMessage
]

{ #category : 'accessing' }
GeminiChatResponse >> finishMessage: aStringOrNil [

	finishMessage := aStringOrNil
]

{ #category : 'accessing' }
GeminiChatResponse >> finishReason [

	^ finishReason
]

{ #category : 'accessing' }
GeminiChatResponse >> finishReason: aString [

	finishReason := aString
]

{ #category : 'testing' }
GeminiChatResponse >> hasToolCalls [

	^ self toolCalls notEmpty
]

{ #category : 'initialization' }
GeminiChatResponse >> initialize [

	super initialize.
	finishReason := 'STOP'.
	isTruncated := false.
	usage := AIUsage new
]

{ #category : 'testing' }
GeminiChatResponse >> isTruncated [

	^ isTruncated == true
]

{ #category : 'accessing' }
GeminiChatResponse >> isTruncated: aBoolean [

	isTruncated := aBoolean == true
]

{ #category : 'accessing' }
GeminiChatResponse >> message [

	^ message
]

{ #category : 'accessing' }
GeminiChatResponse >> message: aGeminiChatMessage [

	message := aGeminiChatMessage
]

{ #category : 'accessing' }
GeminiChatResponse >> model [

	^ model
]

{ #category : 'accessing' }
GeminiChatResponse >> model: aString [

	model := aString
]

{ #category : 'printing' }
GeminiChatResponse >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: (model ifNil: [ '?' ]);
		nextPutAll: ' finish=';
		nextPutAll: (finishReason ifNil: [ 'STOP' ]).
	self hasToolCalls ifTrue: [
		aStream
			nextPutAll: ' toolCalls=';
			print: self toolCalls size ].
	aStream nextPut: $)
]

{ #category : 'accessing' }
GeminiChatResponse >> rawDictionary [

	^ rawDictionary
]

{ #category : 'accessing' }
GeminiChatResponse >> rawDictionary: aDictionary [

	rawDictionary := aDictionary
]

{ #category : 'accessing' }
GeminiChatResponse >> rawParts [

	^ message ifNil: [ #(  ) ] ifNotNil: [ message rawParts ]
]

{ #category : 'accessing' }
GeminiChatResponse >> text [

	^ message ifNil: [ '' ] ifNotNil: [ message text ]
]

{ #category : 'accessing' }
GeminiChatResponse >> thoughtText [

	^ message ifNil: [ '' ] ifNotNil: [ message thoughtText ]
]

{ #category : 'accessing' }
GeminiChatResponse >> toolCalls [

	self isTruncated ifTrue: [ ^ #(  ) ].
	^ message ifNil: [ #(  ) ] ifNotNil: [ message toolCalls ]
]

{ #category : 'accessing' }
GeminiChatResponse >> usage [

	^ usage
]

{ #category : 'accessing' }
GeminiChatResponse >> usage: anAIUsage [

	usage := anAIUsage
]
