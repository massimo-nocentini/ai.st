"
I represent a calibrated rubric (`score`) answer from the Gemini Decisions API.
- `score` is the probability-weighted expected level index (0 to K-1).
- `normalizedScore` maps `score` onto `[0.0, 1.0]` by dividing by `maxLevelIndex`.
- `probabilities` and `legend` map 0-based Integer level indices to calibrated probabilities and rubric descriptions.
- `highestLevelProbability` returns `max(probabilities)` (distinct from Gemini Decision 2's spread-aware `confidence`).
"
Class {
	#name : 'GeminiScoreAnswer',
	#superclass : 'GeminiDecisionAnswer',
	#instVars : [
		'score',
		'probabilities',
		'legend'
	],
	#category : 'AI-Gemini-Decisions-Answers',
	#package : 'AI-Gemini-Decisions',
	#tag : 'Answers'
}

{ #category : 'instance creation' }
GeminiScoreAnswer class >> questionKey: aKey score: aNumber probabilities: aProbDict legend: aLegendDict confidence: aConfidence [

	^ self new
		  questionKey: aKey;
		  score: aNumber;
		  probabilities: aProbDict;
		  legend: aLegendDict;
		  confidence: aConfidence;
		  yourself
]

{ #category : 'accessing' }
GeminiScoreAnswer >> bestLevelDescription [

	^ self descriptionAtLevel: self bestLevelIndex
]

{ #category : 'accessing' }
GeminiScoreAnswer >> bestLevelIndex [

	| bestIndex bestProb |
	probabilities isEmpty ifTrue: [ ^ 0 ].
	bestIndex := nil.
	bestProb := -1.0.
	probabilities keysAndValuesDo: [ :idx :prob |
		prob > bestProb ifTrue: [
			bestProb := prob.
			bestIndex := idx ] ].
	^ bestIndex
]

{ #category : 'accessing' }
GeminiScoreAnswer >> descriptionAtLevel: aLevelIndex [

	^ legend at: aLevelIndex asInteger ifAbsent: [ '' ]
]

{ #category : 'accessing' }
GeminiScoreAnswer >> highestLevelProbability [
	"Return max(probabilities values). On Gemini Decision 2 this differs from the spread-aware `confidence` metric."

	probabilities isEmpty ifTrue: [ ^ 0.0 ].
	^ probabilities values max
]

{ #category : 'initialization' }
GeminiScoreAnswer >> initialize [

	super initialize.
	probabilities := OrderedDictionary new.
	legend := OrderedDictionary new
]

{ #category : 'testing' }
GeminiScoreAnswer >> isScore [

	^ true
]

{ #category : 'accessing' }
GeminiScoreAnswer >> legend [

	^ legend
]

{ #category : 'accessing' }
GeminiScoreAnswer >> legend: aDictionary [

	| sorted |
	legend := OrderedDictionary new.
	aDictionary ifNil: [ ^ self ].
	sorted := aDictionary associations asArray sort: [ :a :b |
		          a key asInteger <= b key asInteger ].
	sorted do: [ :assoc |
		legend at: assoc key asInteger put: assoc value asString ]
]

{ #category : 'accessing' }
GeminiScoreAnswer >> levelCount [

	^ legend size max: probabilities size
]

{ #category : 'accessing' }
GeminiScoreAnswer >> maxLevelIndex [

	^ (self levelCount - 1) max: 0
]

{ #category : 'control flow' }
GeminiScoreAnswer >> minConfidence: aMinConfidence threshold: aScoreThreshold ifAtLeast: highBlock ifBelow: lowBlock ifUncertain: uncertainBlock [

	(aMinConfidence between: 0.0 and: 1.0) ifFalse: [
		AIValidationError signal: 'minConfidence must be between 0.0 and 1.0.' ].
	confidence < aMinConfidence ifTrue: [ ^ uncertainBlock cull: self ].
	^ self threshold: aScoreThreshold ifAtLeast: highBlock ifBelow: lowBlock
]

{ #category : 'accessing' }
GeminiScoreAnswer >> normalizedScore [

	| maxIdx |
	score ifNil: [ ^ 0.0 ].
	maxIdx := self maxLevelIndex.
	maxIdx = 0 ifTrue: [ ^ 0.0 ].
	^ score / maxIdx asFloat
]

{ #category : 'printing' }
GeminiScoreAnswer >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: (questionKey ifNil: [ '?' ]);
		nextPutAll: ' score=';
		nextPutAll: (score
				 ifNil: [ '?' ]
				 ifNotNil: [ :s | s printShowingDecimalPlaces: 2 ]);
		nextPut: $/;
		print: self maxLevelIndex;
		nextPutAll: ' conf=';
		nextPutAll: (confidence
				 ifNil: [ '?' ]
				 ifNotNil: [ :c | c printShowingDecimalPlaces: 3 ]);
		nextPut: $)
]

{ #category : 'accessing' }
GeminiScoreAnswer >> probabilities [

	^ probabilities
]

{ #category : 'accessing' }
GeminiScoreAnswer >> probabilities: aDictionary [

	| sorted |
	probabilities := OrderedDictionary new.
	aDictionary ifNil: [ ^ self ].
	sorted := aDictionary associations asArray sort: [ :a :b |
		          a key asInteger <= b key asInteger ].
	sorted do: [ :assoc |
		probabilities at: assoc key asInteger put: assoc value asFloat ]
]

{ #category : 'accessing' }
GeminiScoreAnswer >> probabilityAtLevel: aLevelIndex [

	^ probabilities at: aLevelIndex asInteger ifAbsent: [ 0.0 ]
]

{ #category : 'accessing' }
GeminiScoreAnswer >> score [

	^ score
]

{ #category : 'accessing' }
GeminiScoreAnswer >> score: aNumber [

	score := aNumber asFloat
]

{ #category : 'printing' }
GeminiScoreAnswer >> summaryText [

	score ifNil: [ ^ '?' ].
	^ (score printShowingDecimalPlaces: 2) , ' / ' , self maxLevelIndex printString
	  , ' (' , ((self normalizedScore * 100.0) printShowingDecimalPlaces: 0) , '%)'
]

{ #category : 'control flow' }
GeminiScoreAnswer >> threshold: aScoreThreshold ifAtLeast: highBlock ifBelow: lowBlock [

	^ score >= aScoreThreshold
		  ifTrue: [ highBlock cull: self ]
		  ifFalse: [ lowBlock cull: self ]
]

{ #category : 'accessing' }
GeminiScoreAnswer >> typeName [

	^ 'score'
]
