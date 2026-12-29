Extension { #name : 'Collection' }

{ #category : '*AI-Collections' }
Collection >> extractAllWithSchema: anAISchema instructions: instructionsOrNil [

	^ self
		  extractAllWithSchema: anAISchema
		  as: nil
		  instructions: instructionsOrNil
		  client: nil
		  using: [ :each | each asString ]
]

{ #category : '*AI-Collections' }
Collection >> extractAllWithSchema: anAISchema as: aClassOrBlockOrNil instructions: instructionsOrNil client: aStructuredClient using: inputBlock [

	^ AICollectionOperations
		  extractAll: self
		  withSchema: anAISchema
		  as: aClassOrBlockOrNil
		  instructions: instructionsOrNil
		  client: aStructuredClient
		  using: inputBlock
]

{ #category : '*AI-Collections' }
Collection >> groupedByDecision: instructionsString criteria: aCriteria [

	^ self
		  groupedByDecision: instructionsString
		  criteria: aCriteria
		  minConfidence: 0.0
		  otherwise: #uncertain
		  client: nil
		  using: [ :each | each asString ]
]

{ #category : '*AI-Collections' }
Collection >> groupedByDecision: instructionsString criteria: aCriteria minConfidence: minConfidence otherwise: fallbackKey using: textBlock [

	^ self
		  groupedByDecision: instructionsString
		  criteria: aCriteria
		  minConfidence: minConfidence
		  otherwise: fallbackKey
		  client: nil
		  using: textBlock
]

{ #category : '*AI-Collections' }
Collection >> groupedByDecision: instructionsString criteria: aCriteria minConfidence: minConfidence otherwise: fallbackKey client: aDecisionsClient using: textBlock [

	^ AICollectionOperations
		  group: self
		  byDecision: instructionsString
		  criteria: aCriteria
		  minConfidence: minConfidence
		  otherwise: fallbackKey
		  client: aDecisionsClient
		  batchSize: AICollectionOperations defaultDecisionBatchSize
		  using: textBlock
]

{ #category : '*AI-Collections' }
Collection >> nearestByEmbeddingTo: aQueryInput top: kInteger [

	^ self
		  nearestByEmbeddingTo: aQueryInput
		  top: kInteger
		  client: nil
		  using: [ :each | each asString ]
]

{ #category : '*AI-Collections' }
Collection >> nearestByEmbeddingTo: aQueryInput top: kInteger using: textBlock [

	^ self
		  nearestByEmbeddingTo: aQueryInput
		  top: kInteger
		  client: nil
		  using: textBlock
]

{ #category : '*AI-Collections' }
Collection >> nearestByEmbeddingTo: aQueryInput top: kInteger client: anEmbeddingsClient using: textBlock [

	^ AICollectionOperations
		  nearestIn: self
		  byEmbeddingTo: aQueryInput
		  top: kInteger
		  client: anEmbeddingsClient
		  using: textBlock
]

{ #category : '*AI-Collections' }
Collection >> rejectByDecision: instructionsString threshold: probability [

	^ self
		  rejectByDecision: instructionsString
		  threshold: probability
		  client: nil
		  using: [ :each | each asString ]
]

{ #category : '*AI-Collections' }
Collection >> rejectByDecision: instructionsString threshold: probability using: textBlock [

	^ self
		  rejectByDecision: instructionsString
		  threshold: probability
		  client: nil
		  using: textBlock
]

{ #category : '*AI-Collections' }
Collection >> rejectByDecision: instructionsString threshold: probability client: aDecisionsClient using: textBlock [

	^ AICollectionOperations
		  select: self
		  byDecision: instructionsString
		  threshold: probability
		  client: aDecisionsClient
		  batchSize: AICollectionOperations defaultDecisionBatchSize
		  negate: true
		  using: textBlock
]

{ #category : '*AI-Collections' }
Collection >> rerankedByDecision: aQueryString top: kInteger [

	^ self
		  rerankedByDecision: aQueryString
		  top: kInteger
		  client: nil
		  using: [ :each | each asString ]
]

{ #category : '*AI-Collections' }
Collection >> rerankedByDecision: aQueryString top: kInteger using: textBlock [

	^ self
		  rerankedByDecision: aQueryString
		  top: kInteger
		  client: nil
		  using: textBlock
]

{ #category : '*AI-Collections' }
Collection >> rerankedByDecision: aQueryString top: kInteger client: aDecisionsClient using: textBlock [

	^ AICollectionOperations
		  rerank: self
		  byDecision: aQueryString
		  top: kInteger
		  client: aDecisionsClient
		  using: textBlock
]

{ #category : '*AI-Collections' }
Collection >> selectByDecision: instructionsString threshold: probability [

	^ self
		  selectByDecision: instructionsString
		  threshold: probability
		  client: nil
		  using: [ :each | each asString ]
]

{ #category : '*AI-Collections' }
Collection >> selectByDecision: instructionsString threshold: probability using: textBlock [

	^ self
		  selectByDecision: instructionsString
		  threshold: probability
		  client: nil
		  using: textBlock
]

{ #category : '*AI-Collections' }
Collection >> selectByDecision: instructionsString threshold: probability client: aDecisionsClient using: textBlock [

	^ AICollectionOperations
		  select: self
		  byDecision: instructionsString
		  threshold: probability
		  client: aDecisionsClient
		  batchSize: AICollectionOperations defaultDecisionBatchSize
		  negate: false
		  using: textBlock
]
