"
I represent a ranked similarity match returned by an `AIEmbeddingStore` or `Collection>>#nearestByEmbeddingTo:top:`.
For dense queries `score` is cosine similarity in `[-1.0, 1.0]`; for Reciprocal Rank Fusion (`hybridSearch:top:`) `score` is the fused RRF score while `denseScore` and `lexicalRank` preserve the component signals.
"
Class {
	#name : 'AIEmbeddingMatch',
	#superclass : 'Object',
	#instVars : [
		'rank',
		'entry',
		'score',
		'denseScore',
		'lexicalRank',
		'rerankAnswer'
	],
	#category : 'AI-Embeddings-Model',
	#package : 'AI-Embeddings',
	#tag : 'Model'
}

{ #category : 'instance creation' }
AIEmbeddingMatch class >> entry: anAIEmbeddingEntry score: aFloat rank: anInteger [

	^ self new
		  entry: anAIEmbeddingEntry;
		  score: aFloat asFloat;
		  denseScore: aFloat asFloat;
		  rank: anInteger;
		  yourself
]

{ #category : 'accessing' }
AIEmbeddingMatch >> candidate [
	"Alias matching GeminiRankedCandidate protocol."

	^ self item
]

{ #category : 'accessing' }
AIEmbeddingMatch >> denseScore [

	^ denseScore
]

{ #category : 'accessing' }
AIEmbeddingMatch >> denseScore: aFloatOrNil [

	denseScore := aFloatOrNil ifNotNil: [ :v | v asFloat ]
]

{ #category : 'accessing' }
AIEmbeddingMatch >> displayProbability [
	"Clamped [0.0, 1.0] value suitable for Spec2 Inspector similarity bars."

	rerankAnswer ifNotNil: [ ^ rerankAnswer normalizedScore ].
	^ ((score ifNil: [ 0.0 ]) asFloat max: 0.0) min: 1.0
]

{ #category : 'accessing' }
AIEmbeddingMatch >> entry [

	^ entry
]

{ #category : 'accessing' }
AIEmbeddingMatch >> entry: anAIEmbeddingEntry [

	entry := anAIEmbeddingEntry
]

{ #category : 'accessing' }
AIEmbeddingMatch >> item [

	^ (entry notNil and: [ entry object notNil ])
		  ifTrue: [ entry object ]
		  ifFalse: [ entry ]
]

{ #category : 'accessing' }
AIEmbeddingMatch >> key [

	^ entry ifNotNil: [ entry key ]
]

{ #category : 'accessing' }
AIEmbeddingMatch >> lexicalRank [

	^ lexicalRank
]

{ #category : 'accessing' }
AIEmbeddingMatch >> lexicalRank: anIntegerOrNil [

	lexicalRank := anIntegerOrNil
]

{ #category : 'accessing' }
AIEmbeddingMatch >> metadata [

	^ entry ifNil: [ OrderedDictionary new ] ifNotNil: [ entry metadata ]
]

{ #category : 'printing' }
AIEmbeddingMatch >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPutAll: '(#';
		print: rank;
		space;
		print: self key;
		nextPutAll: ' score=';
		nextPutAll: ((score ifNil: [ 0.0 ]) printShowingDecimalPlaces: 4);
		nextPut: $)
]

{ #category : 'accessing' }
AIEmbeddingMatch >> rank [

	^ rank
]

{ #category : 'accessing' }
AIEmbeddingMatch >> rank: anInteger [

	rank := anInteger
]

{ #category : 'accessing' }
AIEmbeddingMatch >> rerankAnswer [

	^ rerankAnswer
]

{ #category : 'accessing' }
AIEmbeddingMatch >> rerankAnswer: aScoreAnswerOrNil [

	rerankAnswer := aScoreAnswerOrNil
]

{ #category : 'accessing' }
AIEmbeddingMatch >> score [

	^ score
]

{ #category : 'accessing' }
AIEmbeddingMatch >> score: aFloat [

	score := aFloat asFloat
]

{ #category : 'accessing' }
AIEmbeddingMatch >> text [

	^ entry ifNotNil: [ entry text ]
]
