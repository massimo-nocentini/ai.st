"
I execute AI collection pipelines:
- `selectByDecision:`, `rejectByDecision:`, and `groupedByDecision:` batch up to 1,000 items into a single `v1beta/decisions` forward pass (`ceil(N / batchSize)` HTTP requests, 0 output tokens), JSON-encoding each item's text on one line so embedded newlines or `[Item k]` text cannot spoof sibling item labels.
- `rerankedByDecision:` delegates to `GeminiDecisionReranker` (single-pass up to 1,000 items).
- `nearestByEmbeddingTo:` batch-embeds items via `:batchEmbedContents` (100 items per request) and scores locally in SIMD `Float32Array` memory.
- `extractAllWithSchema:` extracts one schema-validated value per element via `GeminiStructuredClient`.
"
Class {
	#name : 'AICollectionOperations',
	#superclass : 'Object',
	#category : 'AI-Collections',
	#package : 'AI-Collections'
}

{ #category : 'private' }
AICollectionOperations class >> coerceCollection: keptItems indices: keptIndices fromOriginal: originalCollection [

	| rebuilt |
	originalCollection isDictionary ifTrue: [
		| assocs |
		assocs := originalCollection associations.
		rebuilt := originalCollection species new.
		keptIndices do: [ :idx |
			| assoc |
			assoc := assocs at: idx.
			rebuilt at: assoc key put: assoc value ].
		^ rebuilt ].
	(originalCollection isKindOf: SortedCollection) ifTrue: [
		rebuilt := SortedCollection sortBlock: originalCollection sortBlock.
		rebuilt addAll: keptItems.
		^ rebuilt ].
	originalCollection isSequenceable ifTrue: [
		^ originalCollection species withAll: keptItems ].
	^ keptItems as: originalCollection species
]

{ #category : 'constants' }
AICollectionOperations class >> defaultDecisionBatchSize [

	^ 1000
]

{ #category : 'private' }
AICollectionOperations class >> elementsOf: aCollection [

	aCollection isDictionary ifTrue: [
		^ (aCollection associations collect: #value) asArray ].
	^ aCollection asArray
]

{ #category : 'private' }
AICollectionOperations class >> encodeSafeSingleLineText: aString [
	"Encode as a JSON string literal so newlines, carriage returns, quotes, and `[Item N]` substrings stay strictly escaped inside one line."

	^ AIJsonCodec default encode: aString asString
]

{ #category : 'structured' }
AICollectionOperations class >> extractAll: aCollection withSchema: anAISchema as: aClassOrBlockOrNil instructions: instructionsOrNil client: aStructuredClient using: inputBlock [

	| items client |
	anAISchema ifNil: [
		AIValidationError signal: 'extractAllWithSchema: requires an AISchema.' ].
	items := self elementsOf: aCollection.
	items isEmpty ifTrue: [ ^ #(  ) ].
	client := aStructuredClient ifNil: [ GeminiStructuredClient default ].
	^ items collect: [ :item |
		  client
			  extract: anAISchema
			  as: aClassOrBlockOrNil
			  instructions: instructionsOrNil
			  on: (inputBlock value: item) ]
]

{ #category : 'decisions' }
AICollectionOperations class >> group: aCollection byDecision: instructionsString criteria: aCriteria minConfidence: minConfidence otherwise: fallbackKey client: aDecisionsClient batchSize: batchInteger using: textBlock [

	| items client groups total start end chunk builder rubric response |
	(instructionsString isNil or: [ instructionsString isEmpty ]) ifTrue: [
		AIValidationError signal: 'groupedByDecision: instructions must not be empty.' ].
	(batchInteger isInteger and: [ batchInteger between: 1 and: 1000 ]) ifFalse: [
		AIValidationError signal: 'Decisions API batchSize must be between 1 and 1,000.' ].
	items := self elementsOf: aCollection.
	groups := OrderedDictionary new.
	items isEmpty ifTrue: [ ^ groups ].
	client := aDecisionsClient ifNil: [ GeminiDecisionsClient default ].
	total := items size.
	start := 1.
	[ start <= total ] whileTrue: [
		end := (start + batchInteger - 1) min: total.
		chunk := items copyFrom: start to: end.
		builder := AIInputBuilder new.
		rubric := GeminiDecisionRubric new.
		chunk withIndexDo: [ :item :idx |
			| label key encodedText |
			label := 'Item ' , idx printString.
			key := 'item_' , idx printString.
			encodedText := self encodeSafeSingleLineText: (textBlock value: item) asString.
			builder line: '[' , label , '] ' , encodedText.
			rubric
				choose: key
				instructions: 'For [' , label , ']: ' , instructionsString
				criteria: aCriteria ].
		response := client evaluate: rubric on: builder.
		chunk withIndexDo: [ :item :idx |
			| answer bucketKey bucket |
			answer := response at: 'item_' , idx printString.
			bucketKey := answer confidence >= minConfidence
				             ifTrue: [ answer choice asSymbol ]
				             ifFalse: [ fallbackKey ].
			bucket := groups at: bucketKey ifAbsentPut: [ OrderedCollection new ].
			bucket add: item ].
		start := end + 1 ].
	^ groups
]

{ #category : 'embeddings' }
AICollectionOperations class >> nearestIn: aCollection byEmbeddingTo: aQueryInput top: kInteger client: anEmbeddingsClient using: textBlock [

	| items store |
	(kInteger isInteger and: [ kInteger >= 0 ]) ifFalse: [
		AIValidationError signal: 'Top-K parameter must be a non-negative Integer.' ].
	items := self elementsOf: aCollection.
	(items isEmpty or: [ kInteger = 0 ]) ifTrue: [ ^ #(  ) ].
	store := AIMemoryEmbeddingStore new
		         embeddingClient: (anEmbeddingsClient ifNil: [ GeminiEmbeddingsClient default ]);
		         yourself.
	store
		indexAll: (1 to: items size)
		key: [ :idx | idx printString ]
		text: [ :idx | (textBlock value: (items at: idx)) asString ].
	store entries withIndexDo: [ :entry :idx | entry object: (items at: idx) ].
	^ store nearestTo: aQueryInput top: kInteger
]

{ #category : 'decisions' }
AICollectionOperations class >> rerank: aCollection byDecision: aQueryString top: kInteger client: aDecisionsClient using: textBlock [

	| client ranked limit |
	(kInteger notNil and: [ (kInteger isInteger and: [ kInteger >= 0 ]) not ]) ifTrue: [
		AIValidationError signal: 'Top-K parameter must be a non-negative Integer.' ].
	client := aDecisionsClient ifNil: [ GeminiDecisionsClient default ].
	ranked := client reranker
		          rank: (self elementsOf: aCollection)
		          query: aQueryString
		          using: textBlock.
	limit := kInteger
		         ifNil: [ ranked size ]
		         ifNotNil: [ kInteger min: ranked size ].
	^ (1 to: limit) collect: [ :i | (ranked at: i) candidate ]
]

{ #category : 'decisions' }
AICollectionOperations class >> select: aCollection byDecision: instructionsString threshold: probability client: aDecisionsClient batchSize: batchInteger negate: negateBoolean using: textBlock [

	| items client kept keptIndices total start end chunk builder rubric response |
	(instructionsString isNil or: [ instructionsString isEmpty ]) ifTrue: [
		AIValidationError signal: 'selectByDecision: instructions must not be empty.' ].
	(probability isNumber and: [ probability between: 0.0 and: 1.0 ]) ifFalse: [
		AIValidationError signal: 'Decision probability threshold must be between 0.0 and 1.0.' ].
	(batchInteger isInteger and: [ batchInteger between: 1 and: 1000 ]) ifFalse: [
		AIValidationError signal: 'Decisions API batchSize must be between 1 and 1,000.' ].
	items := self elementsOf: aCollection.
	items isEmpty ifTrue: [
		^ self
			  coerceCollection: #(  )
			  indices: #(  )
			  fromOriginal: aCollection ].
	client := aDecisionsClient ifNil: [ GeminiDecisionsClient default ].
	kept := OrderedCollection new.
	keptIndices := OrderedCollection new.
	total := items size.
	start := 1.
	[ start <= total ] whileTrue: [
		end := (start + batchInteger - 1) min: total.
		chunk := items copyFrom: start to: end.
		builder := AIInputBuilder new.
		rubric := GeminiDecisionRubric new.
		chunk withIndexDo: [ :item :idx |
			| label key encodedText |
			label := 'Item ' , idx printString.
			key := 'item_' , idx printString.
			encodedText := self encodeSafeSingleLineText: (textBlock value: item) asString.
			builder line: '[' , label , '] ' , encodedText.
			rubric
				yesNo: key
				instructions: 'For [' , label , ']: ' , instructionsString ].
		response := client evaluate: rubric on: builder.
		chunk withIndexDo: [ :item :idx |
			| answer matches |
			answer := response at: 'item_' , idx printString.
			matches := answer probability >= probability.
			negateBoolean ifTrue: [ matches := matches not ].
			matches ifTrue: [
				kept add: item.
				keptIndices add: start + idx - 1 ] ].
		start := end + 1 ].
	^ self
		  coerceCollection: kept asArray
		  indices: keptIndices asArray
		  fromOriginal: aCollection
]
