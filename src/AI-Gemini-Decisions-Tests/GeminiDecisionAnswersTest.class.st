Class {
	#name : 'GeminiDecisionAnswersTest',
	#superclass : 'TestCase',
	#category : 'AI-Gemini-Decisions-Tests',
	#package : 'AI-Gemini-Decisions-Tests'
}

{ #category : 'tests' }
GeminiDecisionAnswersTest >> testChoiceCaseOfAndMinConfidence [

	| answer routed |
	answer := GeminiChoiceAnswer
		          questionKey: 'queue'
		          choice: 'replacements'
		          probabilities: (Dictionary newFrom: {
					           'replacements' -> 0.82.
					           'billing' -> 0.14.
					           'general' -> 0.04 })
		          confidence: 0.82.

	routed := answer
		          minConfidence: 0.75
		          caseOf: {
				          #billing -> [ #bill ].
				          #replacements -> [ :a | #replace -> a confidence ] }
		          otherwise: [ #escalate ].
	self assert: routed key equals: #replace.
	self assert: (routed value closeTo: 0.82).

	routed := answer
		          minConfidence: 0.90
		          caseOf: { #replacements -> [ #replace ] }
		          otherwise: [ #escalate ].
	self assert: routed equals: #escalate.

	"OrderedDictionary routing also works (Pharo OrderedDictionary inherits from Collection, not Dictionary)"
	routed := answer
		          route: (OrderedDictionary new
				           at: 'billing' put: [ #bill ];
				           at: 'replacements' put: [ #replaceOrdered ];
				           yourself)
		          otherwise: [ #escalate ].
	self assert: routed equals: #replaceOrdered
]

{ #category : 'tests' }
GeminiDecisionAnswersTest >> testBlankAnswersPrintSafelyWithoutError [

	self shouldnt: [ GeminiYesNoAnswer new printString ] raise: Error.
	self shouldnt: [ GeminiYesNoAnswer new summaryText ] raise: Error.
	self shouldnt: [ GeminiChoiceAnswer new printString ] raise: Error.
	self shouldnt: [ GeminiChoiceAnswer new summaryText ] raise: Error.
	self shouldnt: [ GeminiScoreAnswer new printString ] raise: Error.
	self shouldnt: [ GeminiScoreAnswer new summaryText ] raise: Error
]

{ #category : 'tests' }
GeminiDecisionAnswersTest >> testScoreMetricsAndSpreadAwareConfidence [

	| answer branch |
	answer := GeminiScoreAnswer
		          questionKey: 'severity'
		          score: 1.12
		          probabilities: (Dictionary newFrom: {
					           '0' -> 0.03.
					           '1' -> 0.83.
					           '2' -> 0.14 })
		          legend: (Dictionary newFrom: {
					           '0' -> 'Cosmetic'.
					           '1' -> 'Workaround available'.
					           '2' -> 'Fully blocked' })
		          confidence: 0.73.

	self assert: answer levelCount equals: 3.
	self assert: answer maxLevelIndex equals: 2.
	self assert: (answer normalizedScore closeTo: 0.56).
	self assert: answer bestLevelIndex equals: 1.
	self assert: answer bestLevelDescription equals: 'Workaround available'.
	"Decision 2 spread-aware confidence (0.73) is distinct from highestLevelProbability (0.83)"
	self assert: (answer highestLevelProbability closeTo: 0.83).
	self assert: (answer confidence closeTo: 0.73).

	branch := answer
		          minConfidence: 0.70
		          threshold: 1.0
		          ifAtLeast: [ #high ]
		          ifBelow: [ #low ]
		          ifUncertain: [ #review ].
	self assert: branch equals: #high.

	branch := answer
		          minConfidence: 0.80
		          threshold: 1.0
		          ifAtLeast: [ #high ]
		          ifBelow: [ #low ]
		          ifUncertain: [ #review ].
	self assert: branch equals: #review
]

{ #category : 'tests' }
GeminiDecisionAnswersTest >> testYesNoSymmetricThresholdControlFlow [

	| yesAns noAns midAns |
	yesAns := GeminiYesNoAnswer questionKey: 'damaged' probability: 0.92 confidence: 0.92.
	noAns := GeminiYesNoAnswer questionKey: 'damaged' probability: 0.08 confidence: 0.92.
	midAns := GeminiYesNoAnswer questionKey: 'damaged' probability: 0.62 confidence: 0.62.

	self
		assert: (yesAns
				 threshold: 0.85
				 ifTrue: [ #yes ]
				 ifFalse: [ #no ]
				 ifUncertain: [ #unsure ])
		equals: #yes.
	self
		assert: (noAns
				 threshold: 0.85
				 ifTrue: [ #yes ]
				 ifFalse: [ #no ]
				 ifUncertain: [ #unsure ])
		equals: #no.
	self
		assert: (midAns
				 threshold: 0.85
				 ifTrue: [ #yes ]
				 ifFalse: [ #no ]
				 ifUncertain: [ #unsure ])
		equals: #unsure.

	self assert: (midAns isUncertainAtThreshold: 0.85).
	self
		assert: (midAns ifYes: [ #yes ] ifNo: [ #no ])
		equals: #yes.
	self
		assert: (yesAns
				 minConfidence: 0.80
				 ifTrue: [ #yes ]
				 ifFalse: [ #no ]
				 ifUncertain: [ #unsure ])
		equals: #yes.
	self
		assert: (midAns
				 minConfidence: 0.80
				 ifTrue: [ #yes ]
				 ifFalse: [ #no ]
				 ifUncertain: [ #unsure ])
		equals: #unsure.
	self
		should: [ midAns threshold: 0.3 ifTrue: [ 1 ] ifFalse: [ 2 ] ifUncertain: [ 3 ] ]
		raise: AIValidationError
]
