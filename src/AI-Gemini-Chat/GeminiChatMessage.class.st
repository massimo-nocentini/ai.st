"
I represent a single `'user'` or `'model'` message in a `GeminiChatSession` conversation history.

Invariants:
- Model messages preserve `rawParts` **verbatim** (`Array` of `Dictionary` from `candidates[0].content.parts`, preserving `thought`, `thoughtSignature`, `functionCall`, `id`, and any future Gemini fields untouched).
- `text` concatenates ONLY non-thought `'text'` parts (`(part at: 'thought' ifAbsent: [ false ]) ~= true`); `thoughtText` concatenates `'thought' == true` parts so internal model thoughts never leak into final assistant answers.
- Tool-response `'user'` messages hold `toolResults` (`Array` of `AIToolResult`) and encode `functionResponse` parts on demand with multimodal capability & context-pruning options.
"
Class {
	#name : 'GeminiChatMessage',
	#superclass : 'Object',
	#instVars : [
		'role',
		'rawParts',
		'toolCalls',
		'toolResults',
		'timestamp'
	],
	#category : 'AI-Gemini-Chat-Model',
	#package : 'AI-Gemini-Chat',
	#tag : 'Model'
}

{ #category : 'instance creation' }
GeminiChatMessage class >> modelRawParts: partsArray toolCalls: callsArray [

	^ self new
		  role: 'model';
		  rawParts: (partsArray ifNil: [ #(  ) ] ifNotNil: [ :p | p asArray ]);
		  toolCalls: (callsArray ifNil: [ #(  ) ] ifNotNil: [ :c | c asArray ]);
		  yourself
]

{ #category : 'instance creation' }
GeminiChatMessage class >> modelText: aString [

	^ self
		  modelRawParts: { (OrderedDictionary new
				   at: 'text' put: aString asString;
				   yourself) }
		  toolCalls: #(  )
]

{ #category : 'instance creation' }
GeminiChatMessage class >> toolResults: aToolResultCollection [

	^ self new
		  role: 'user';
		  toolResults: aToolResultCollection asArray;
		  yourself
]

{ #category : 'instance creation' }
GeminiChatMessage class >> userInput: anInput contentCodec: aContentCodec [

	| encoded |
	encoded := aContentCodec encodeUserContent: anInput.
	^ self new
		  role: 'user';
		  rawParts: (encoded at: 'parts');
		  yourself
]

{ #category : 'converting' }
GeminiChatMessage >> asGeminiContentDictionary [

	^ self asGeminiContentDictionaryWithOptions: OrderedDictionary new
]

{ #category : 'converting' }
GeminiChatMessage >> asGeminiContentDictionaryWithOptions: optionsDict [

	| frParts siblingMedia encodedParts |
	self isToolResponseMessage ifTrue: [
		frParts := OrderedCollection new: toolResults size.
		siblingMedia := OrderedCollection new.
		toolResults do: [ :result |
			| pair |
			pair := result encodeFunctionResponseAndSiblingPartsWithOptions: optionsDict.
			frParts add: pair first.
			siblingMedia addAll: pair second ].
		frParts addAll: siblingMedia.
		^ OrderedDictionary new
			  at: 'role' put: 'user';
			  at: 'parts' put: frParts asArray;
			  yourself ].
	encodedParts := rawParts ifNil: [ #(  ) ].
	(self isModelMessage and: [ encodedParts isEmpty ]) ifTrue: [
		encodedParts := { (OrderedDictionary new
				                 at: 'text' put: '[no output]';
				                 yourself) } ].
	^ OrderedDictionary new
		  at: 'role' put: role;
		  at: 'parts' put: encodedParts;
		  yourself
]

{ #category : 'testing' }
GeminiChatMessage >> hasMediaBlocks [

	self isToolResponseMessage ifTrue: [
		^ toolResults anySatisfy: [ :res | res hasMediaBlocks ] ].
	^ (rawParts ifNil: [ #(  ) ]) anySatisfy: [ :part |
		  part isDictionary and: [
			  (part includesKey: 'inlineData') or: [ part includesKey: 'fileData' ] ] ]
]

{ #category : 'testing' }
GeminiChatMessage >> hasToolCalls [

	^ toolCalls notNil and: [ toolCalls notEmpty ]
]

{ #category : 'initialization' }
GeminiChatMessage >> initialize [

	super initialize.
	role := 'user'.
	rawParts := #(  ).
	toolCalls := #(  ).
	toolResults := nil.
	timestamp := DateAndTime now
]

{ #category : 'testing' }
GeminiChatMessage >> isModelMessage [

	^ role = 'model'
]

{ #category : 'testing' }
GeminiChatMessage >> isToolResponseMessage [

	^ role = 'user' and: [ toolResults notNil and: [ toolResults notEmpty ] ]
]

{ #category : 'testing' }
GeminiChatMessage >> isUserMessage [

	^ role = 'user'
]

{ #category : 'printing' }
GeminiChatMessage >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: (role ifNil: [ '?' ]).
	self isToolResponseMessage
		ifTrue: [
			aStream
				nextPutAll: ' toolResults=';
				print: toolResults size ]
		ifFalse: [
			self hasToolCalls ifTrue: [
				aStream
					nextPutAll: ' toolCalls=';
					print: toolCalls size ].
			self text ifNotEmpty: [ :txt |
				aStream
					nextPutAll: ' text=';
					print: (txt size > 40
							 ifTrue: [ (txt first: 40) , '...' ]
							 ifFalse: [ txt ]) ] ].
	aStream nextPut: $)
]

{ #category : 'accessing' }
GeminiChatMessage >> rawParts [

	^ rawParts
]

{ #category : 'accessing' }
GeminiChatMessage >> rawParts: anArray [

	rawParts := anArray ifNil: [ #(  ) ] ifNotNil: [ :a | a asArray ]
]

{ #category : 'accessing' }
GeminiChatMessage >> role [

	^ role
]

{ #category : 'accessing' }
GeminiChatMessage >> role: aRoleString [

	role := aRoleString asString
]

{ #category : 'accessing' }
GeminiChatMessage >> text [

	(rawParts isNil or: [ rawParts isEmpty ]) ifTrue: [ ^ '' ].
	^ String streamContents: [ :stream |
		  rawParts do: [ :part |
			  (part isDictionary and: [
				   (part at: 'thought' ifAbsent: [ false ]) ~= true ]) ifTrue: [
				  (part at: 'text' ifAbsent: [ nil ]) ifNotNil: [ :txt |
					  stream nextPutAll: txt asString ] ] ] ]
]

{ #category : 'accessing' }
GeminiChatMessage >> thoughtText [

	(rawParts isNil or: [ rawParts isEmpty ]) ifTrue: [ ^ '' ].
	^ String streamContents: [ :stream |
		  rawParts do: [ :part |
			  (part isDictionary and: [
				   (part at: 'thought' ifAbsent: [ false ]) == true ]) ifTrue: [
				  (part at: 'text' ifAbsent: [ nil ]) ifNotNil: [ :txt |
					  stream nextPutAll: txt asString ] ] ] ]
]

{ #category : 'accessing' }
GeminiChatMessage >> timestamp [

	^ timestamp
]

{ #category : 'accessing' }
GeminiChatMessage >> timestamp: aDateAndTime [

	timestamp := aDateAndTime
]

{ #category : 'accessing' }
GeminiChatMessage >> toolCalls [

	^ toolCalls
]

{ #category : 'accessing' }
GeminiChatMessage >> toolCalls: anArray [

	toolCalls := anArray ifNil: [ #(  ) ] ifNotNil: [ :a | a asArray ]
]

{ #category : 'accessing' }
GeminiChatMessage >> toolResults [

	^ toolResults ifNil: [ #(  ) ]
]

{ #category : 'accessing' }
GeminiChatMessage >> toolResults: anArray [

	toolResults := anArray ifNotNil: [ :a | a asArray ]
]
