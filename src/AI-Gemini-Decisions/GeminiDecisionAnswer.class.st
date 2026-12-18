"
I am the abstract base class for calibrated answers returned by the Gemini Decisions API (`GeminiYesNoAnswer`, `GeminiChoiceAnswer`, `GeminiScoreAnswer`).
"
Class {
	#name : 'GeminiDecisionAnswer',
	#superclass : 'Object',
	#instVars : [
		'questionKey',
		'confidence'
	],
	#category : 'AI-Gemini-Decisions-Answers',
	#package : 'AI-Gemini-Decisions',
	#tag : 'Answers'
}

{ #category : 'accessing' }
GeminiDecisionAnswer >> confidence [

	^ confidence
]

{ #category : 'accessing' }
GeminiDecisionAnswer >> confidence: aFloat [

	confidence := aFloat asFloat
]

{ #category : 'control flow' }
GeminiDecisionAnswer >> ifConfidentAtLeast: aThreshold do: aBlock else: elseBlock [

	^ (self isConfidentAtLeast: aThreshold)
		  ifTrue: [ aBlock cull: self ]
		  ifFalse: [ elseBlock cull: self ]
]

{ #category : 'testing' }
GeminiDecisionAnswer >> isChoice [

	^ false
]

{ #category : 'testing' }
GeminiDecisionAnswer >> isConfidentAtLeast: aThreshold [

	^ confidence >= aThreshold
]

{ #category : 'testing' }
GeminiDecisionAnswer >> isScore [

	^ false
]

{ #category : 'testing' }
GeminiDecisionAnswer >> isYesNo [

	^ false
]

{ #category : 'accessing' }
GeminiDecisionAnswer >> questionKey [

	^ questionKey
]

{ #category : 'accessing' }
GeminiDecisionAnswer >> questionKey: aString [

	questionKey := aString ifNotNil: [ :k | k asString ]
]

{ #category : 'printing' }
GeminiDecisionAnswer >> summaryText [

	self subclassResponsibility
]

{ #category : 'accessing' }
GeminiDecisionAnswer >> typeName [

	self subclassResponsibility
]
