"
I represent a calibrated single-select (`choice`) answer from the Gemini Decisions API.
I provide the winning `choice`, the full normalized probability distribution across all options (sorted descending by probability, with exact ties broken by UTF-8 byte order matching the API), and confidence-guarded routing.

Prefer `route:otherwise:` / `minConfidence:route:otherwise:` (or `caseOf:otherwise:` with Symbol/String keys; do not pass Squeak-style block keys `{ [ #billing ] -> [ ... ] }` to `caseOf:`, because OpalCompiler inlines block-keyed `caseOf:` directly against `=`).

Example:
```smalltalk
(result at: #queue)
	minConfidence: 0.75
	route: {
		#billing      -> [ self routeToBilling ].
		#replacements -> [ self routeToReplacements ] }
	otherwise: [ self escalateToHuman ].
```
"
Class {
	#name : 'GeminiChoiceAnswer',
	#superclass : 'GeminiDecisionAnswer',
	#instVars : [
		'choice',
		'probabilities'
	],
	#category : 'AI-Gemini-Decisions-Answers',
	#package : 'AI-Gemini-Decisions',
	#tag : 'Answers'
}

{ #category : 'comparing' }
GeminiChoiceAnswer class >> compareUtf8Bytes: bytesA with: bytesB [

	| limit |
	limit := bytesA size min: bytesB size.
	1 to: limit do: [ :idx |
		| a b |
		a := bytesA at: idx.
		b := bytesB at: idx.
		a ~= b ifTrue: [ ^ a < b ] ].
	^ bytesA size <= bytesB size
]

{ #category : 'instance creation' }
GeminiChoiceAnswer class >> questionKey: aKey choice: aChoiceString probabilities: aProbabilityDictionary confidence: aConfidence [

	^ self new
		  questionKey: aKey;
		  choice: aChoiceString;
		  probabilities: aProbabilityDictionary;
		  confidence: aConfidence;
		  yourself
]

{ #category : 'accessing' }
GeminiChoiceAnswer >> bestChoice [

	^ choice
]

{ #category : 'control flow' }
GeminiChoiceAnswer >> caseOf: aCaseCollection [

	^ self route: aCaseCollection
]

{ #category : 'control flow' }
GeminiChoiceAnswer >> caseOf: aCaseCollection otherwise: otherwiseBlock [

	^ self route: aCaseCollection otherwise: otherwiseBlock
]

{ #category : 'accessing' }
GeminiChoiceAnswer >> choice [

	^ choice
]

{ #category : 'accessing' }
GeminiChoiceAnswer >> choice: aString [

	choice := aString ifNotNil: [ :s | s asString ]
]

{ #category : 'accessing' }
GeminiChoiceAnswer >> choiceSymbol [

	^ choice ifNotNil: [ :s | s asSymbol ]
]

{ #category : 'initialization' }
GeminiChoiceAnswer >> initialize [

	super initialize.
	probabilities := OrderedDictionary new
]

{ #category : 'testing' }
GeminiChoiceAnswer >> isChoice [

	^ true
]

{ #category : 'control flow' }
GeminiChoiceAnswer >> minConfidence: aMinConfidence caseOf: aCaseCollection otherwise: otherwiseBlock [

	^ self
		  minConfidence: aMinConfidence
		  route: aCaseCollection
		  otherwise: otherwiseBlock
]

{ #category : 'control flow' }
GeminiChoiceAnswer >> minConfidence: aMinConfidence route: aCaseCollection otherwise: otherwiseBlock [

	(aMinConfidence between: 0.0 and: 1.0) ifFalse: [
		AIValidationError signal: 'minConfidence must be between 0.0 and 1.0.' ].
	(confidence isNil or: [ confidence < aMinConfidence ]) ifTrue: [
		^ otherwiseBlock cull: self ].
	^ self route: aCaseCollection otherwise: otherwiseBlock
]

{ #category : 'printing' }
GeminiChoiceAnswer >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: (questionKey ifNil: [ '?' ]);
		nextPutAll: ' -> ';
		print: choice;
		nextPutAll: ' conf=';
		nextPutAll: (confidence
				 ifNil: [ '?' ]
				 ifNotNil: [ :c | c printShowingDecimalPlaces: 3 ]);
		nextPut: $)
]

{ #category : 'accessing' }
GeminiChoiceAnswer >> probabilities [

	^ probabilities
]

{ #category : 'accessing' }
GeminiChoiceAnswer >> probabilities: aDictionary [

	| sorted |
	probabilities := OrderedDictionary new.
	aDictionary ifNil: [ ^ self ].
	sorted := aDictionary associations asArray sort: [ :a :b |
		          a value = b value
			          ifTrue: [
				          self class
					          compareUtf8Bytes: a key asString utf8Encoded
					          with: b key asString utf8Encoded ]
			          ifFalse: [ a value > b value ] ].
	sorted do: [ :assoc |
		probabilities at: assoc key asString put: assoc value asFloat ]
]

{ #category : 'accessing' }
GeminiChoiceAnswer >> probabilityOf: anOptionKey [

	anOptionKey ifNil: [ ^ 0.0 ].
	^ probabilities at: anOptionKey asString ifAbsent: [ 0.0 ]
]

{ #category : 'accessing' }
GeminiChoiceAnswer >> rankedChoices [

	^ probabilities associations
]

{ #category : 'control flow' }
GeminiChoiceAnswer >> route: aCaseCollection [

	^ self route: aCaseCollection otherwise: [
		  KeyNotFound signalFor: choice in: aCaseCollection ]
]

{ #category : 'control flow' }
GeminiChoiceAnswer >> route: aCaseCollection otherwise: otherwiseBlock [

	aCaseCollection isDictionary
		ifTrue: [
			aCaseCollection keysAndValuesDo: [ :k :block |
				k asString = choice ifTrue: [ ^ block cull: self ] ] ]
		ifFalse: [
			aCaseCollection do: [ :assoc |
				assoc key asString = choice ifTrue: [ ^ assoc value cull: self ] ] ].
	^ otherwiseBlock cull: self
]

{ #category : 'printing' }
GeminiChoiceAnswer >> summaryText [

	choice ifNil: [ ^ '?' ].
	^ choice , ' ('
	  , (((self probabilityOf: choice) * 100.0) printShowingDecimalPlaces: 1) , '%)'
]

{ #category : 'accessing' }
GeminiChoiceAnswer >> typeName [

	^ 'choice'
]
