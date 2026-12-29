"
I represent token usage metadata returned by an AI API call, including per-modality input token breakdowns and optional cached/tool-use/thought token counters.
"
Class {
	#name : 'AIUsage',
	#superclass : 'Object',
	#instVars : [
		'totalInputTokens',
		'totalOutputTokens',
		'totalTokens',
		'totalCachedTokens',
		'totalToolUseTokens',
		'totalThoughtTokens',
		'inputTokensByModality'
	],
	#category : 'AI-Core-Model',
	#package : 'AI-Core',
	#tag : 'Model'
}

{ #category : 'instance creation' }
AIUsage class >> fromGeminiUsageMetadata: aDictionary [

	| byModality rawDetails |
	(aDictionary isNil or: [ aDictionary isDictionary not ]) ifTrue: [ ^ self new ].
	byModality := OrderedDictionary new.
	rawDetails := aDictionary at: 'promptTokensDetails' ifAbsent: [
		              aDictionary at: 'prompt_tokens_details' ifAbsent: [ #(  ) ] ].
	rawDetails isCollection ifTrue: [
		rawDetails do: [ :entry |
			entry isDictionary ifTrue: [
				| modality tokens |
				modality := entry at: 'modality' ifAbsent: [ nil ].
				tokens := entry at: 'tokenCount' ifAbsent: [
					          entry at: 'token_count' ifAbsent: [ 0 ] ].
				modality ifNotNil: [
					byModality at: modality asString asLowercase put: (tokens ifNil: [ 0 ]) ] ] ] ].
	^ self new
		  totalInputTokens: ((aDictionary
				    at: 'promptTokenCount'
				    ifAbsent: [ aDictionary at: 'prompt_token_count' ifAbsent: [ 0 ] ]) ifNil: [ 0 ]);
		  totalOutputTokens: ((aDictionary
				    at: 'candidatesTokenCount'
				    ifAbsent: [ aDictionary at: 'candidates_token_count' ifAbsent: [ 0 ] ]) ifNil: [ 0 ]);
		  totalTokens: ((aDictionary
				    at: 'totalTokenCount'
				    ifAbsent: [ aDictionary at: 'total_token_count' ifAbsent: [ 0 ] ]) ifNil: [ 0 ]);
		  totalCachedTokens: ((aDictionary
				    at: 'cachedContentTokenCount'
				    ifAbsent: [ aDictionary at: 'cached_content_token_count' ifAbsent: [ 0 ] ]) ifNil: [ 0 ]);
		  totalToolUseTokens: ((aDictionary
				    at: 'toolUsePromptTokenCount'
				    ifAbsent: [ aDictionary at: 'tool_use_prompt_token_count' ifAbsent: [ 0 ] ]) ifNil: [ 0 ]);
		  totalThoughtTokens: ((aDictionary
				    at: 'thoughtsTokenCount'
				    ifAbsent: [ aDictionary at: 'thoughts_token_count' ifAbsent: [ 0 ] ]) ifNil: [ 0 ]);
		  inputTokensByModality: byModality;
		  yourself
]

{ #category : 'instance creation' }
AIUsage class >> fromJsonDictionary: aDictionary [

	| byModality rawModalities |
	(aDictionary isNil or: [ aDictionary isDictionary not ]) ifTrue: [ ^ self new ].
	byModality := OrderedDictionary new.
	rawModalities := aDictionary at: 'input_tokens_by_modality' ifAbsent: [ #(  ) ].
	rawModalities isCollection ifTrue: [
		rawModalities do: [ :entry |
			entry isDictionary ifTrue: [
				| modality tokens |
				modality := entry at: 'modality' ifAbsent: [ nil ].
				tokens := entry at: 'tokens' ifAbsent: [ 0 ].
				modality ifNotNil: [ byModality at: modality asString put: (tokens ifNil: [ 0 ]) ] ] ] ].
	^ self new
		  totalInputTokens: ((aDictionary at: 'total_input_tokens' ifAbsent: [ 0 ]) ifNil: [ 0 ]);
		  totalOutputTokens: ((aDictionary at: 'total_output_tokens' ifAbsent: [ 0 ]) ifNil: [ 0 ]);
		  totalTokens: ((aDictionary at: 'total_tokens' ifAbsent: [ 0 ]) ifNil: [ 0 ]);
		  totalCachedTokens: ((aDictionary at: 'total_cached_tokens' ifAbsent: [ 0 ]) ifNil: [ 0 ]);
		  totalToolUseTokens: ((aDictionary at: 'total_tool_use_tokens' ifAbsent: [ 0 ]) ifNil: [ 0 ]);
		  totalThoughtTokens: ((aDictionary at: 'total_thought_tokens' ifAbsent: [ 0 ]) ifNil: [ 0 ]);
		  inputTokensByModality: byModality;
		  yourself
]

{ #category : 'initialization' }
AIUsage >> initialize [

	super initialize.
	totalInputTokens := 0.
	totalOutputTokens := 0.
	totalTokens := 0.
	totalCachedTokens := 0.
	totalToolUseTokens := 0.
	totalThoughtTokens := 0.
	inputTokensByModality := OrderedDictionary new
]

{ #category : 'accessing' }
AIUsage >> inputTokensByModality [

	^ inputTokensByModality
]

{ #category : 'accessing' }
AIUsage >> inputTokensByModality: anOrderedDictionary [

	inputTokensByModality := anOrderedDictionary
]

{ #category : 'accessing' }
AIUsage >> inputTokensForModality: aModalityString [

	^ inputTokensByModality at: aModalityString asString ifAbsent: [ 0 ]
]

{ #category : 'printing' }
AIUsage >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: 'in=';
		print: totalInputTokens;
		nextPutAll: ' out=';
		print: totalOutputTokens;
		nextPutAll: ' total=';
		print: totalTokens;
		nextPut: $)
]

{ #category : 'accessing' }
AIUsage >> totalCachedTokens [

	^ totalCachedTokens
]

{ #category : 'accessing' }
AIUsage >> totalCachedTokens: anInteger [

	totalCachedTokens := anInteger
]

{ #category : 'accessing' }
AIUsage >> totalInputTokens [

	^ totalInputTokens
]

{ #category : 'accessing' }
AIUsage >> totalInputTokens: anInteger [

	totalInputTokens := anInteger
]

{ #category : 'accessing' }
AIUsage >> totalOutputTokens [

	^ totalOutputTokens
]

{ #category : 'accessing' }
AIUsage >> totalOutputTokens: anInteger [

	totalOutputTokens := anInteger
]

{ #category : 'accessing' }
AIUsage >> totalThoughtTokens [

	^ totalThoughtTokens
]

{ #category : 'accessing' }
AIUsage >> totalThoughtTokens: anInteger [

	totalThoughtTokens := anInteger
]

{ #category : 'accessing' }
AIUsage >> totalTokens [

	^ totalTokens
]

{ #category : 'accessing' }
AIUsage >> totalTokens: anInteger [

	totalTokens := anInteger
]

{ #category : 'accessing' }
AIUsage >> totalToolUseTokens [

	^ totalToolUseTokens
]

{ #category : 'accessing' }
AIUsage >> totalToolUseTokens: anInteger [

	totalToolUseTokens := anInteger
]
