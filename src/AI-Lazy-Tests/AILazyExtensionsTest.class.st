Class {
	#name : 'AILazyExtensionsTest',
	#superclass : 'TestCase',
	#category : 'AI-Lazy-Tests',
	#package : 'AI-Lazy-Tests'
}

{ #category : 'tests' }
AILazyExtensionsTest >> testAILazyExtensionsBeginWithLazyAndOverrideNothing [

	| pkg extensions |
	pkg := 'AI-Lazy' asPackage.
	extensions := pkg extensionMethods.
	self assert: extensions notEmpty.
	extensions do: [ :method |
		| cls |
		self
			assert: (method selector beginsWith: 'lazy')
			description: method printString , ' must begin with lazy'.
		cls := method methodClass.
		cls allSuperclasses do: [ :sup |
			self
				deny: (sup includesSelector: method selector)
				description: method printString , ' overrides ' , sup name ].
		cls allSubclasses do: [ :sub |
			(sub includesSelector: method selector) ifTrue: [
				self
					assert: (sub >> method selector) package == pkg
					description: method printString , ' is overridden in ' , sub name ] ] ]
]

{ #category : 'tests' }
AILazyExtensionsTest >> testLazySelectByDecisionEvaluatesLazilyAndStopsAfterFirstBatch [

	| pulled closed cursorClass transport client seq result |
	pulled := 0.
	closed := false.
	transport := AIBlockHttpTransport returningJson:
		             '{"answers":{'
		             , '"item_1":{"type":"noul","noul":0.95,"confidence":0.95},'
		             , '"item_2":{"type":"noul","noul":0.20,"confidence":0.80},'
		             , '"item_3":{"type":"noul","noul":0.91,"confidence":0.91}'
		             , '}}'.
	client := (GeminiDecisionsClient withApiKey: 'test-key')
		          transport: transport;
		          yourself.

	"Build a real closeable cursor over 100 items so early stop verifies upstream cursor close"
	cursorClass := LazyCursor.
	seq := (LazySequence openingCursor: [
			        | baseCursor |
			        baseCursor := ((1 to: 100) lazy tap: [ :x | pulled := pulled + 1 ]) cursor.
			        PluggableMockLazyCursor
				        nextBlock: [ baseCursor next ]
				        closeBlock: [
					        closed := true.
					        baseCursor close ] ])
		       lazySelectByDecision: 'Keep?'
		       threshold: 0.85
		       batchSize: 3
		       client: client
		       using: #printString.
	cursorClass yourself.

	"Constructing the recipe pulls 0 elements, opens nothing, and sends 0 HTTP requests."
	self assert: pulled equals: 0.
	self assert: transport recordedRequests isEmpty.
	self deny: closed.

	"Asking for first: 2 pulls ONLY the first batch of 3 items, issues ONLY 1 HTTP call, and closes upstream cursor!"
	result := seq first: 2.
	self assert: result asArray equals: #( 1 3 ).
	self assert: pulled equals: 3.
	self assert: transport recordedRequests size equals: 1.
	self assert: closed
]
