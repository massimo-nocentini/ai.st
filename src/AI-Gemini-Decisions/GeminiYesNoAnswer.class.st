"
I represent a calibrated yes/no (`noul`) answer from the Gemini Decisions API.
`probability` (`noul`) is the calibrated probability of Yes in `[0.0, 1.0]`, `probabilityNo` is `1.0 - probability`, and `confidence` is `max(probability, 1.0 - probability)`.

Example:
```smalltalk
(result at: #is_damaged)
	threshold: 0.85
	ifTrue: [ self openReplacement ]
	ifFalse: [ self closeTicket ]
	ifUncertain: [ self escalateToHuman ].
```
"
Class {
	#name : 'GeminiYesNoAnswer',
	#superclass : 'GeminiDecisionAnswer',
	#instVars : [
		'probability'
	],
	#category : 'AI-Gemini-Decisions-Answers',
	#package : 'AI-Gemini-Decisions',
	#tag : 'Answers'
}

{ #category : 'instance creation' }
GeminiYesNoAnswer class >> questionKey: aKey probability: aProbability confidence: aConfidence [

	^ self new
		  questionKey: aKey;
		  probability: aProbability;
		  confidence: aConfidence;
		  yourself
]

{ #category : 'control flow' }
GeminiYesNoAnswer >> ifNo: falseBlock ifYes: trueBlock [

	^ self ifYes: trueBlock ifNo: falseBlock
]

{ #category : 'control flow' }
GeminiYesNoAnswer >> ifYes: trueBlock ifNo: falseBlock [

	^ self isYes
		  ifTrue: [ trueBlock cull: self ]
		  ifFalse: [ falseBlock cull: self ]
]

{ #category : 'testing' }
GeminiYesNoAnswer >> isNo [

	^ probability < 0.5
]

{ #category : 'testing' }
GeminiYesNoAnswer >> isNoAtThreshold: aThreshold [

	self validateThreshold: aThreshold.
	^ probability <= (1.0 - aThreshold)
]

{ #category : 'testing' }
GeminiYesNoAnswer >> isUncertainAtThreshold: aThreshold [

	self validateThreshold: aThreshold.
	^ probability < aThreshold and: [ probability > (1.0 - aThreshold) ]
]

{ #category : 'testing' }
GeminiYesNoAnswer >> isYes [

	^ probability >= 0.5
]

{ #category : 'testing' }
GeminiYesNoAnswer >> isYesAtThreshold: aThreshold [

	self validateThreshold: aThreshold.
	^ probability >= aThreshold
]

{ #category : 'testing' }
GeminiYesNoAnswer >> isYesNo [

	^ true
]

{ #category : 'control flow' }
GeminiYesNoAnswer >> minConfidence: aMinConfidence ifTrue: trueBlock ifFalse: falseBlock ifUncertain: uncertainBlock [

	(aMinConfidence between: 0.0 and: 1.0) ifFalse: [
		AIValidationError signal: 'minConfidence must be between 0.0 and 1.0.' ].
	confidence < aMinConfidence ifTrue: [ ^ uncertainBlock cull: self ].
	^ self ifYes: trueBlock ifNo: falseBlock
]

{ #category : 'accessing' }
GeminiYesNoAnswer >> noul [

	^ probability
]

{ #category : 'printing' }
GeminiYesNoAnswer >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: (questionKey ifNil: [ '?' ]);
		nextPutAll: ' P(yes)=';
		nextPutAll: (probability
				 ifNil: [ '?' ]
				 ifNotNil: [ :p | p printShowingDecimalPlaces: 3 ]);
		nextPutAll: ' conf=';
		nextPutAll: (confidence
				 ifNil: [ '?' ]
				 ifNotNil: [ :c | c printShowingDecimalPlaces: 3 ]);
		nextPut: $)
]

{ #category : 'accessing' }
GeminiYesNoAnswer >> probability [

	^ probability
]

{ #category : 'accessing' }
GeminiYesNoAnswer >> probability: aFloat [

	probability := aFloat asFloat
]

{ #category : 'accessing' }
GeminiYesNoAnswer >> probabilityNo [

	^ (1.0 - probability) max: 0.0
]

{ #category : 'accessing' }
GeminiYesNoAnswer >> probabilityYes [

	^ probability
]

{ #category : 'printing' }
GeminiYesNoAnswer >> summaryText [

	probability ifNil: [ ^ '?' ].
	^ (self isYes ifTrue: [ 'YES' ] ifFalse: [ 'NO' ]) , ' (P='
	  , ((probability * 100.0) printShowingDecimalPlaces: 1) , '%)'
]

{ #category : 'control flow' }
GeminiYesNoAnswer >> threshold: aThreshold ifTrue: trueBlock ifFalse: falseBlock [

	(aThreshold between: 0.0 and: 1.0) ifFalse: [
		AIValidationError signal: 'Threshold must be between 0.0 and 1.0.' ].
	^ probability >= aThreshold
		  ifTrue: [ trueBlock cull: self ]
		  ifFalse: [ falseBlock cull: self ]
]

{ #category : 'control flow' }
GeminiYesNoAnswer >> threshold: aThreshold ifTrue: trueBlock ifFalse: falseBlock ifUncertain: uncertainBlock [
	"Symmetric confidence-band dispatch for aThreshold in [0.5, 1.0]:
	- probability >= aThreshold       -> trueBlock
	- probability <= (1 - aThreshold) -> falseBlock
	- otherwise                       -> uncertainBlock"

	self validateThreshold: aThreshold.
	probability >= aThreshold ifTrue: [ ^ trueBlock cull: self ].
	probability <= (1.0 - aThreshold) ifTrue: [ ^ falseBlock cull: self ].
	^ uncertainBlock cull: self
]

{ #category : 'control flow' }
GeminiYesNoAnswer >> threshold: aThreshold ifYes: trueBlock ifNo: falseBlock ifUncertain: uncertainBlock [

	^ self
		  threshold: aThreshold
		  ifTrue: trueBlock
		  ifFalse: falseBlock
		  ifUncertain: uncertainBlock
]

{ #category : 'accessing' }
GeminiYesNoAnswer >> typeName [

	^ 'noul'
]

{ #category : 'private' }
GeminiYesNoAnswer >> validateThreshold: aThreshold [

	(aThreshold between: 0.5 and: 1.0) ifFalse: [
		AIValidationError signal:
			'Symmetric yes/no threshold must be between 0.5 and 1.0 (got '
			, aThreshold printString , ').' ]
]
