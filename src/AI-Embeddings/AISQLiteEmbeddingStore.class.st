"
I am a persistent local vector + full-text hybrid search store backed by `sqlite.st` (`SQLitePlugin`) and `AIVectorMath` (`FloatArrayPlugin` `dot:` + `MatrixVM` SIMD `primitiveGemmF32`).

Atomicity & Snapshot Invariants:
- All database writes (`persistAndInstallEntries:`, `persistAndApplyMetadataUpdates:`, `removeKey:ifAbsent:`) validate, serialize, and commit in SQLite FIRST before mutating in-memory `entries` and `slab`, so a failed SQLite write or invalid metadata never leaves memory ahead of SQLite.
- For caller-owned connections (`AISQLiteEmbeddingStore on: db`) where an outer transaction rolls back externally, call `reloadFromDatabase` to resynchronize memory with SQLite.
- Across image snapshots/restarts: file-backed stores (`open:`) call `db reopen` without refilling deleted rows, while ephemeral stores (`memory` and `fromBytes:`) open a fresh `:memory:` connection and rehydrate it from the surviving in-memory slab and entries.
"
Class {
	#name : 'AISQLiteEmbeddingStore',
	#superclass : 'AIMemoryEmbeddingStore',
	#instVars : [
		'db',
		'ownsConnection',
		'isEphemeralDatabase',
		'jsonCodec'
	],
	#category : 'AI-Embeddings-Store',
	#package : 'AI-Embeddings',
	#tag : 'Store'
}

{ #category : 'instance creation' }
AISQLiteEmbeddingStore class >> fromBytes: aDatabaseByteArray [
	"Note: `SQLite fromBytes:` deletes its temporary backing file on close/snapshot; mark ephemeral so `ensureOpen` after a close or image restart opens a fresh in-memory SQLite connection and refills it from the surviving entries."

	| conn |
	conn := self sqliteClass fromBytes: aDatabaseByteArray.
	^ self
		  on: conn
		  ownsConnection: true
		  ephemeral: true
]

{ #category : 'testing' }
AISQLiteEmbeddingStore class >> isAvailable [

	| sqliteClass |
	sqliteClass := Smalltalk globals at: #SQLite ifAbsent: [ ^ false ].
	^ [
		  | probe |
		  probe := sqliteClass memory.
		  [ probe isOpen ] ensure: [ probe close ] ]
		  on: Error
		  do: [ false ]
]

{ #category : 'instance creation' }
AISQLiteEmbeddingStore class >> memory [

	^ self
		  on: self sqliteClass memory
		  ownsConnection: true
		  ephemeral: true
]

{ #category : 'instance creation' }
AISQLiteEmbeddingStore class >> on: aSQLiteConnection [

	^ self
		  on: aSQLiteConnection
		  ownsConnection: false
		  ephemeral: false
]

{ #category : 'instance creation' }
AISQLiteEmbeddingStore class >> on: aSQLiteConnection ownsConnection: aBoolean [

	^ self
		  on: aSQLiteConnection
		  ownsConnection: aBoolean
		  ephemeral: false
]

{ #category : 'instance creation' }
AISQLiteEmbeddingStore class >> on: aSQLiteConnection ownsConnection: aBoolean ephemeral: ephemeralBoolean [

	^ self new
		  initializeWithConnection: aSQLiteConnection
		  ownsConnection: aBoolean
		  ephemeral: ephemeralBoolean;
		  yourself
]

{ #category : 'instance creation' }
AISQLiteEmbeddingStore class >> open: aPathOrFileReference [

	^ self
		  on: (self sqliteClass open: aPathOrFileReference)
		  ownsConnection: true
		  ephemeral: false
]

{ #category : 'querying' }
AISQLiteEmbeddingStore class >> sanitizeFts5Query: aQueryString [
	"Extract alphanumeric/underscore tokens and quote each one joined by OR so arbitrary code snippets or natural-language punctuation never trigger SQLite FTS5 syntax errors."

	| tokens current |
	(aQueryString isNil or: [ aQueryString isEmpty ]) ifTrue: [ ^ '' ].
	tokens := OrderedCollection new.
	current := WriteStream on: String new.
	aQueryString asString do: [ :ch |
		(ch isAlphaNumeric or: [ ch = $_ ])
			ifTrue: [ current nextPut: ch ]
			ifFalse: [
				current position > 0 ifTrue: [
					tokens add: current contents.
					current := WriteStream on: String new ] ] ].
	current position > 0 ifTrue: [ tokens add: current contents ].
	tokens isEmpty ifTrue: [ ^ '' ].
	^ ' OR ' join: (tokens collect: [ :tok | '"' , tok , '"' ])
]

{ #category : 'private' }
AISQLiteEmbeddingStore class >> sqliteClass [

	^ Smalltalk globals at: #SQLite ifAbsent: [
		  AIConfigurationError signal: 'SQLite (sqlite.st) is not loaded in this image.' ]
]

{ #category : 'removing' }
AISQLiteEmbeddingStore >> clear [

	self ensureOpen.
	db immediateTransaction: [
		db execute: 'DELETE FROM ai_embeddings_fts'.
		db execute: 'DELETE FROM ai_embeddings' ].
	super clear
]

{ #category : 'lifecycle' }
AISQLiteEmbeddingStore >> close [

	(ownsConnection == true and: [ db notNil and: [ db isOpen ] ]) ifTrue: [
		db close ]
]

{ #category : 'accessing' }
AISQLiteEmbeddingStore >> connection [

	^ db
]

{ #category : 'lifecycle' }
AISQLiteEmbeddingStore >> detectIsInMemoryConnection: aSQLiteConnection [

	| dbFile isDeleteOnClose |
	isDeleteOnClose := [ (aSQLiteConnection instVarNamed: 'deleteOnClose') notNil ]
		                   on: Error
		                   do: [ false ].
	isDeleteOnClose ifTrue: [ ^ true ].
	dbFile := [
		          aSQLiteConnection valueOf:
			          'SELECT file FROM pragma_database_list WHERE name = ''main''' ]
		          on: Error
		          do: [ nil ].
	^ dbFile isNil or: [ dbFile asString isEmpty ]
]

{ #category : 'lifecycle' }
AISQLiteEmbeddingStore >> ensureOpen [
	"Recover cleanly after an image snapshot/restart or closed connection:
	- Ephemeral / in-memory stores (`memory`, `fromBytes:`, `on: SQLite memory`, and `on: (SQLite fromBytes: ...)`) reopen (or allocate a fresh `:memory:` connection when `fromBytes:` deleted its temp file) and refill from the surviving in-memory entries.
	- Persistent file stores (`open:`, `on: fileDb`) reopen the file connection and reload from disk (preserving live `object` pointers for unchanged hashes without resurrecting externally deleted rows)."

	| snapshotEntries preparedRows reopened |
	(db notNil and: [ db isOpen ]) ifTrue: [ ^ self ].
	db ifNil: [ AIConfigurationError signal: 'AISQLiteEmbeddingStore has no SQLite connection.' ].
	isEphemeralDatabase == true
		ifTrue: [
			snapshotEntries := entries asArray.
			reopened := false.
			ownsConnection == true ifFalse: [
				reopened := [
					            db reopen.
					            db isOpen ]
					            on: Error
					            do: [ false ] ].
			reopened ifFalse: [
				db := self class sqliteClass memory.
				ownsConnection := true ].
			self ensureSchema.
			snapshotEntries notEmpty ifTrue: [
				preparedRows := self prepareDatabaseRowsForEntries: snapshotEntries.
				self writePreparedRowsToDatabase: preparedRows ] ]
		ifFalse: [
			[
				db reopen.
				self ensureSchema.
				self reloadFromDatabase ]
				on: Error
				do: [ :reopenErr |
					(reopenErr messageText notNil and: [
						 reopenErr messageText asString includesSubstring: 'fromBytes:' ])
						ifFalse: [ reopenErr pass ].
					snapshotEntries := entries asArray.
					db := self class sqliteClass memory.
					ownsConnection := true.
					isEphemeralDatabase := true.
					self ensureSchema.
					snapshotEntries notEmpty ifTrue: [
						preparedRows := self prepareDatabaseRowsForEntries: snapshotEntries.
						self writePreparedRowsToDatabase: preparedRows ] ] ]
]

{ #category : 'private' }
AISQLiteEmbeddingStore >> ensureReady [

	self ensureOpen
]

{ #category : 'private' }
AISQLiteEmbeddingStore >> ensureSchema [

	db execute: 'CREATE TABLE IF NOT EXISTS ai_embeddings (
		id INTEGER PRIMARY KEY,
		doc_key TEXT NOT NULL UNIQUE,
		model TEXT NOT NULL,
		dim INTEGER NOT NULL,
		content_sha256 BLOB NOT NULL,
		text_content TEXT NOT NULL,
		metadata_json TEXT,
		vector_f32 BLOB NOT NULL
	)'.
	db execute: 'CREATE VIRTUAL TABLE IF NOT EXISTS ai_embeddings_fts USING fts5(
		doc_key UNINDEXED,
		text_content,
		tokenize=''unicode61''
	)'
]

{ #category : 'persistence' }
AISQLiteEmbeddingStore >> exportBytes [

	self ensureOpen.
	^ db exportBytes
]

{ #category : 'searching' }
AISQLiteEmbeddingStore >> hybridSearch: aQueryString top: kInteger [

	^ self hybridSearch: aQueryString top: kInteger rrfK: 60
]

{ #category : 'searching' }
AISQLiteEmbeddingStore >> hybridSearch: aQueryString top: kInteger rrfK: rrfConstant [
	"Fuse SIMD dense cosine similarity ranks with SQLite FTS5 BM25 lexical ranks via Reciprocal Rank Fusion (RRF)."

	| poolSize denseMatches lexicalMatches denseByKey lexRankByKey allKeys fused limit |
	(kInteger isInteger and: [ kInteger >= 0 ]) ifFalse: [
		AIValidationError signal: 'Top-K parameter must be a non-negative Integer.' ].
	self ensureOpen.
	(self isEmpty or: [ kInteger = 0 ]) ifTrue: [ ^ #(  ) ].
	poolSize := (kInteger * 3) max: 50.
	denseMatches := self nearestTo: aQueryString top: poolSize.
	lexicalMatches := self lexicalSearch: aQueryString top: poolSize.
	denseByKey := Dictionary new.
	denseMatches do: [ :m | denseByKey at: m key put: m ].
	lexRankByKey := Dictionary new.
	lexicalMatches do: [ :m | lexRankByKey at: m key put: m rank ].
	allKeys := OrderedCollection new.
	denseMatches do: [ :m | allKeys add: m key ].
	lexicalMatches do: [ :m |
		(denseByKey includesKey: m key) ifFalse: [ allKeys add: m key ] ].
	fused := allKeys collect: [ :k |
		         | dm lRank rrfScore entry |
		         dm := denseByKey at: k ifAbsent: [ nil ].
		         lRank := lexRankByKey at: k ifAbsent: [ nil ].
		         rrfScore := 0.0.
		         dm ifNotNil: [ rrfScore := rrfScore + (1.0 / (rrfConstant + dm rank)) ].
		         lRank ifNotNil: [ rrfScore := rrfScore + (1.0 / (rrfConstant + lRank)) ].
		         entry := self entryAt: k.
		         (AIEmbeddingMatch entry: entry score: rrfScore rank: 0)
			         denseScore: (dm ifNotNil: [ dm denseScore ]);
			         lexicalRank: lRank;
			         yourself ].
	fused := fused asArray.
	fused sort: [ :a :b |
		a score = b score
			ifTrue: [
				| da dbScore |
				da := a denseScore ifNil: [ -2.0 ].
				dbScore := b denseScore ifNil: [ -2.0 ].
				da = dbScore
					ifTrue: [ a key < b key ]
					ifFalse: [ da > dbScore ] ]
			ifFalse: [ a score > b score ] ].
	limit := kInteger min: fused size.
	^ (1 to: limit) collect: [ :idx |
		  (fused at: idx)
			  rank: idx;
			  yourself ]
]

{ #category : 'searching' }
AISQLiteEmbeddingStore >> hybridSearchAndRerank: aQueryString candidates: candidateCount top: kInteger [

	| candidates ranked limit |
	(kInteger isInteger and: [ kInteger >= 0 ]) ifFalse: [
		AIValidationError signal: 'Top-K parameter must be a non-negative Integer.' ].
	(candidateCount isInteger and: [ candidateCount >= 0 ]) ifFalse: [
		AIValidationError signal: 'candidateCount must be a non-negative Integer.' ].
	kInteger = 0 ifTrue: [ ^ #(  ) ].
	candidates := self hybridSearch: aQueryString top: (candidateCount max: kInteger).
	candidates isEmpty ifTrue: [ ^ #(  ) ].
	ranked := self reranker
		          rank: candidates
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

{ #category : 'initialization' }
AISQLiteEmbeddingStore >> initializeWithConnection: aSQLiteConnection ownsConnection: aBoolean ephemeral: ephemeralBoolean [

	db := aSQLiteConnection.
	ownsConnection := aBoolean == true.
	isEphemeralDatabase := ephemeralBoolean == true or: [
		                       self detectIsInMemoryConnection: aSQLiteConnection ].
	jsonCodec := AIJsonCodec default.
	self ensureSchema.
	self reloadFromDatabase
]

{ #category : 'testing' }
AISQLiteEmbeddingStore >> isOpen [

	^ db notNil and: [ db isOpen ]
]

{ #category : 'accessing' }
AISQLiteEmbeddingStore >> jsonCodec [

	^ jsonCodec ifNil: [ jsonCodec := AIJsonCodec default ]
]

{ #category : 'accessing' }
AISQLiteEmbeddingStore >> jsonCodec: anAIJsonCodec [

	jsonCodec := anAIJsonCodec
]

{ #category : 'searching' }
AISQLiteEmbeddingStore >> lexicalSearch: aQueryString top: kInteger [
	"Run an FTS5 BM25 lexical search over indexed texts (lower bm25() in SQLite means more relevant; converted to positive `-bm25`)."

	| ftsQuery results rankCounter |
	(kInteger isInteger and: [ kInteger >= 0 ]) ifFalse: [
		AIValidationError signal: 'Top-K parameter must be a non-negative Integer.' ].
	self ensureOpen.
	(self isEmpty or: [ kInteger = 0 ]) ifTrue: [ ^ #(  ) ].
	ftsQuery := self class sanitizeFts5Query: aQueryString.
	ftsQuery isEmpty ifTrue: [ ^ #(  ) ].
	results := OrderedCollection new.
	rankCounter := 0.
	db
		query: 'SELECT doc_key, bm25(ai_embeddings_fts) AS bm25_raw
			FROM ai_embeddings_fts
			WHERE ai_embeddings_fts MATCH ?
			ORDER BY bm25_raw ASC, doc_key ASC
			LIMIT ?'
		with: { ftsQuery. kInteger }
		do: [ :row |
			| key rawBm25 entry |
			key := row at: 1.
			rawBm25 := (row at: 2) asFloat.
			entry := self entryAt: key ifAbsent: [ nil ].
			entry ifNotNil: [
				rankCounter := rankCounter + 1.
				results add: ((AIEmbeddingMatch
						  entry: entry
						  score: rawBm25 negated
						  rank: rankCounter)
						 denseScore: nil;
						 lexicalRank: rankCounter;
						 yourself) ] ].
	^ results asArray
]

{ #category : 'private' }
AISQLiteEmbeddingStore >> persistAndApplyMetadataUpdates: associationsOfExistingToSpec [
	"Encode and commit metadata updates in SQLite FIRST before mutating in-memory entries."

	| encodedUpdates |
	self ensureOpen.
	encodedUpdates := associationsOfExistingToSpec collect: [ :assoc |
		                  | meta metaJson |
		                  meta := assoc value at: #metadata.
		                  metaJson := (meta isNil or: [ meta isEmpty ])
			                              ifTrue: [ nil ]
			                              ifFalse: [ self jsonCodec encode: meta ].
		                  { assoc. metaJson } ].
	db immediateTransaction: [
		encodedUpdates do: [ :pair |
			db
				execute: 'UPDATE ai_embeddings SET metadata_json = ? WHERE doc_key = ?'
				with: { pair second. pair first key key } ] ].
	super persistAndApplyMetadataUpdates: associationsOfExistingToSpec
]

{ #category : 'private' }
AISQLiteEmbeddingStore >> persistAndInstallEntries: anEntryCollection [
	"Validate and encode all vectors + metadata FIRST, commit to SQLite inside immediateTransaction:, and ONLY after SQLite succeeds install into in-memory slab & entries."

	| preparedRows |
	self ensureOpen.
	preparedRows := self prepareDatabaseRowsForEntries: anEntryCollection.
	self writePreparedRowsToDatabase: preparedRows.
	preparedRows do: [ :rowSpec | self addOrUpdateEntry: (rowSpec at: #entry) ]
]

{ #category : 'private' }
AISQLiteEmbeddingStore >> prepareDatabaseRowsForEntries: anEntryCollection [

	| batchDim batchModel |
	batchDim := dimension.
	batchModel := modelName.
	^ anEntryCollection collect: [ :entry |
		  | normVec entryModel metaJson vecBytes |
		  self validateEntryBeforeInstall: entry againstDimension: batchDim model: batchModel.
		  normVec := AIVectorMath normalizedCopyOf: entry vector.
		  entryModel := (entry model ifNil: [ 'manual' ]) asString.
		  batchDim ifNil: [
			  batchDim := normVec size.
			  batchModel := entryModel ].
		  metaJson := entry metadata isEmpty
			              ifTrue: [ nil ]
			              ifFalse: [ self jsonCodec encode: entry metadata ].
		  vecBytes := AIVectorMath float32ArrayToLittleEndianBytes: normVec.
		  entry
			  model: entryModel;
			  vector: normVec.
		  OrderedDictionary new
			  at: #entry put: entry;
			  at: #normVec put: normVec;
			  at: #vecBytes put: vecBytes;
			  at: #metaJson put: metaJson;
			  yourself ]
]

{ #category : 'persistence' }
AISQLiteEmbeddingStore >> reloadFromDatabase [
	"Resynchronize in-memory entries and SIMD slab directly from `ai_embeddings`, preserving in-memory `object` references for entries whose key, model, and contentHash remain identical.
	Query and decode all rows into a temporary list FIRST so a SQLiteError leaves existing in-memory state intact."

	| priorObjects loadedEntries |
	self ensureOpen.
	priorObjects := Dictionary new.
	entries do: [ :e |
		e object ifNotNil: [
			priorObjects at: e key put: { e model. e contentHash. e object } ] ].
	loadedEntries := OrderedCollection new.
	db
		query: 'SELECT doc_key, model, content_sha256, text_content, metadata_json, vector_f32
			FROM ai_embeddings ORDER BY id ASC'
		do: [ :row |
			| key mod hash metaJson meta vec prior entry |
			key := row at: 1.
			mod := row at: 2.
			hash := row at: 3.
			metaJson := row at: 5.
			meta := (metaJson isNil or: [ metaJson isEmpty ])
				        ifTrue: [ OrderedDictionary new ]
				        ifFalse: [
					        [ self jsonCodec decode: metaJson ]
						        on: Error
						        do: [ OrderedDictionary new ] ].
			vec := AIVectorMath float32ArrayFromLittleEndianBytes: (row at: 6).
			prior := priorObjects at: key ifAbsent: [ nil ].
			entry := AIEmbeddingEntry new
				         key: key;
				         model: mod;
				         contentHash: hash;
				         text: (row at: 4);
				         metadata: meta;
				         vector: vec;
				         yourself.
			(prior notNil and: [ prior first = mod and: [ prior second = hash ] ]) ifTrue: [
				entry object: prior third ].
			loadedEntries add: entry ].
	super clear.
	loadedEntries do: [ :entry | self addOrUpdateEntry: entry ]
]

{ #category : 'removing' }
AISQLiteEmbeddingStore >> removeKey: aKeyString ifAbsent: aBlock [
	"Reopen if needed and delete from SQLite FIRST before mutating in-memory entries/slab."

	| key existingId |
	self ensureOpen.
	key := aKeyString asString.
	(self includesKey: key) ifFalse: [ ^ aBlock value ].
	db immediateTransaction: [
		existingId := db
			              valueOf: 'SELECT id FROM ai_embeddings WHERE doc_key = ?'
			              with: { key }.
		existingId ifNotNil: [
			db execute: 'DELETE FROM ai_embeddings_fts WHERE rowid = ?' with: { existingId }.
			db execute: 'DELETE FROM ai_embeddings WHERE id = ?' with: { existingId } ] ].
	^ self removeFromMemoryKey: key ifAbsent: aBlock
]

{ #category : 'persistence' }
AISQLiteEmbeddingStore >> serialize [

	self ensureOpen.
	^ db serialize
]

{ #category : 'validation' }
AISQLiteEmbeddingStore >> validateMetadataSerializable: aMetadataDictionary [

	aMetadataDictionary ifNil: [ ^ self ].
	aMetadataDictionary isDictionary ifFalse: [
		AIValidationError signal: 'Embedding metadata must be a Dictionary.' ].
	aMetadataDictionary isEmpty ifTrue: [ ^ self ].
	self jsonCodec encode: aMetadataDictionary
]

{ #category : 'private' }
AISQLiteEmbeddingStore >> writePreparedRowsToDatabase: preparedRows [

	db immediateTransaction: [
		preparedRows do: [ :rowSpec |
			| entry normVec vecBytes metaJson existingId rowId |
			entry := rowSpec at: #entry.
			normVec := rowSpec at: #normVec.
			vecBytes := rowSpec at: #vecBytes.
			metaJson := rowSpec at: #metaJson.
			existingId := db
				              valueOf: 'SELECT id FROM ai_embeddings WHERE doc_key = ?'
				              with: { entry key }.
			existingId
				ifNotNil: [
					db
						execute: 'UPDATE ai_embeddings
							SET model = ?, dim = ?, content_sha256 = ?, text_content = ?, metadata_json = ?, vector_f32 = ?
							WHERE id = ?'
						with: {
								entry model.
								normVec size.
								entry contentHash.
								entry text.
								metaJson.
								vecBytes.
								existingId }.
					db
						execute: 'DELETE FROM ai_embeddings_fts WHERE rowid = ?'
						with: { existingId }.
					db
						execute: 'INSERT INTO ai_embeddings_fts(rowid, doc_key, text_content) VALUES (?, ?, ?)'
						with: { existingId. entry key. entry text } ]
				ifNil: [
					rowId := db
						         insert: 'INSERT INTO ai_embeddings(doc_key, model, dim, content_sha256, text_content, metadata_json, vector_f32)
							VALUES (?, ?, ?, ?, ?, ?, ?)'
						         with: {
								         entry key.
								         entry model.
								         normVec size.
								         entry contentHash.
								         entry text.
								         metaJson.
								         vecBytes }.
					db
						execute: 'INSERT INTO ai_embeddings_fts(rowid, doc_key, text_content) VALUES (?, ?, ?)'
						with: { rowId. entry key. entry text } ] ] ]
]
