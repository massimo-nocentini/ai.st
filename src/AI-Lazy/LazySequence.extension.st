Extension { #name : 'LazySequence' }

{ #category : '*AI-Lazy' }
LazySequence >> lazyExtractWithSchema: anAISchema instructions: instructionsOrNil [

	^ self
		  lazyExtractWithSchema: anAISchema
		  as: nil
		  instructions: instructionsOrNil
		  client: nil
]

{ #category : '*AI-Lazy' }
LazySequence >> lazyExtractWithSchema: anAISchema as: aClassOrBlockOrNil instructions: instructionsOrNil client: aStructuredClient [
	"Lazily extract a structured value per element as elements are pulled by a terminal.
	Note: if the upstream source is an open SQLite cursor on a database with concurrent writers, materialize local rows first (`asArray lazy`) so the read transaction is closed before remote HTTP calls."

	^ self collect: [ :item |
		  (aStructuredClient ifNil: [ GeminiStructuredClient default ])
			  extract: anAISchema
			  as: aClassOrBlockOrNil
			  instructions: instructionsOrNil
			  on: item ]
]

{ #category : '*AI-Lazy' }
LazySequence >> lazyRejectByDecision: instructionsString threshold: probability [

	^ self
		  lazyRejectByDecision: instructionsString
		  threshold: probability
		  batchSize: 64
		  client: nil
		  using: [ :each | each asString ]
]

{ #category : '*AI-Lazy' }
LazySequence >> lazyRejectByDecision: instructionsString threshold: probability batchSize: batchInteger client: aDecisionsClient using: textBlock [
	"Evaluate items lazily in batches of `batchInteger` (1..1000) via the Gemini Decisions API.
	Early-stopping terminals (such as `first:`) stop at batch granularity and close the upstream cursor without evaluating remaining batches."

	^ (self chunked: batchInteger) flatCollect: [ :batch |
		  AICollectionOperations
			  select: batch
			  byDecision: instructionsString
			  threshold: probability
			  client: aDecisionsClient
			  batchSize: batchInteger
			  negate: true
			  using: textBlock ]
]

{ #category : '*AI-Lazy' }
LazySequence >> lazySelectByDecision: instructionsString threshold: probability [

	^ self
		  lazySelectByDecision: instructionsString
		  threshold: probability
		  batchSize: 64
		  client: nil
		  using: [ :each | each asString ]
]

{ #category : '*AI-Lazy' }
LazySequence >> lazySelectByDecision: instructionsString threshold: probability batchSize: batchInteger client: aDecisionsClient using: textBlock [
	"Evaluate items lazily in batches of `batchInteger` (1..1000) via the Gemini Decisions API.
	Early-stopping terminals (such as `first:`) stop at batch granularity and close the upstream cursor without evaluating remaining batches.
	Note: if the upstream source is an open SQLite cursor on a database with concurrent writers, materialize local rows first (`asArray lazy`) so the SQLite read transaction is not held across HTTP requests."

	^ (self chunked: batchInteger) flatCollect: [ :batch |
		  AICollectionOperations
			  select: batch
			  byDecision: instructionsString
			  threshold: probability
			  client: aDecisionsClient
			  batchSize: batchInteger
			  negate: false
			  using: textBlock ]
]
