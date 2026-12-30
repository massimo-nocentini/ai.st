"
I represent a single Gemini `functionCall` requested by the model inside a candidate `parts` array, preserving the optional call `id`, Gemini `wireName`, resolved local/MCP `toolName`, normalized `OrderedDictionary` `arguments`, and optional Gemini 3.x `thoughtSignature`.
"
Class {
	#name : 'AIToolCall',
	#superclass : 'Object',
	#instVars : [
		'id',
		'wireName',
		'toolName',
		'arguments',
		'thoughtSignature',
		'roundIndex',
		'stepIndex'
	],
	#category : 'AI-Gemini-Chat-Tools',
	#package : 'AI-Gemini-Chat',
	#tag : 'Tools'
}

{ #category : 'instance creation' }
AIToolCall class >> fromGeminiPartDictionary: aPartDictionary [

	| fc rawName rawId rawArgs normArgs sig |
	(aPartDictionary isDictionary and: [ aPartDictionary includesKey: 'functionCall' ])
		ifFalse: [
			AIResponseFormatError signal:
				'Expected a Gemini part dictionary containing ''functionCall''.' ].
	fc := aPartDictionary at: 'functionCall'.
	fc isDictionary ifFalse: [
		AIResponseFormatError signal:
			'Gemini ''functionCall'' entry must be a JSON object.' ].
	rawName := fc at: 'name' ifAbsent: [ nil ].
	(rawName isNil or: [ rawName isString not or: [ rawName isEmpty ] ]) ifTrue: [
		AIResponseFormatError signal:
			'Gemini ''functionCall'' is missing a non-empty ''name''.' ].
	rawId := fc at: 'id' ifAbsent: [ aPartDictionary at: 'id' ifAbsent: [ nil ] ].
	rawArgs := fc at: 'args' ifAbsent: [ nil ].
	normArgs := AIJsonValueSanitizer normalizeDecodedArguments: rawArgs.
	sig := aPartDictionary
		       at: 'thoughtSignature'
		       ifAbsent: [ aPartDictionary at: 'thought_signature' ifAbsent: [ nil ] ].
	^ self new
		  id: (rawId ifNotNil: [ :v | AIJsonValueSanitizer plainStringFrom: v ]);
		  wireName: (AIJsonValueSanitizer plainStringFrom: rawName);
		  toolName: (AIJsonValueSanitizer plainStringFrom: rawName);
		  arguments: normArgs;
		  thoughtSignature: (sig ifNotNil: [ :s | AIJsonValueSanitizer plainStringFrom: s ]);
		  yourself
]

{ #category : 'instance creation' }
AIToolCall class >> wireName: aWireName arguments: aDictionaryOrNil [

	| cleanName |
	cleanName := AIJsonValueSanitizer plainStringFrom: aWireName.
	^ self new
		  wireName: cleanName;
		  toolName: cleanName;
		  arguments: (AIJsonValueSanitizer normalizeDecodedArguments: aDictionaryOrNil);
		  yourself
]

{ #category : 'accessing' }
AIToolCall >> arguments [

	^ arguments ifNil: [ arguments := OrderedDictionary new ]
]

{ #category : 'accessing' }
AIToolCall >> arguments: anOrderedDictionary [

	arguments := AIJsonValueSanitizer normalizeDecodedArguments: anOrderedDictionary
]

{ #category : 'accessing' }
AIToolCall >> id [

	^ id
]

{ #category : 'accessing' }
AIToolCall >> id: aStringOrNil [

	id := aStringOrNil
]

{ #category : 'initialization' }
AIToolCall >> initialize [

	super initialize.
	arguments := OrderedDictionary new.
	roundIndex := 1.
	stepIndex := 1
]

{ #category : 'printing' }
AIToolCall >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: (toolName ifNil: [ wireName ifNil: [ '?' ] ]).
	id ifNotNil: [
		aStream
			nextPutAll: ' id=';
			print: id ].
	aStream nextPut: $)
]

{ #category : 'accessing' }
AIToolCall >> roundIndex [

	^ roundIndex
]

{ #category : 'accessing' }
AIToolCall >> roundIndex: anInteger [

	roundIndex := anInteger
]

{ #category : 'accessing' }
AIToolCall >> stepIndex [

	^ stepIndex
]

{ #category : 'accessing' }
AIToolCall >> stepIndex: anInteger [

	stepIndex := anInteger
]

{ #category : 'accessing' }
AIToolCall >> thoughtSignature [

	^ thoughtSignature
]

{ #category : 'accessing' }
AIToolCall >> thoughtSignature: aStringOrNil [

	thoughtSignature := aStringOrNil
]

{ #category : 'accessing' }
AIToolCall >> toolName [

	^ toolName ifNil: [ wireName ]
]

{ #category : 'accessing' }
AIToolCall >> toolName: aString [

	toolName := aString
]

{ #category : 'accessing' }
AIToolCall >> wireName [

	^ wireName
]

{ #category : 'accessing' }
AIToolCall >> wireName: aString [

	wireName := aString
]
