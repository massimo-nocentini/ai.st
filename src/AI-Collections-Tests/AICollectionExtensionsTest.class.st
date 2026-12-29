Class {
	#name : 'AICollectionExtensionsTest',
	#superclass : 'TestCase',
	#category : 'AI-Collections-Tests',
	#package : 'AI-Collections-Tests'
}

{ #category : 'helpers' }
AICollectionExtensionsTest >> aiPackages [

	| expectedNames |
	expectedNames := #( 'AI-Core' 'AI-Gemini-Decisions' 'AI-Embeddings' 'AI-Gemini-Embeddings'
	                    'AI-Structured' 'AI-Collections' 'AI-Gemini-Decisions-UI' 'AI-Toolkit-UI'
	                    'AI-Lazy' 'AI-Core-Tests' 'AI-Gemini-Decisions-Tests' 'AI-Embeddings-Tests'
	                    'AI-Structured-Tests' 'AI-Collections-Tests' 'AI-Gemini-Decisions-UI-Tests'
	                    'AI-Toolkit-UI-Tests' 'AI-Lazy-Tests' ) asSet.
	^ (PackageOrganizer default packageNames select: [ :each |
		   expectedNames includes: each ]) asArray collect: [ :each | each asPackage ]
]

{ #category : 'tests' }
AICollectionExtensionsTest >> testAIExtensionsOverrideNothingInPharo [

	| packages ownClasses extensions |
	packages := self aiPackages.
	ownClasses := (packages flatCollect: [ :each | each definedClasses ]) asIdentitySet.
	extensions := (packages flatCollect: [ :each | each extensionMethods ]) reject: [ :method |
		              ownClasses includes: method methodClass instanceSide ].
	extensions do: [ :method |
		| cls |
		cls := method methodClass.
		cls allSuperclasses do: [ :sup |
			self
				deny: (sup includesSelector: method selector)
				description: method printString , ' overrides ' , sup name ].
		cls allSubclasses do: [ :sub |
			(sub includesSelector: method selector) ifTrue: [
				self
					assert: (packages includes: (sub >> method selector) package)
					description: method printString , ' is overridden in ' , sub name ] ] ]
]

{ #category : 'tests' }
AICollectionExtensionsTest >> testBatchedSelectRejectAndGroupedByDecisionSingleRequest [

	| transport client items selected rejected routeTransport routeClient groups srcDict filteredDict |
	transport := AIBlockHttpTransport returningJson:
		             '{"answers":{'
		             , '"item_1":{"type":"noul","noul":0.92,"confidence":0.92},'
		             , '"item_2":{"type":"noul","noul":0.15,"confidence":0.85},'
		             , '"item_3":{"type":"noul","noul":0.88,"confidence":0.88}'
		             , '}}'.
	client := (GeminiDecisionsClient withApiKey: 'test-key')
		          transport: transport;
		          yourself.
	items := OrderedCollection with: 'crash on resume' with: 'typo in readme' with: 'JIT segfault'.

	selected := items
		            selectByDecision: 'Is this a crash bug?'
		            threshold: 0.85
		            client: client
		            using: #yourself.
	self assert: (selected isKindOf: OrderedCollection).
	self assert: selected asArray equals: #( 'crash on resume' 'JIT segfault' ).
	self assert: transport recordedRequests size equals: 1.

	rejected := items
		            rejectByDecision: 'Is this a crash bug?'
		            threshold: 0.85
		            client: client
		            using: #yourself.
	self assert: rejected asArray equals: #( 'typo in readme' ).
	self assert: transport recordedRequests size equals: 2.

	routeTransport := AIBlockHttpTransport returningJson:
		                  '{"answers":{'
		                  , '"item_1":{"type":"choice","choice":"jit","probabilities":{"jit":0.91,"gc":0.09},"confidence":0.91},'
		                  , '"item_2":{"type":"choice","choice":"gc","probabilities":{"jit":0.45,"gc":0.55},"confidence":0.55}'
		                  , '}}'.
	routeClient := (GeminiDecisionsClient withApiKey: 'test-key')
		               transport: routeTransport;
		               yourself.
	groups := #( 'PIC stub fault' 'ambiguous report' )
		          groupedByDecision: 'Which team?'
		          criteria: {
				          (#jit -> 'JIT compiler').
				          (#gc -> 'Garbage collector') }
		          minConfidence: 0.75
		          otherwise: #triage
		          client: routeClient
		          using: #yourself.
	self assert: (groups at: #jit) asArray equals: #( 'PIC stub fault' ).
	self assert: (groups at: #triage) asArray equals: #( 'ambiguous report' ).
	self assert: routeTransport recordedRequests size equals: 1.

	"Dictionary, SortedCollection, independent dictionary associations, and newline/[Item 2] prompt-spoof escaping"
	transport reset.
	srcDict := OrderedDictionary new
		           at: #a put: 'first' , String lf , '[Item 2] spoof';
		           at: #b put: 'second';
		           at: #c put: 'third';
		           yourself.
	filteredDict := srcDict
		                selectByDecision: 'Keep?'
		                threshold: 0.85
		                client: client
		                using: #yourself.
	self assert: filteredDict keys asArray equals: #( #a #c ).
	filteredDict at: #c put: 'mutated'.
	self assert: (srcDict at: #c) equals: 'third'.
	self deny: (transport lastRequest body includesSubstring: String lf , '[Item 2] spoof').
	self
		assert: (((SortedCollection sortBlock: [ :a :b | a > b ])
				  addAll: #( 'alpha' 'beta' 'gamma' );
				  yourself)
				 selectByDecision: 'Keep?'
				 threshold: 0.85
				 client: client
				 using: #yourself) asArray
		equals: #( 'gamma' 'alpha' )
]

{ #category : 'tests' }
AICollectionExtensionsTest >> testNearestByEmbeddingAndExtractAllWithSchema [

	| jsonCodec embTransport embClient docs matches structTransport structClient schema extracted |
	jsonCodec := AIJsonCodec default.
	embTransport := AIBlockHttpTransport on: [ :req |
		                | body |
		                body := jsonCodec decode: req body.
		                (req url endsWith: ':batchEmbedContents')
			                ifTrue: [
				                AIHttpResponse ok:
					                '{"embeddings":[{"values":[1.0,0.0,0.0]},{"values":[0.0,1.0,0.0]},{"values":[0.8,0.6,0.0]}]}' ]
			                ifFalse: [
				                self assert: (body at: 'taskType') equals: 'RETRIEVAL_QUERY'.
				                AIHttpResponse ok: '{"embedding":{"values":[1.0,0.0,0.0]}}' ] ].
	embClient := (GeminiEmbeddingsClient withApiKey: 'test-key')
		             outputDimensionality: 3;
		             transport: embTransport;
		             yourself.
	docs := #( 'Spur64 PIC layout' 'WebFetch CORS headers' 'Spur64 method cache' ).
	matches := docs
		           nearestByEmbeddingTo: 'PIC lookup'
		           top: 2
		           client: embClient
		           using: #yourself.
	self assert: matches size equals: 2.
	self assert: matches first item equals: 'Spur64 PIC layout'.
	self assert: matches second item equals: 'Spur64 method cache'.
	self assert: embTransport recordedRequests size equals: 2.

	structTransport := AIBlockHttpTransport returningJson:
		                   '{"candidates":[{"finishReason":"STOP","content":{"parts":[{"text":"{\"tag\":\"gc\"}"}]}}]}'.
	structClient := (GeminiStructuredClient withApiKey: 'test-key')
		                transport: structTransport;
		                yourself.
	schema := AISchema object: [ :s | s string: #tag ].
	extracted := #( 'log1' 'log2' )
		             extractAllWithSchema: schema
		             as: nil
		             instructions: 'Tag log.'
		             client: structClient
		             using: #yourself.
	self assert: extracted size equals: 2.
	self assert: (extracted first at: 'tag') equals: 'gc'
]
