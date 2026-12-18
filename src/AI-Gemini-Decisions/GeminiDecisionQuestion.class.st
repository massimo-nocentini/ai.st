"
I am the abstract base class for typed Gemini Decisions API questions (`noul`, `choice`, `score`).
I enforce key and instruction validation rules defined by the `v1beta/decisions` specification before requests hit the network.
"
Class {
	#name : 'GeminiDecisionQuestion',
	#superclass : 'Object',
	#instVars : [
		'key',
		'instructions'
	],
	#category : 'AI-Gemini-Decisions-Questions',
	#package : 'AI-Gemini-Decisions',
	#tag : 'Questions'
}

{ #category : 'validating' }
GeminiDecisionQuestion class >> isValidQuestionKeyCharacter: aCharacter [

	| code |
	code := aCharacter codePoint.
	^ (code between: 65 and: 90)
		  or: [ (code between: 97 and: 122)
				  or: [ (code between: 48 and: 57) or: [ code = 95 or: [ code = 45 ] ] ] ]
]

{ #category : 'validating' }
GeminiDecisionQuestion class >> validateQuestionKey: aKey [

	| keyString |
	aKey ifNil: [
		AIValidationError signal: 'Question key must not be nil.' ].
	keyString := aKey asString.
	(keyString isEmpty or: [ keyString size > 64 ]) ifTrue: [
		AIValidationError signal:
			'Question key must be 1 to 64 ASCII characters: ' , keyString printString ].
	(keyString allSatisfy: [ :ch | self isValidQuestionKeyCharacter: ch ]) ifFalse: [
		AIValidationError signal:
			'Question key must match [A-Za-z0-9_-]+: ' , keyString printString ].
	^ keyString
]

{ #category : 'converting' }
GeminiDecisionQuestion >> asJsonDictionary [

	| dict |
	self validate.
	dict := OrderedDictionary new.
	dict at: 'type' put: self typeName.
	dict at: 'instructions' put: self serializedInstructions.
	self addCriteriaToJsonDictionary: dict.
	^ dict
]

{ #category : 'converting' }
GeminiDecisionQuestion >> addCriteriaToJsonDictionary: aDictionary [

	"Subclasses may add a 'criteria' field."
]

{ #category : 'accessing' }
GeminiDecisionQuestion >> instructions [

	^ instructions
]

{ #category : 'accessing' }
GeminiDecisionQuestion >> instructions: aStringOrTextBlocks [

	instructions := aStringOrTextBlocks
]

{ #category : 'accessing' }
GeminiDecisionQuestion >> key [

	^ key
]

{ #category : 'accessing' }
GeminiDecisionQuestion >> key: aStringOrSymbol [

	key := aStringOrSymbol ifNotNil: [ :k | k asString ]
]

{ #category : 'printing' }
GeminiDecisionQuestion >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: (key ifNil: [ '<anon>' ]);
		nextPutAll: ' : ';
		nextPutAll: self typeName;
		nextPut: $)
]

{ #category : 'converting' }
GeminiDecisionQuestion >> serializedInstructions [

	instructions isString ifTrue: [ ^ instructions ].
	(instructions isKindOf: AITextContent) ifTrue: [ ^ instructions asJsonDictionary ].
	^ (instructions collect: [ :each |
		   each isString
			   ifTrue: [ (AITextContent text: each) asJsonDictionary ]
			   ifFalse: [ each asJsonDictionary ] ]) asArray
]

{ #category : 'accessing' }
GeminiDecisionQuestion >> typeName [

	self subclassResponsibility
]

{ #category : 'validating' }
GeminiDecisionQuestion >> validate [

	self class validateQuestionKey: key.
	self validateInstructions
]

{ #category : 'validating' }
GeminiDecisionQuestion >> validateInstructions [

	instructions ifNil: [
		AIValidationError signal: 'Question instructions must not be nil.' ].
	instructions isString ifTrue: [
		instructions isEmpty ifTrue: [
			AIValidationError signal: 'Question instructions must not be empty.' ].
		^ self ].
	(instructions isKindOf: AITextContent) ifTrue: [
		instructions validate.
		^ self ].
	(instructions isCollection and: [ instructions notEmpty ]) ifTrue: [
		instructions do: [ :each |
			each isString
				ifTrue: [
					each isEmpty ifTrue: [
						AIValidationError signal: 'Instruction text element must not be empty.' ] ]
				ifFalse: [
					(each isKindOf: AITextContent) ifFalse: [
						AIValidationError signal:
							'Question instructions accept text only; media blocks are not supported.' ].
					each validate ] ].
		^ self ].
	AIValidationError signal:
		'Question instructions must be a non-empty String, AITextContent, or collection of text blocks.'
]
