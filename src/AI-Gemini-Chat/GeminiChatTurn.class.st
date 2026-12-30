"
I summarize a completed (or cancelled) multi-round user->model turn executed by `GeminiChatSession`, aggregating all intermediate HTTP `responses`, executed `toolCalls` and `toolResults`, final model `text` (and separate `thoughtText`), `finishReason`, `isTruncated` / `isCancelled` flags, and summed `AIUsage` across all rounds in the turn.
"
Class {
	#name : 'GeminiChatTurn',
	#superclass : 'Object',
	#instVars : [
		'userMessage',
		'finalMessage',
		'responses',
		'toolCalls',
		'toolResults',
		'usage',
		'finishReason',
		'isTruncated',
		'isCancelled',
		'model'
	],
	#category : 'AI-Gemini-Chat-Model',
	#package : 'AI-Gemini-Chat',
	#tag : 'Model'
}

{ #category : 'utilities' }
GeminiChatTurn class >> aggregateUsageFromUsages: usagesCollection [

	| agg byModality |
	agg := AIUsage new.
	byModality := OrderedDictionary new.
	usagesCollection do: [ :u |
		u ifNotNil: [
			agg totalInputTokens: agg totalInputTokens + u totalInputTokens.
			agg totalOutputTokens: agg totalOutputTokens + u totalOutputTokens.
			agg totalTokens: agg totalTokens + u totalTokens.
			agg totalCachedTokens: agg totalCachedTokens + u totalCachedTokens.
			agg totalToolUseTokens: agg totalToolUseTokens + u totalToolUseTokens.
			agg totalThoughtTokens: agg totalThoughtTokens + u totalThoughtTokens.
			u inputTokensByModality keysAndValuesDo: [ :mod :cnt |
				byModality
					at: mod
					put: (byModality at: mod ifAbsent: [ 0 ]) + cnt ] ] ].
	agg inputTokensByModality: byModality.
	^ agg
]

{ #category : 'accessing' }
GeminiChatTurn >> finalMessage [

	^ finalMessage
]

{ #category : 'accessing' }
GeminiChatTurn >> finalMessage: aGeminiChatMessage [

	finalMessage := aGeminiChatMessage
]

{ #category : 'accessing' }
GeminiChatTurn >> finishReason [

	^ finishReason
]

{ #category : 'accessing' }
GeminiChatTurn >> finishReason: aString [

	finishReason := aString
]

{ #category : 'initialization' }
GeminiChatTurn >> initialize [

	super initialize.
	responses := #(  ).
	toolCalls := #(  ).
	toolResults := #(  ).
	usage := AIUsage new.
	finishReason := 'STOP'.
	isTruncated := false.
	isCancelled := false
]

{ #category : 'testing' }
GeminiChatTurn >> isCancelled [

	^ isCancelled == true
]

{ #category : 'accessing' }
GeminiChatTurn >> isCancelled: aBoolean [

	isCancelled := aBoolean == true
]

{ #category : 'testing' }
GeminiChatTurn >> isTruncated [

	^ isTruncated == true
]

{ #category : 'accessing' }
GeminiChatTurn >> isTruncated: aBoolean [

	isTruncated := aBoolean == true
]

{ #category : 'accessing' }
GeminiChatTurn >> model [

	^ model
]

{ #category : 'accessing' }
GeminiChatTurn >> model: aString [

	model := aString
]

{ #category : 'printing' }
GeminiChatTurn >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: (model ifNil: [ '?' ]);
		nextPutAll: ' rounds=';
		print: self roundsCount;
		nextPutAll: ' toolCalls=';
		print: toolCalls size;
		nextPutAll: ' finish=';
		nextPutAll: (finishReason ifNil: [ 'STOP' ]);
		nextPut: $)
]

{ #category : 'accessing' }
GeminiChatTurn >> responses [

	^ responses
]

{ #category : 'accessing' }
GeminiChatTurn >> responses: anArray [

	responses := anArray ifNil: [ #(  ) ] ifNotNil: [ :a | a asArray ].
	usage := self class aggregateUsageFromUsages:
		         (responses collect: [ :r | r usage ])
]

{ #category : 'accessing' }
GeminiChatTurn >> roundsCount [

	^ responses size
]

{ #category : 'accessing' }
GeminiChatTurn >> text [

	^ finalMessage ifNil: [ '' ] ifNotNil: [ finalMessage text ]
]

{ #category : 'accessing' }
GeminiChatTurn >> thoughtText [

	^ String streamContents: [ :stream |
		  responses withIndexDo: [ :resp :idx |
			  | t |
			  t := resp thoughtText.
			  t notEmpty ifTrue: [
				  stream position > 0 ifTrue: [ stream lf ].
				  stream nextPutAll: t ] ] ]
]

{ #category : 'accessing' }
GeminiChatTurn >> toolCalls [

	^ toolCalls
]

{ #category : 'accessing' }
GeminiChatTurn >> toolCalls: anArray [

	toolCalls := anArray ifNil: [ #(  ) ] ifNotNil: [ :a | a asArray ]
]

{ #category : 'accessing' }
GeminiChatTurn >> toolResults [

	^ toolResults
]

{ #category : 'accessing' }
GeminiChatTurn >> toolResults: anArray [

	toolResults := anArray ifNil: [ #(  ) ] ifNotNil: [ :a | a asArray ]
]

{ #category : 'accessing' }
GeminiChatTurn >> usage [

	^ usage
]

{ #category : 'accessing' }
GeminiChatTurn >> usage: anAIUsage [

	usage := anAIUsage
]

{ #category : 'accessing' }
GeminiChatTurn >> userMessage [

	^ userMessage
]

{ #category : 'accessing' }
GeminiChatTurn >> userMessage: aGeminiChatMessage [

	userMessage := aGeminiChatMessage
]
