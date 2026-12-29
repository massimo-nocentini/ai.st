"
I am an in-memory vector store backed by a contiguous column-major `Float32Array` slab (`dimension * capacity`).
- Appending a new L2-normalized vector grows the slab geometrically (`16, 32, 64, ...`) in amortized O(1) time without re-striding existing columns.
- `nearestToVector:top:` scores all stored vectors via `AIVectorMath` (`FloatArrayPlugin` `dot:` for single queries, `MatrixVM` 4x4-tiled SIMD `primitiveGemmF32` for 4+ query batches).
- `indexAll:key:text:metadata:` validates model and dimension compatibility upfront (before any paid HTTP call), deduplicates repeated keys within a batch, computes canonical SHA-256 content hashes, embeds only new/changed texts, and persists metadata-only updates cleanly.
"
Class {
	#name : 'AIMemoryEmbeddingStore',
	#superclass : 'Object',
	#instVars : [
		'dimension',
		'modelName',
		'entries',
		'indexByKey',
		'slab',
		'capacity',
		'embeddingClient',
		'reranker'
	],
	#category : 'AI-Embeddings-Store',
	#package : 'AI-Embeddings',
	#tag : 'Store'
}

{ #category : 'adding' }
AIMemoryEmbeddingStore >> addOrUpdateEntry: anAIEmbeddingEntry [

	| normVec dim entryModel existingIdx |
	self validateEntryBeforeInstall: anAIEmbeddingEntry.
	normVec := AIVectorMath normalizedCopyOf: anAIEmbeddingEntry vector.
	dim := normVec size.
	entryModel := (anAIEmbeddingEntry model ifNil: [ 'manual' ]) asString.
	dimension ifNil: [
		dimension := dim.
		modelName := entryModel.
		capacity := 16.
		slab := Float32Array new: dimension * capacity ].
	anAIEmbeddingEntry metadata: (self deepCopyMetadataValue: anAIEmbeddingEntry metadata).
	anAIEmbeddingEntry model: entryModel.
	anAIEmbeddingEntry vector: normVec.
	existingIdx := indexByKey at: anAIEmbeddingEntry key ifAbsent: [ nil ].
	existingIdx
		ifNotNil: [
			entries at: existingIdx put: anAIEmbeddingEntry.
			self writeSlabColumnAt: existingIdx vector: normVec ]
		ifNil: [
			self ensureCapacityFor: entries size + 1.
			entries add: anAIEmbeddingEntry.
			indexByKey at: anAIEmbeddingEntry key put: entries size.
			self writeSlabColumnAt: entries size vector: normVec ].
	^ anAIEmbeddingEntry
]

{ #category : 'removing' }
AIMemoryEmbeddingStore >> clear [

	entries removeAll.
	indexByKey removeAll.
	dimension := nil.
	modelName := nil.
	slab := nil.
	capacity := 0
]

{ #category : 'private' }
AIMemoryEmbeddingStore >> deepCopyMetadataValue: anObject [

	anObject isDictionary ifTrue: [
		| copy |
		copy := anObject species new.
		anObject keysAndValuesDo: [ :k :v |
			copy at: k put: (self deepCopyMetadataValue: v) ].
		^ copy ].
	(anObject isCollection and: [ anObject isString not and: [ (anObject isKindOf: ByteArray) not ] ])
		ifTrue: [ ^ anObject collect: [ :each | self deepCopyMetadataValue: each ] ].
	^ anObject
]

{ #category : 'accessing' }
AIMemoryEmbeddingStore >> defaultEmbeddingClient [

	| cls |
	cls := Smalltalk globals at: #GeminiEmbeddingsClient ifAbsent: [
		       AIConfigurationError signal:
			       'No embeddingClient configured on store and GeminiEmbeddingsClient is not loaded.' ].
	^ cls default
]

{ #category : 'accessing' }
AIMemoryEmbeddingStore >> defaultReranker [

	| cls |
	cls := Smalltalk globals at: #GeminiDecisionsClient ifAbsent: [
		       AIConfigurationError signal:
			       'No reranker configured on store and GeminiDecisionsClient is not loaded.' ].
	^ cls default reranker
]

{ #category : 'accessing' }
AIMemoryEmbeddingStore >> dimension [

	self ensureReady.
	^ dimension
]

{ #category : 'accessing' }
AIMemoryEmbeddingStore >> embeddingClient [

	^ embeddingClient ifNil: [ self defaultEmbeddingClient ]
]

{ #category : 'accessing' }
AIMemoryEmbeddingStore >> embeddingClient: aClient [

	embeddingClient := aClient
]

{ #category : 'private' }
AIMemoryEmbeddingStore >> ensureCapacityFor: neededCount [

	| newCapacity newSlab usedFloats |
	neededCount <= capacity ifTrue: [ ^ self ].
	newCapacity := capacity max: 16.
	[ newCapacity < neededCount ] whileTrue: [ newCapacity := newCapacity * 2 ].
	newSlab := Float32Array new: dimension * newCapacity.
	usedFloats := dimension * entries size.
	usedFloats > 0 ifTrue: [
		newSlab replaceFrom: 1 to: usedFloats with: slab startingAt: 1 ].
	slab := newSlab.
	capacity := newCapacity
]

{ #category : 'private' }
AIMemoryEmbeddingStore >> ensureReady [
	"Hook overridden by persistent subclasses (such as AISQLiteEmbeddingStore) to reopen closed connections before reading or writing memory."

	^ self
]

{ #category : 'accessing' }
AIMemoryEmbeddingStore >> entries [

	self ensureReady.
	^ entries asArray
]

{ #category : 'accessing' }
AIMemoryEmbeddingStore >> entryAt: aKeyString [

	^ self entryAt: aKeyString ifAbsent: [
		  KeyNotFound signalFor: aKeyString in: self ]
]

{ #category : 'accessing' }
AIMemoryEmbeddingStore >> entryAt: aKeyString ifAbsent: aBlock [

	| idx |
	self ensureReady.
	idx := indexByKey at: aKeyString asString ifAbsent: [ ^ aBlock value ].
	^ entries at: idx
]

{ #category : 'testing' }
AIMemoryEmbeddingStore >> includesKey: aKeyString [

	self ensureReady.
	^ indexByKey includesKey: aKeyString asString
]

{ #category : 'indexing' }
AIMemoryEmbeddingStore >> indexAll: aCollection key: keyBlock text: textBlock [

	^ self
		  indexAll: aCollection
		  key: keyBlock
		  text: textBlock
		  metadata: nil
]

{ #category : 'indexing' }
AIMemoryEmbeddingStore >> indexAll: aCollection key: keyBlock text: textBlock metadata: metadataBlockOrNil [
	"Compute canonical SHA-256 content hashes (covering model, outputDimensionality, taskType, and UTF-8 text), validate compatibility upfront before making paid HTTP calls, deduplicate repeated keys in the same batch (last-wins), and persist both new embeddings and metadata-only updates atomically."

	| items client clientModel targetDim taskType dedupByKey orderedKeys pending metadataUpdates newEntries vectors |
	items := aCollection asArray.
	self ensureReady.
	items isEmpty ifTrue: [ ^ #(  ) ].
	client := self embeddingClient.
	self validateClientCompatibility: client.
	clientModel := (client respondsTo: #model)
		               ifTrue: [ client model asString ]
		               ifFalse: [ 'custom' ].
	targetDim := (client respondsTo: #outputDimensionality)
		             ifTrue: [ client outputDimensionality ]
		             ifFalse: [ dimension ].
	taskType := (client respondsTo: #effectiveDocumentTaskType)
		            ifTrue: [ client effectiveDocumentTaskType ]
		            ifFalse: [ 'RETRIEVAL_DOCUMENT' ].
	dedupByKey := OrderedDictionary new.
	orderedKeys := OrderedCollection new: items size.
	items do: [ :item |
		| k txt meta |
		k := (keyBlock value: item) asString.
		k isEmpty ifTrue: [
			AIValidationError signal: 'Embedding entry key must be a non-empty String.' ].
		txt := (textBlock value: item) asString.
		meta := metadataBlockOrNil
			        ifNil: [ OrderedDictionary new ]
			        ifNotNil: [
				        self deepCopyMetadataValue:
					        ((metadataBlockOrNil value: item) ifNil: [ OrderedDictionary new ]) ].
		self validateMetadataSerializable: meta.
		orderedKeys add: k.
		dedupByKey
			at: k
			put: (OrderedDictionary new
					 at: #item put: item;
					 at: #key put: k;
					 at: #text put: txt;
					 at: #metadata put: meta;
					 at: #hash
					 put: (AIEmbeddingEntry
							  contentHashForModel: clientModel
							  dimension: targetDim
							  taskType: taskType
							  title: nil
							  text: txt);
					 yourself) ].
	pending := OrderedCollection new.
	metadataUpdates := OrderedCollection new.
	dedupByKey valuesDo: [ :spec |
		| k existing |
		k := spec at: #key.
		existing := self entryAt: k ifAbsent: [ nil ].
		(existing notNil and: [
			 existing contentHash = (spec at: #hash) and: [ existing model = clientModel ] ])
			ifTrue: [
				existing metadata = (spec at: #metadata)
					ifTrue: [ existing object: (spec at: #item) ]
					ifFalse: [ metadataUpdates add: existing -> spec ] ]
			ifFalse: [ pending add: spec ] ].
	metadataUpdates notEmpty ifTrue: [
		self persistAndApplyMetadataUpdates: metadataUpdates ].
	pending notEmpty ifTrue: [
		vectors := client embedDocuments: (pending collect: [ :spec | spec at: #text ]).
		vectors size = pending size ifFalse: [
			AIResponseFormatError signal:
				'Embedding client returned ' , vectors size printString
				, ' vectors for ' , pending size printString , ' documents.' ].
		newEntries := Array new: pending size.
		1 to: pending size do: [ :i |
			| spec normVec |
			spec := pending at: i.
			normVec := AIVectorMath normalizedCopyOf: (vectors at: i).
			newEntries at: i put: (AIEmbeddingEntry new
					 key: (spec at: #key);
					 text: (spec at: #text);
					 contentHash: (spec at: #hash);
					 metadata: (spec at: #metadata);
					 model: clientModel;
					 object: (spec at: #item);
					 vector: normVec;
					 yourself) ].
		self persistAndInstallEntries: newEntries ].
	^ (orderedKeys collect: [ :k | self entryAt: k ]) asArray
]

{ #category : 'initialization' }
AIMemoryEmbeddingStore >> initialize [

	super initialize.
	dimension := nil.
	modelName := nil.
	entries := OrderedCollection new.
	indexByKey := Dictionary new.
	slab := nil.
	capacity := 0
]

{ #category : 'testing' }
AIMemoryEmbeddingStore >> isEmpty [

	self ensureReady.
	^ entries isEmpty
]

{ #category : 'accessing' }
AIMemoryEmbeddingStore >> modelName [

	self ensureReady.
	^ modelName
]

{ #category : 'searching' }
AIMemoryEmbeddingStore >> nearestTo: aQueryInput top: kInteger [

	| client queryVector |
	(kInteger isInteger and: [ kInteger >= 0 ]) ifFalse: [
		AIValidationError signal: 'Top-K parameter must be a non-negative Integer.' ].
	self ensureReady.
	(self isEmpty or: [ kInteger = 0 ]) ifTrue: [ ^ #(  ) ].
	client := self embeddingClient.
	self validateClientCompatibility: client.
	queryVector := client embedQuery: aQueryInput.
	^ self nearestToVector: queryVector top: kInteger
]

{ #category : 'searching' }
AIMemoryEmbeddingStore >> nearestToAndRerank: aQueryString candidates: candidateCount top: kInteger [

	| initial ranked limit |
	(kInteger isInteger and: [ kInteger >= 0 ]) ifFalse: [
		AIValidationError signal: 'Top-K parameter must be a non-negative Integer.' ].
	(candidateCount isInteger and: [ candidateCount >= 0 ]) ifFalse: [
		AIValidationError signal: 'candidateCount must be a non-negative Integer.' ].
	kInteger = 0 ifTrue: [ ^ #(  ) ].
	initial := self nearestTo: aQueryString top: (candidateCount max: kInteger).
	initial isEmpty ifTrue: [ ^ #(  ) ].
	ranked := self reranker
		          rank: initial
		          query: aQueryString
		          using: [ :match | match text ].
	limit := kInteger min: ranked size.
	^ (1 to: limit) collect: [ :idx |
		  | r match |
		  r := ranked at: idx.
		  match := r candidate copy.
		  match
			  rank: idx;
			  score: r score;
			  rerankAnswer: r answer;
			  yourself ]
]

{ #category : 'searching' }
AIMemoryEmbeddingStore >> nearestToVector: aQueryVector top: kInteger [

	| normQuery scores topPairs |
	(kInteger isInteger and: [ kInteger >= 0 ]) ifFalse: [
		AIValidationError signal: 'Top-K parameter must be a non-negative Integer.' ].
	self ensureReady.
	(self isEmpty or: [ kInteger = 0 ]) ifTrue: [ ^ #(  ) ].
	normQuery := AIVectorMath normalizedCopyOf: aQueryVector.
	scores := AIVectorMath
		          scoreNormalizedSlab: slab
		          dimension: dimension
		          count: entries size
		          againstQuery: normQuery.
	topPairs := AIVectorMath topIndicesAndScoresFrom: scores k: kInteger.
	^ topPairs withIndexCollect: [ :assoc :rankIdx |
		  AIEmbeddingMatch
			  entry: (entries at: assoc key)
			  score: assoc value
			  rank: rankIdx ]
]

{ #category : 'private' }
AIMemoryEmbeddingStore >> persistAndApplyMetadataUpdates: associationsOfExistingToSpec [

	associationsOfExistingToSpec do: [ :assoc |
		assoc key
			metadata: (assoc value at: #metadata);
			object: (assoc value at: #item) ]
]

{ #category : 'private' }
AIMemoryEmbeddingStore >> persistAndInstallEntries: anEntryCollection [

	| batchDim batchModel |
	batchDim := dimension.
	batchModel := modelName.
	anEntryCollection do: [ :entry |
		| normVec entryModel |
		self validateEntryBeforeInstall: entry againstDimension: batchDim model: batchModel.
		normVec := AIVectorMath normalizedCopyOf: entry vector.
		entryModel := (entry model ifNil: [ 'manual' ]) asString.
		batchDim ifNil: [
			batchDim := normVec size.
			batchModel := entryModel ] ].
	anEntryCollection do: [ :entry | self addOrUpdateEntry: entry ]
]

{ #category : 'adding' }
AIMemoryEmbeddingStore >> putKey: aKeyString text: aTextString vector: aVector [

	^ self
		  putKey: aKeyString
		  text: aTextString
		  vector: aVector
		  metadata: nil
		  model: 'manual'
]

{ #category : 'adding' }
AIMemoryEmbeddingStore >> putKey: aKeyString text: aTextString vector: aVector metadata: aMetadataDictOrNil model: aModelString [

	| meta entry |
	self ensureReady.
	meta := aMetadataDictOrNil
		        ifNil: [ OrderedDictionary new ]
		        ifNotNil: [ aMetadataDictOrNil copy ].
	self validateMetadataSerializable: meta.
	entry := AIEmbeddingEntry new
		         key: aKeyString asString;
		         text: aTextString asString;
		         contentHash: (AIEmbeddingEntry sha256ForText: aTextString asString);
		         metadata: meta;
		         model: (aModelString ifNil: [ 'manual' ]);
		         vector: (AIVectorMath normalizedCopyOf: aVector);
		         yourself.
	self persistAndInstallEntries: { entry }.
	^ entry
]

{ #category : 'removing' }
AIMemoryEmbeddingStore >> removeFromMemoryKey: aKeyString ifAbsent: aBlock [

	| key idx removed lastIdx movedEntry lastOffset targetOffset |
	key := aKeyString asString.
	idx := indexByKey removeKey: key ifAbsent: [ ^ aBlock value ].
	removed := entries at: idx.
	lastIdx := entries size.
	idx < lastIdx ifTrue: [
		movedEntry := entries at: lastIdx.
		entries at: idx put: movedEntry.
		indexByKey at: movedEntry key put: idx.
		lastOffset := (lastIdx - 1) * dimension + 1.
		targetOffset := (idx - 1) * dimension + 1.
		slab
			replaceFrom: targetOffset
			to: targetOffset + dimension - 1
			with: slab
			startingAt: lastOffset ].
	entries removeLast.
	entries isEmpty ifTrue: [
		dimension := nil.
		modelName := nil.
		slab := nil.
		capacity := 0 ].
	^ removed
]

{ #category : 'removing' }
AIMemoryEmbeddingStore >> removeKey: aKeyString ifAbsent: aBlock [

	^ self removeFromMemoryKey: aKeyString ifAbsent: aBlock
]

{ #category : 'accessing' }
AIMemoryEmbeddingStore >> reranker [

	^ reranker ifNil: [ self defaultReranker ]
]

{ #category : 'accessing' }
AIMemoryEmbeddingStore >> reranker: aReranker [

	reranker := aReranker
]

{ #category : 'accessing' }
AIMemoryEmbeddingStore >> size [

	self ensureReady.
	^ entries size
]

{ #category : 'validation' }
AIMemoryEmbeddingStore >> validateClientCompatibility: aClient [

	| clientModel clientDim |
	clientModel := (aClient respondsTo: #model)
		               ifTrue: [ aClient model asString ]
		               ifFalse: [ nil ].
	(modelName notNil and: [ clientModel notNil and: [ modelName ~= clientModel ] ]) ifTrue: [
		AIValidationError signal:
			'Embedding model mismatch: store holds ''' , modelName
			, ''' vectors and cannot use client with ''' , clientModel , '''.' ].
	clientDim := (aClient respondsTo: #outputDimensionality)
		             ifTrue: [ aClient outputDimensionality ]
		             ifFalse: [ nil ].
	(dimension notNil and: [ clientDim notNil and: [ dimension ~= clientDim ] ]) ifTrue: [
		AIValidationError signal:
			'Embedding dimension mismatch: store holds ' , dimension printString
			, '-dim vectors and cannot use client configured for '
			, clientDim printString , ' dims.' ]
]

{ #category : 'validation' }
AIMemoryEmbeddingStore >> validateEntryBeforeInstall: anAIEmbeddingEntry [

	self
		validateEntryBeforeInstall: anAIEmbeddingEntry
		againstDimension: dimension
		model: modelName
]

{ #category : 'validation' }
AIMemoryEmbeddingStore >> validateEntryBeforeInstall: anAIEmbeddingEntry againstDimension: expectedDim model: expectedModel [

	| normVec dim entryModel |
	(anAIEmbeddingEntry key isNil or: [ anAIEmbeddingEntry key isEmpty ]) ifTrue: [
		AIValidationError signal: 'Embedding entry key must be a non-empty String.' ].
	normVec := AIVectorMath normalizedCopyOf: anAIEmbeddingEntry vector.
	dim := normVec size.
	entryModel := (anAIEmbeddingEntry model ifNil: [ 'manual' ]) asString.
	expectedDim ifNotNil: [
		expectedDim = dim ifFalse: [
			AIValidationError signal:
				'Embedding dimension mismatch: store expects ' , expectedDim printString
				, ', got ' , dim printString , '.' ] ].
	expectedModel ifNotNil: [
		expectedModel = entryModel ifFalse: [
			AIValidationError signal:
				'Embedding model mismatch: store holds ''' , expectedModel
				, ''' vectors and cannot mix ''' , entryModel , ''' without clear.' ] ]
]

{ #category : 'validation' }
AIMemoryEmbeddingStore >> validateMetadataSerializable: aMetadataDictionary [

	aMetadataDictionary ifNil: [ ^ self ].
	aMetadataDictionary isDictionary ifFalse: [
		AIValidationError signal: 'Embedding metadata must be a Dictionary.' ].
	aMetadataDictionary isEmpty ifTrue: [ ^ self ].
	AIJsonCodec default encode: aMetadataDictionary
]

{ #category : 'private' }
AIMemoryEmbeddingStore >> writeSlabColumnAt: oneBasedColumnIndex vector: normVecF32 [

	| startOffset |
	startOffset := (oneBasedColumnIndex - 1) * dimension + 1.
	slab
		replaceFrom: startOffset
		to: startOffset + dimension - 1
		with: normVecF32
		startingAt: 1
]
