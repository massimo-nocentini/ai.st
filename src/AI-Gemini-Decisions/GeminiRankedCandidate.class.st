"
I represent a single candidate item ranked by `GeminiDecisionReranker`, pairing the original domain `candidate` object with its 1-based `rank`, original index, and calibrated `GeminiScoreAnswer`.
"
Class {
	#name : 'GeminiRankedCandidate',
	#superclass : 'Object',
	#instVars : [
		'candidate',
		'rank',
		'originalIndex',
		'answer'
	],
	#category : 'AI-Gemini-Decisions-Client',
	#package : 'AI-Gemini-Decisions',
	#tag : 'Client'
}

{ #category : 'instance creation' }
GeminiRankedCandidate class >> candidate: anObject originalIndex: anIndex answer: aGeminiScoreAnswer [

	^ self new
		  candidate: anObject;
		  originalIndex: anIndex;
		  answer: aGeminiScoreAnswer;
		  yourself
]

{ #category : 'accessing' }
GeminiRankedCandidate >> answer [

	^ answer
]

{ #category : 'accessing' }
GeminiRankedCandidate >> answer: aGeminiScoreAnswer [

	answer := aGeminiScoreAnswer
]

{ #category : 'accessing' }
GeminiRankedCandidate >> candidate [

	^ candidate
]

{ #category : 'accessing' }
GeminiRankedCandidate >> candidate: anObject [

	candidate := anObject
]

{ #category : 'accessing' }
GeminiRankedCandidate >> confidence [

	^ answer confidence
]

{ #category : 'accessing' }
GeminiRankedCandidate >> normalizedScore [

	^ answer normalizedScore
]

{ #category : 'accessing' }
GeminiRankedCandidate >> originalIndex [

	^ originalIndex
]

{ #category : 'accessing' }
GeminiRankedCandidate >> originalIndex: anInteger [

	originalIndex := anInteger
]

{ #category : 'printing' }
GeminiRankedCandidate >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPut: $#;
		print: rank;
		nextPutAll: ' score=';
		nextPutAll: (self score printShowingDecimalPlaces: 2);
		space;
		print: candidate;
		nextPut: $)
]

{ #category : 'accessing' }
GeminiRankedCandidate >> rank [

	^ rank
]

{ #category : 'accessing' }
GeminiRankedCandidate >> rank: anInteger [

	rank := anInteger
]

{ #category : 'accessing' }
GeminiRankedCandidate >> score [

	^ answer score
]
