Class {
	#name : 'AIEmbeddingStoreTest',
	#superclass : 'TestCase',
	#category : 'AI-Embeddings-Tests',
	#package : 'AI-Embeddings-Tests'
}

{ #category : 'helpers' }
AIEmbeddingStoreTest >> deterministicVectorForText: aString [

	| lc |
	lc := aString asLowercase.
	^ AIVectorMath normalizedCopyOf: {
		  ((lc includesSubstring: 'spur') ifTrue: [ 1.0 ] ifFalse: [ 0.05 ]).
		  ((lc includesSubstring: 'wasm') ifTrue: [ 1.0 ] ifFalse: [ 0.05 ]).
		  ((lc includesSubstring: 'sqlite') ifTrue: [ 1.0 ] ifFalse: [ 0.05 ]).
		  (aString size asFloat / 100.0) }
]

{ #category : 'helpers' }
AIEmbeddingStoreTest >> mockEmbeddingClientCountingInto: counterBox [

	| transport jsonCodec |
	jsonCodec := AIJsonCodec default.
	transport := AIBlockHttpTransport on: [ :req |
		             | decoded |
		             counterBox at: 1 put: (counterBox at: 1) + 1.
		             decoded := jsonCodec decode: req body.
		             (req url endsWith: ':batchEmbedContents')
			             ifTrue: [
				             | reqs embs |
				             reqs := decoded at: 'requests'.
				             embs := reqs collect: [ :r |
					                     | txt |
					                     txt := ((r at: 'content') at: 'parts') first at: 'text'.
					                     OrderedDictionary new
						                     at: 'values' put: (self deterministicVectorForText: txt) asArray;
						                     yourself ].
				             AIHttpResponse ok: (jsonCodec encode: (OrderedDictionary new
						               at: 'embeddings' put: embs asArray;
						               yourself)) ]
			             ifFalse: [
				             | txt |
				             txt := ((decoded at: 'content') at: 'parts') first at: 'text'.
				             AIHttpResponse ok: (jsonCodec encode: (OrderedDictionary new
						               at: 'embedding'
						               put: (OrderedDictionary new
								                at: 'values' put: (self deterministicVectorForText: txt) asArray;
								                yourself);
						               yourself)) ] ].
	^ (GeminiEmbeddingsClient withApiKey: 'offline-key')
		  outputDimensionality: 4;
		  transport: transport;
		  yourself
]

{ #category : 'tests' }
AIEmbeddingStoreTest >> testIncrementalContentHashDeduplicationSkipsUnchangedItems [

	| counter client store docs1 docs2 matches |
	counter := Array with: 0.
	client := self mockEmbeddingClientCountingInto: counter.
	store := AIMemoryEmbeddingStore new
		         embeddingClient: client;
		         yourself.
	docs1 := {
		         ('d1' -> 'Spur64 polymorphic inline cache layout').
		         ('d2' -> 'WebFetch wakes WebAssembly external semaphores').
		         ('d3' -> 'SQLite FTS5 BM25 lexical ranking') }.
	store indexAll: docs1 key: #key text: #value.
	self assert: counter first equals: 1.
	self assert: store size equals: 3.

	"Re-indexing identical content makes ZERO HTTP requests."
	store indexAll: docs1 key: #key text: #value.
	self assert: counter first equals: 1.

	"Modifying d2 and adding d4 embeds ONLY those 2 items in one batch request."
	docs2 := {
		         ('d1' -> 'Spur64 polymorphic inline cache layout').
		         ('d2' -> 'WebFetch wakes WebAssembly external semaphores and SSE').
		         ('d3' -> 'SQLite FTS5 BM25 lexical ranking').
		         ('d4' -> 'Spur64 scavenger compaction') }.
	store indexAll: docs2 key: #key text: #value.
	self assert: counter first equals: 2.
	self assert: client transport lastRequest body notEmpty.
	self assert: ((AIJsonCodec default decode: client transport lastRequest body) at: 'requests') size equals: 2.

	matches := store nearestTo: 'wasm browser fetch' top: 2.
	self assert: matches first key equals: 'd2'.
	self assert: matches first item equals: ('d2' -> 'WebFetch wakes WebAssembly external semaphores and SSE')
]

{ #category : 'tests' }
AIEmbeddingStoreTest >> testMemoryStoreGrowthRemovalAndDimensionValidation [

	| store top |
	store := AIMemoryEmbeddingStore new.
	1 to: 25 do: [ :i |
		store
			putKey: 'k' , i printString
			text: 'item ' , i printString
			vector: { i asFloat. 1.0. 0.0 } ].
	self assert: store size equals: 25.
	self assert: store dimension equals: 3.

	self
		should: [ store putKey: 'bad' text: 'bad' vector: #( 1.0 2.0 ) ]
		raise: AIValidationError.
	self
		should: [
			store
				putKey: 'badModel'
				text: 'bad model'
				vector: #( 1.0 2.0 3.0 )
				metadata: nil
				model: 'other-embedding-model' ]
		raise: AIValidationError.

	store removeKey: 'k25' ifAbsent: [ self fail ].
	self assert: store size equals: 24.
	self deny: (store includesKey: 'k25').

	top := store nearestToVector: #( 100.0 1.0 0.0 ) top: 3.
	self assert: top size equals: 3.
	self assert: top first key equals: 'k24'.
	self assert: top first rank equals: 1.

	store clear.
	self assert: store isEmpty
]

{ #category : 'tests' }
AIEmbeddingStoreTest >> testSQLiteStorePersistenceFts5HybridAndRerank [

	| counter embClient decTransport decClient store lexMatches hybridMatches reranked exported restored |
	AISQLiteEmbeddingStore isAvailable ifFalse: [ ^ self skip ].
	counter := Array with: 0.
	embClient := self mockEmbeddingClientCountingInto: counter.
	decTransport := AIBlockHttpTransport returningJson:
		                '{"answers":{'
		                , '"candidate_1":{"type":"score","score":1,"probabilities":{"0":0.1,"1":0.8,"2":0.1,"3":0.0},"confidence":0.8},'
		                , '"candidate_2":{"type":"score","score":3,"probabilities":{"0":0.0,"1":0.0,"2":0.05,"3":0.95},"confidence":0.95},'
		                , '"candidate_3":{"type":"score","score":0,"probabilities":{"0":0.9,"1":0.1,"2":0.0,"3":0.0},"confidence":0.9}'
		                , '}}'.
	decClient := (GeminiDecisionsClient withApiKey: 'offline-key')
		             transport: decTransport;
		             yourself.
	store := AISQLiteEmbeddingStore memory.
	[
		store
			embeddingClient: embClient;
			reranker: decClient reranker.
		store
			indexAll: {
					('m1' -> 'Spur64 object header and classIndex table').
					('m2' -> 'SQLitePlugin FTS5 unicode61 bm25 full text search').
					('m3' -> 'WebFetchPlugin asynchronous host event semaphore') }
			key: #key
			text: #value
			metadata: [ :assoc | OrderedDictionary new at: 'id' put: assoc key; yourself ].

		"FTS5 query with Smalltalk & punctuation operators must never syntax-error"
		lexMatches := store lexicalSearch: 'SQLitePlugin >> #bm25: "unicode61" -foo *bar*' top: 2.
		self assert: lexMatches notEmpty.
		self assert: lexMatches first key equals: 'm2'.
		self assert: lexMatches first lexicalRank equals: 1.

		hybridMatches := store hybridSearch: 'sqlite bm25 search' top: 3.
		self assert: hybridMatches first key equals: 'm2'.
		self assert: hybridMatches first denseScore notNil.
		self assert: hybridMatches first lexicalRank equals: 1.

		reranked := store hybridSearchAndRerank: 'semaphore' candidates: 3 top: 2.
		self assert: reranked size equals: 2.
		self assert: reranked first rerankAnswer notNil.
		self assert: reranked first score equals: 3.

		"Simulating image snapshot/restart closing the underlying SQLite connection: ensureOpen reopens and rehydrates :memory: transparently"
		store connection close.
		self deny: store isOpen.
		self assert: (store lexicalSearch: 'unicode61' top: 1) first key equals: 'm2'.
		self assert: store isOpen.

		"Round-trip exportBytes -> fromBytes: restores vectors, metadata, and FTS5, and survives close/restart too"
		exported := store exportBytes.
		restored := AISQLiteEmbeddingStore fromBytes: exported.
		[
			restored embeddingClient: embClient.
			self assert: restored size equals: 3.
			self assert: ((restored entryAt: 'm2') metadata at: 'id') equals: 'm2'.
			restored connection close.
			self deny: restored isOpen.
			self assert: (restored lexicalSearch: 'unicode61' top: 1) first key equals: 'm2'.
			self assert: restored isOpen.
			self assert: (restored nearestToVector: #( 0.0 0.0 1.0 0.1 ) top: 1) first key equals: 'm2' ]
			ensure: [ restored close ] ]
		ensure: [ store close ]
]

{ #category : 'tests' }
AIEmbeddingStoreTest >> testSQLiteWriteFailureRetryMetadataUpdatesAndPreFlightGuards [

	| counter embClient otherModelClient store badMeta dbCount |
	AISQLiteEmbeddingStore isAvailable ifFalse: [ ^ self skip ].
	counter := Array with: 0.
	embClient := self mockEmbeddingClientCountingInto: counter.
	store := AISQLiteEmbeddingStore memory.
	[
		store embeddingClient: embClient.

		"1. Invalid non-JSON metadata (DateAndTime) fails BEFORE HTTP and BEFORE mutating memory; retry succeeds cleanly"
		badMeta := OrderedDictionary new at: 'ts' put: DateAndTime now; yourself.
		self
			should: [
				store
					indexAll: { ('k1' -> 'Spur64 GC') }
					key: #key
					text: #value
					metadata: [ :x | badMeta ] ]
			raise: AIError.
		self assert: counter first equals: 0.
		self assert: store size equals: 0.

		store
			indexAll: { ('k1' -> 'Spur64 GC'). ('k1' -> 'Spur64 GC') }
			key: #key
			text: #value
			metadata: [ :x | OrderedDictionary new at: 'v' put: 1; yourself ].
		"Duplicate keys in one batch are embedded once, not twice"
		self assert: counter first equals: 1.
		dbCount := store connection valueOf: 'SELECT count(*) FROM ai_embeddings'.
		self assert: dbCount equals: 1.

		"2. Metadata-only update with unchanged text makes 0 HTTP calls AND persists to SQLite"
		store
			indexAll: { ('k1' -> 'Spur64 GC') }
			key: #key
			text: #value
			metadata: [ :x | OrderedDictionary new at: 'v' put: 2; yourself ].
		self assert: counter first equals: 1.
		store reloadFromDatabase.
		self assert: ((store entryAt: 'k1') metadata at: 'v') equals: 2.

		"3. Model mismatch and negative top: fail BEFORE paying for query HTTP calls"
		self should: [ store nearestTo: 'spur' top: -1 ] raise: AIValidationError.
		self assert: counter first equals: 1.

		otherModelClient := (self mockEmbeddingClientCountingInto: counter)
			                    model: 'gemini-embedding-2-preview';
			                    yourself.
		store embeddingClient: otherModelClient.
		self should: [ store nearestTo: 'spur' top: 1 ] raise: AIValidationError.
		self assert: counter first equals: 1 ]
		ensure: [ store close ]
]

{ #category : 'tests' }
AIEmbeddingStoreTest >> testSQLiteFileReopenBeforeOperationsCallerMemoryAndInPlaceMetadata [

	| counter embClient sqliteClass callerMem callerStore tempFile fileStore otherConn mutableMeta itemObj |
	AISQLiteEmbeddingStore isAvailable ifFalse: [ ^ self skip ].
	counter := Array with: 0.
	embClient := self mockEmbeddingClientCountingInto: counter.
	sqliteClass := Smalltalk globals at: #SQLite.

	"1. `on: SQLite memory` preserves entries across close + reopen"
	callerMem := sqliteClass memory.
	callerStore := AISQLiteEmbeddingStore on: callerMem.
	[
		callerStore embeddingClient: embClient.
		callerStore indexAll: { ('c1' -> 'Spur64 GC') } key: #key text: #value.
		callerMem close.
		self assert: callerStore size equals: 1.
		self assert: (callerStore lexicalSearch: 'Spur64' top: 1) first key equals: 'c1' ]
		ensure: [ callerMem close ].

	"2. File-backed store closed before indexAll / hybridSearch / nearestTo reloads disk changes, saves in-place metadata edits, and preserves live object refs"
	tempFile := FileLocator temp / ('ai-emb-test-' , UUID new asString , '.db').
	mutableMeta := OrderedDictionary new at: 'v' put: 1; yourself.
	itemObj := 'd1' -> 'Spur64 PIC layout'.
	fileStore := AISQLiteEmbeddingStore open: tempFile.
	[
		fileStore embeddingClient: embClient.
		fileStore
			indexAll: {
					itemObj.
					('d2' -> 'WebFetch semaphore') }
			key: #key
			text: #value
			metadata: [ :x | mutableMeta ].

		"Mutating mutableMeta in-place and re-indexing after closing fileStore updates both memory and SQLite, and preserves itemObj"
		fileStore close.
		mutableMeta at: 'v' put: 2.
		fileStore
			indexAll: {
					itemObj.
					('d2' -> 'WebFetch semaphore') }
			key: #key
			text: #value
			metadata: [ :x | mutableMeta ].
		self assert: ((fileStore entryAt: 'd1') metadata at: 'v') equals: 2.
		self assert: (fileStore entryAt: 'd1') object == itemObj.

		"External connection deletes d2 while fileStore is closed; hybridSearch and nearestTo see d2 gone immediately"
		fileStore close.
		otherConn := sqliteClass open: tempFile.
		[
			otherConn execute: 'DELETE FROM ai_embeddings_fts'.
			otherConn execute: 'DELETE FROM ai_embeddings WHERE doc_key = ''d2'''.
			otherConn execute: 'INSERT INTO ai_embeddings_fts(rowid, doc_key, text_content) SELECT id, doc_key, text_content FROM ai_embeddings' ]
			ensure: [ otherConn close ].
		self assert: fileStore size equals: 1.
		self assert: (fileStore hybridSearch: 'Spur64 WebFetch' top: 5) size equals: 1.
		self assert: (fileStore nearestTo: 'WebFetch' top: 5) first item == itemObj ]
		ensure: [
			fileStore close.
			tempFile ensureDelete ]
]

{ #category : 'tests' }
AIEmbeddingStoreTest >> testSQLiteReloadAtomicityCallerFromBytesReopenAndNestedMetadata [

	| counter embClient sqliteClass store bytesConn callerBytesStore nestedMeta |
	AISQLiteEmbeddingStore isAvailable ifFalse: [ ^ self skip ].
	counter := Array with: 0.
	embClient := self mockEmbeddingClientCountingInto: counter.
	sqliteClass := Smalltalk globals at: #SQLite.

	"1. Failed reloadFromDatabase leaves existing in-memory entries intact instead of wiping store"
	store := AISQLiteEmbeddingStore memory.
	[
		nestedMeta := OrderedDictionary new
			              at: 'nested' put: (OrderedDictionary new at: 'rev' put: 1; yourself);
			              yourself.
		store embeddingClient: embClient.
		store
			indexAll: { ('k1' -> 'Spur64 compactor') }
			key: #key
			text: #value
			metadata: [ :x | nestedMeta ].

		"Mutating nested dictionary in-place is detected and persisted on re-index"
		(nestedMeta at: 'nested') at: 'rev' put: 2.
		store
			indexAll: { ('k1' -> 'Spur64 compactor') }
			key: #key
			text: #value
			metadata: [ :x | nestedMeta ].
		store reloadFromDatabase.
		self assert: (((store entryAt: 'k1') metadata at: 'nested') at: 'rev') equals: 2.

		"Drop backing table to force SQLiteError during reloadFromDatabase; memory must stay populated"
		bytesConn := sqliteClass fromBytes: store exportBytes.
		store connection execute: 'DROP TABLE ai_embeddings'.
		self should: [ store reloadFromDatabase ] raise: Error.
		self assert: store size equals: 1.
		self assert: (store entryAt: 'k1') text equals: 'Spur64 compactor' ]
		ensure: [ store close ].

	"2. `AISQLiteEmbeddingStore on: (SQLite fromBytes: ...)` recovers cleanly after close"
	callerBytesStore := AISQLiteEmbeddingStore on: bytesConn.
	[
		callerBytesStore embeddingClient: embClient.
		self assert: callerBytesStore size equals: 1.
		bytesConn close.
		self assert: callerBytesStore size equals: 1.
		self assert: (callerBytesStore lexicalSearch: 'Spur64' top: 1) first key equals: 'k1' ]
		ensure: [
			callerBytesStore close.
			[ bytesConn close ] on: Error do: [ ] ]
]
