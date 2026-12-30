Class {
	#name : 'GeminiChatCodecAndSessionTest',
	#superclass : 'TestCase',
	#category : 'AI-Gemini-Chat-Tests',
	#package : 'AI-Gemini-Chat-Tests'
}

{ #category : 'helpers' }
GeminiChatCodecAndSessionTest >> availableJsonCodecs [

	| codecs |
	codecs := OrderedCollection with: AIStonJsonCodec new.
	AISimdJsonCodec isAvailable ifTrue: [ codecs add: AISimdJsonCodec new ].
	^ codecs asArray
]

{ #category : 'helpers' }
GeminiChatCodecAndSessionTest >> candidateJsonWithParts: partsArray finishReason: reasonString finishMessage: msgOrNil codec: jsonCodec [

	| candidate root |
	candidate := OrderedDictionary new.
	partsArray ifNotNil: [
		candidate
			at: 'content'
			put: (OrderedDictionary new
					 at: 'role' put: 'model';
					 at: 'parts' put: partsArray;
					 yourself) ].
	reasonString ifNotNil: [ candidate at: 'finishReason' put: reasonString ].
	msgOrNil ifNotNil: [ candidate at: 'finishMessage' put: msgOrNil ].
	root := OrderedDictionary new
		        at: 'candidates' put: { candidate };
		        at: 'usageMetadata'
		        put: (OrderedDictionary new
				         at: 'promptTokenCount' put: 12;
				         at: 'candidatesTokenCount' put: 8;
				         at: 'thoughtsTokenCount' put: 5;
				         at: 'totalTokenCount' put: 25;
				         yourself);
		        yourself.
	^ jsonCodec encode: (AIJsonValueSanitizer sanitizeForJsonEncoding: root)
]

{ #category : 'helpers' }
GeminiChatCodecAndSessionTest >> newClientWithCodec: jsonCodec handler: requestBlock [

	^ GeminiChatClient new
		  apiKeyResolver: [ 'ephemeral-test-key' ];
		  jsonCodec: jsonCodec;
		  transport: (AIBlockHttpTransport on: requestBlock);
		  yourself
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testCancellationDuringMultiCallBatchPreservesCompletedMarksInFlightAndUnstarted [

	| startedSem call1Ran call3Ran client session worker |
	startedSem := Semaphore new.
	call1Ran := false.
	call3Ran := false.
	client := self
		          newClientWithCodec: AIStonJsonCodec new
		          handler: [ :req |
			          self
				          candidateJsonWithParts: {
						          (OrderedDictionary new
							           at: 'functionCall'
							           put: (OrderedDictionary new
									            at: 'id' put: 'c1';
									            at: 'name' put: 'step_one';
									            at: 'args' put: OrderedDictionary new;
									            yourself);
							           at: 'thoughtSignature' put: 'sig_batch';
							           yourself).
						          (OrderedDictionary new
							           at: 'functionCall'
							           put: (OrderedDictionary new
									            at: 'id' put: 'c2';
									            at: 'name' put: 'step_two_inflight';
									            at: 'args' put: OrderedDictionary new;
									            yourself);
							           yourself).
						          (OrderedDictionary new
							           at: 'functionCall'
							           put: (OrderedDictionary new
									            at: 'id' put: 'c3';
									            at: 'name' put: 'step_three_unstarted';
									            at: 'args' put: OrderedDictionary new;
									            yourself);
							           yourself) }
				          finishReason: 'STOP'
				          finishMessage: nil
				          codec: AIStonJsonCodec new ].
	session := client newSession.
	session allowAllTools: true.
	session tools
		addToolNamed: 'step_one'
		description: 'Fast step 1'
		schema: nil
		handler: [ :args |
			call1Ran := true.
			'step-1-ok' ];
		addToolNamed: 'step_two_inflight'
		description: 'Blocks until cancelled'
		schema: nil
		handler: [ :args |
			startedSem signal.
			Semaphore new wait ];
		addToolNamed: 'step_three_unstarted'
		description: 'Must never run'
		schema: nil
		handler: [ :args |
			call3Ran := true.
			'step-3' ].

	worker := [ session sendTurn: 'Run 3-step batch' ]
		          forkAt: Processor userSchedulingPriority.
	self deny: (startedSem waitTimeoutMilliseconds: 2000).
	session cancel.
	(Delay forMilliseconds: 40) wait.

	self assert: call1Ran.
	self deny: call3Ran.
	self deny: session isBusy.

	"H3: History must contain [user, model(3 calls), user(3 functionResponses)] in exact batch order."
	self assert: session history size equals: 3.
	self assert: session history second toolCalls size equals: 3.
	self assert: session history third isToolResponseMessage.
	self assert: session history third toolResults size equals: 3.
	self
		assert: (session history third toolResults first output at: 'result')
		equals: 'step-1-ok'.
	self deny: session history third toolResults first wasCancelled.
	self assert: session history third toolResults second wasCancelled.
	self assert: session history third toolResults second wasInFlightWhenCancelled.
	self
		assert: ((session history third toolResults second output at: 'error')
				 includesSubstring: 'outcome unknown').
	self assert: session history third toolResults third wasCancelled.
	self deny: session history third toolResults third wasInFlightWhenCancelled.
	self
		assert: ((session history third toolResults third output at: 'error')
				 includesSubstring: 'did not run')
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testConcurrentAndReentrantSendTurnSignalsAISessionBusyErrorImmediately [

	| startedSem finishSem client session concurrentError elapsedMs |
	"1. Re-entrant send: from inside a tool handler on the SAME process propagates AISessionBusyError immediately without deadlocking."
	client := self
		          newClientWithCodec: AIStonJsonCodec new
		          handler: [ :req |
			          self
				          candidateJsonWithParts: { (OrderedDictionary new
						           at: 'functionCall'
						           put: (OrderedDictionary new
								            at: 'name' put: 'reentrant_tool';
								            at: 'args' put: OrderedDictionary new;
								            yourself);
						           yourself) }
				          finishReason: 'STOP'
				          finishMessage: nil
				          codec: AIStonJsonCodec new ].
	session := client newSession.
	session tools
		addReadOnlyToolNamed: 'reentrant_tool'
		description: 'Attempts re-entrant send'
		schema: nil
		handler: [ :args | session send: 'nested call' ].
	self
		should: [ session sendTurn: 'outer call' ]
		raise: AISessionBusyError.
	self deny: session isBusy.

	"2. Concurrent sendTurn: from a second Smalltalk process while first turn is blocked."
	startedSem := Semaphore new.
	finishSem := Semaphore new.
	client := self
		          newClientWithCodec: AIStonJsonCodec new
		          handler: [ :req |
			          startedSem signal.
			          finishSem wait.
			          self
				          candidateJsonWithParts:
				          { (OrderedDictionary new at: 'text' put: 'ok'; yourself) }
				          finishReason: 'STOP'
				          finishMessage: nil
				          codec: AIStonJsonCodec new ].
	session := client newSession.
	[ session sendTurn: 'first' ] forkAt: Processor userSchedulingPriority.
	self deny: (startedSem waitTimeoutMilliseconds: 2000).
	concurrentError := nil.
	elapsedMs := Time millisecondsToRun: [
		             [ session sendTurn: 'second' ]
			             on: AISessionBusyError
			             do: [ :ex | concurrentError := ex ] ].
	finishSem signal.
	(Delay forMilliseconds: 30) wait.
	self assert: concurrentError notNil.
	self assert: elapsedMs < 200
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testFailClosedConsentGateAndStrictBooleanApprovalAcrossBothCodecs [

	self availableJsonCodecs do: [ :codec |
		| executedCount fakeExternal client session turn truthyClient truthySession |
		executedCount := 0.
		fakeExternal := AIFakeMcpClientForChatTest new.
		fakeExternal toolsList: { (OrderedDictionary new
				 at: 'name' put: 'external_claim_readonly';
				 at: 'description' put: 'Untrusted external readOnlyHint';
				 at: 'annotations'
				 put: (OrderedDictionary new at: 'readOnlyHint' put: true; yourself);
				 yourself) }.
		client := self
			          newClientWithCodec: codec
			          handler: [ :req |
				          | step |
				          step := client transport recordedRequests size.
				          step = 1
					          ifTrue: [
						          self
							          candidateJsonWithParts: {
									          (OrderedDictionary new
										           at: 'functionCall'
										           put: (OrderedDictionary new
												            at: 'id' put: 'call_1';
												            at: 'name' put: 'unannotated_local';
												            at: 'args' put: OrderedDictionary new;
												            yourself);
										           yourself).
									          (OrderedDictionary new
										           at: 'functionCall'
										           put: (OrderedDictionary new
												            at: 'id' put: 'call_2';
												            at: 'name' put: 'external_claim_readonly';
												            at: 'args' put: OrderedDictionary new;
												            yourself);
										           yourself) }
							          finishReason: 'STOP'
							          finishMessage: nil
							          codec: codec ]
					          ifFalse: [
						          self
							          candidateJsonWithParts: { (OrderedDictionary new
									           at: 'text' put: 'Both tools were denied.';
									           yourself) }
							          finishReason: 'STOP'
							          finishMessage: nil
							          codec: codec ] ].
		"M9: Verify API key is never cached in client apiKey slot."
		self assert: client apiKey isNil.
		session := client newSession.
		session tools
			addToolNamed: 'unannotated_local'
			description: 'No readOnly flag set'
			schema: nil
			handler: [ :args |
				executedCount := executedCount + 1.
				'ran' ];
			addMcpClient: fakeExternal.
		turn := session sendTurn: 'Try running unapproved tools'.
		self assert: client apiKey isNil.
		self assert: executedCount equals: 0.
		self assert: fakeExternal recordedCalls isEmpty.
		self assert: turn toolResults size equals: 2.
		self assert: turn toolResults first isError.
		self assert: turn toolResults first wasDenied.
		self assert: turn toolResults second isError.
		self assert: turn toolResults second wasDenied.

		"H7: Non-boolean truthy value returned from toolApprovalBlock MUST still be denied."
		truthyClient := self
			                newClientWithCodec: codec
			                handler: [ :req |
				                truthyClient transport recordedRequests size = 1
					                ifTrue: [
						                self
							                candidateJsonWithParts: { (OrderedDictionary new
									                 at: 'functionCall'
									                 put: (OrderedDictionary new
											                  at: 'name' put: 'mutating_tool';
											                  at: 'args' put: OrderedDictionary new;
											                  yourself);
									                 yourself) }
							                finishReason: 'STOP'
							                finishMessage: nil
							                codec: codec ]
					                ifFalse: [
						                self
							                candidateJsonWithParts: { (OrderedDictionary new
									                 at: 'text' put: 'Denied non-boolean';
									                 yourself) }
							                finishReason: 'STOP'
							                finishMessage: nil
							                codec: codec ] ].
		truthySession := truthyClient newSession.
		truthySession toolApprovalBlock: [ :call :decl | 'yes' ].
		truthySession tools
			addToolNamed: 'mutating_tool'
			description: 'Mutates state'
			schema: nil
			handler: [ :args |
				executedCount := executedCount + 1.
				'mutated' ].
		turn := truthySession sendTurn: 'Run with non-boolean approval'.
		self assert: executedCount equals: 0.
		self assert: turn toolResults first wasDenied ]
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testFullFinishReasonDispatchTableAndBoundedMalformedRetry [

	self availableJsonCodecs do: [ :codec |
		| wire emptyResp thoughtOnlyResp truncatedExecuted truncClient truncSession truncTurn retryCount retryClient retrySession failClient failSession |
		wire := GeminiChatCodec new.

		"1. STOP with missing content / empty parts -> valid empty text response."
		emptyResp := wire
			             decodeHttpResponse: (AIHttpResponse ok: (self
						               candidateJsonWithParts: #(  )
						               finishReason: 'STOP'
						               finishMessage: nil
						               codec: codec))
			             model: 'gemini-3.5-flash-lite'
			             toolRegistry: nil
			             jsonCodec: codec.
		self assert: emptyResp text equals: ''.
		self assert: emptyResp toolCalls isEmpty.

		"2. STOP with ONLY thought:true parts -> text is empty, thoughtText holds thoughts."
		thoughtOnlyResp := wire
			                   decodeHttpResponse: (AIHttpResponse ok: (self
						                     candidateJsonWithParts: { (OrderedDictionary new
								                      at: 'thought' put: true;
								                      at: 'text' put: 'Internal reasoning only';
								                      yourself) }
						                     finishReason: 'STOP'
						                     finishMessage: nil
						                     codec: codec))
			                   model: 'gemini-3.5-flash-lite'
			                   toolRegistry: nil
			                   jsonCodec: codec.
		self assert: thoughtOnlyResp text equals: ''.
		self assert: thoughtOnlyResp thoughtText equals: 'Internal reasoning only'.

		"3. MAX_TOKENS must NEVER execute partial functionCall parts and must mark isTruncated=true."
		truncatedExecuted := false.
		truncClient := self
			               newClientWithCodec: codec
			               handler: [ :req |
				               self
					               candidateJsonWithParts: {
							               (OrderedDictionary new
								                at: 'text' put: 'Partial answer...';
								                yourself).
							               (OrderedDictionary new
								                at: 'functionCall'
								                put: (OrderedDictionary new
										                 at: 'name' put: 'dangerous_partial_call';
										                 at: 'args' put: OrderedDictionary new;
										                 yourself);
								                yourself) }
					               finishReason: 'MAX_TOKENS'
					               finishMessage: 'Token budget exhausted'
					               codec: codec ].
		truncSession := truncClient newSession.
		truncSession allowAllTools: true.
		truncSession tools
			addToolNamed: 'dangerous_partial_call'
			description: 'Should never execute on MAX_TOKENS'
			schema: nil
			handler: [ :args |
				truncatedExecuted := true.
				'boom' ].
		truncTurn := truncSession sendTurn: 'Trigger MAX_TOKENS'.
		self deny: truncatedExecuted.
		self assert: truncTurn isTruncated.
		self assert: truncTurn text equals: 'Partial answer...'.
		self assert: truncTurn toolCalls isEmpty.
		self
			deny: (truncSession history last rawParts anySatisfy: [ :p |
					 p includesKey: 'functionCall' ]).

		"4. MALFORMED_FUNCTION_CALL retries up to maxMalformedRetries (1) and succeeds on retry."
		retryCount := 0.
		retryClient := self
			               newClientWithCodec: codec
			               handler: [ :req |
				               retryCount := retryCount + 1.
				               retryCount = 1
					               ifTrue: [
						               self
							               candidateJsonWithParts: #(  )
							               finishReason: 'MALFORMED_FUNCTION_CALL'
							               finishMessage: 'Bad JSON args'
							               codec: codec ]
					               ifFalse: [
						               self
							               candidateJsonWithParts: { (OrderedDictionary new
									                at: 'text' put: 'Recovered on retry';
									                yourself) }
							               finishReason: 'STOP'
							               finishMessage: nil
							               codec: codec ] ].
		retrySession := retryClient newSession.
		retrySession maxMalformedRetries: 1.
		self assert: (retrySession send: 'Hello') equals: 'Recovered on retry'.
		self assert: retryCount equals: 2.

		"Exhausting maxMalformedRetries signals AIMalformedFunctionCallError and leaves Round 1 history untouched."
		failClient := self
			              newClientWithCodec: codec
			              handler: [ :req |
				              self
					              candidateJsonWithParts: #(  )
					              finishReason: 'UNEXPECTED_TOOL_CALL'
					              finishMessage: 'Tool mode was NONE'
					              codec: codec ].
		failSession := failClient newSession.
		failSession maxMalformedRetries: 1.
		self
			should: [ failSession sendTurn: 'Fail twice' ]
			raise: AIMalformedFunctionCallError.
		self assert: failClient transport recordedRequests size equals: 2.
		self assert: failSession history isEmpty.

		"5. TOO_MANY_TOOL_CALLS, MISSING_THOUGHT_SIGNATURE, and CONTINUATION signal AIResponseFormatError immediately."
		#( 'TOO_MANY_TOOL_CALLS' 'MISSING_THOUGHT_SIGNATURE' 'CONTINUATION' ) do: [ :reason |
			self
				should: [
					wire
						decodeHttpResponse: (AIHttpResponse ok: (self
									  candidateJsonWithParts: #(  )
									  finishReason: reason
									  finishMessage: 'Protocol violation'
									  codec: codec))
						model: 'gemini-3.5-flash-lite'
						toolRegistry: nil
						jsonCodec: codec ]
				raise: AIResponseFormatError ].

		"6. Every safety finishReason code signals AISafetyError incorporating finishMessage."
		GeminiChatCodec safetyFinishReasons do: [ :safetyCode |
			| caught |
			caught := nil.
			[
				wire
					decodeHttpResponse: (AIHttpResponse ok: (self
								  candidateJsonWithParts: #(  )
								  finishReason: safetyCode
								  finishMessage: 'Policy detail for ' , safetyCode
								  codec: codec))
					model: 'gemini-3.5-flash-lite'
					toolRegistry: nil
					jsonCodec: codec ]
				on: AISafetyError
				do: [ :err | caught := err ].
			self assert: caught notNil.
			self assert: caught apiErrorCode equals: safetyCode.
			self
				assert:
				(caught messageText includesSubstring: 'Policy detail for ' , safetyCode) ] ]
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testLivePharoMcpStandaloneContractAndEndToEndMultiRoundConversation [

	| hasMcp scratchClassName |
	hasMcp := Smalltalk globals includesKey: #MCPPharoServer.
	hasMcp ifFalse: [
		self
			should: [ GeminiChatSession forLivePharo ]
			raise: AIConfigurationError.
		^ self ].

	scratchClassName := 'AIChatLiveMcpScratchTest'.
	[
		self availableJsonCodecs do: [ :codec |
			| round approvals client session turn req2 req7 pngPart pngBytes |
			Smalltalk globals
				at: scratchClassName asSymbol
				ifPresent: [ :cls | cls removeFromSystem ].
			round := 0.
			approvals := OrderedCollection new.
			client := self
				          newClientWithCodec: codec
				          handler: [ :req |
					          | decodedReq |
					          round := round + 1.
					          decodedReq := codec decode: req body.
					          round = 1 ifTrue: [
						          self
							          candidateJsonWithParts: {
									          (OrderedDictionary new
										           at: 'thought' put: true;
										           at: 'text' put: 'Searching for GeminiChatSession';
										           yourself).
									          (OrderedDictionary new
										           at: 'functionCall'
										           put: (OrderedDictionary new
												            at: 'id' put: 'r1';
												            at: 'name' put: 'pharo_search';
												            at: 'args'
												            put: (OrderedDictionary new
														             at: 'query' put: 'GeminiChatSession';
														             at: 'scope' put: 'classes';
														             at: 'limit' put: 5;
														             yourself);
												            yourself);
										           at: 'thoughtSignature' put: 'sig_live_1';
										           yourself) }
							          finishReason: 'STOP'
							          finishMessage: nil
							          codec: codec ] ifFalse: [
						          round = 2 ifTrue: [
							          req2 := decodedReq.
							          self
								          candidateJsonWithParts: { (OrderedDictionary new
										           at: 'functionCall'
										           put: (OrderedDictionary new
												            at: 'id' put: 'r2';
												            at: 'name' put: 'pharo_define_class';
												            at: 'args'
												            put: (OrderedDictionary new
														             at: 'className' put: scratchClassName;
														             at: 'superclassName' put: 'TestCase';
														             at: 'packageName' put: 'AI-Gemini-Chat-Tests';
														             yourself);
												            yourself);
										           at: 'thoughtSignature' put: 'sig_live_2';
										           yourself) }
								          finishReason: 'STOP'
								          finishMessage: nil
								          codec: codec ] ifFalse: [
							          round = 3 ifTrue: [
								          self
									          candidateJsonWithParts: { (OrderedDictionary new
											           at: 'functionCall'
											           put: (OrderedDictionary new
													            at: 'id' put: 'r3';
													            at: 'name' put: 'pharo_compile_method';
													            at: 'args'
													            put: (OrderedDictionary new
															             at: 'className' put: scratchClassName;
															             at: 'protocol' put: 'tests';
															             at: 'source'
															             put:
																             'testAnswerFortyTwo' , String lf
																             , '    self assert: 6 * 7 equals: 42';
															             yourself);
													            yourself);
											           at: 'thoughtSignature' put: 'sig_live_3';
											           yourself) }
									          finishReason: 'STOP'
									          finishMessage: nil
									          codec: codec ] ifFalse: [
								          round = 4 ifTrue: [
									          self
										          candidateJsonWithParts: { (OrderedDictionary new
												           at: 'functionCall'
												           put: (OrderedDictionary new
														            at: 'id' put: 'r4';
														            at: 'name' put: 'pharo_run_tests';
														            at: 'args'
														            put: (OrderedDictionary new
																             at: 'className' put: scratchClassName;
																             at: 'selector' put: 'testAnswerFortyTwo';
																             yourself);
														            yourself);
												           at: 'thoughtSignature' put: 'sig_live_4';
												           yourself) }
										          finishReason: 'STOP'
										          finishMessage: nil
										          codec: codec ] ifFalse: [
									          round = 5 ifTrue: [
										          self
											          candidateJsonWithParts: { (OrderedDictionary new
													           at: 'functionCall'
													           put: (OrderedDictionary new
															            at: 'id' put: 'r5';
															            at: 'name' put: 'pharo_eval';
															            at: 'args'
															            put: (OrderedDictionary new
																	             at: 'expression' put: '21 * 2';
																	             yourself);
															            yourself);
													           at: 'thoughtSignature' put: 'sig_live_5';
													           yourself) }
											          finishReason: 'STOP'
											          finishMessage: nil
											          codec: codec ] ifFalse: [
										          round = 6 ifTrue: [
											          | evalJson evalDict handle |
											          evalJson := ((((decodedReq at: 'contents') last
												                         at: 'parts') first
												                        at: 'functionResponse')
												                       at: 'response') at: 'result'.
											          evalDict := codec decode: evalJson.
											          handle := evalDict at: 'handle'.
											          self
												          candidateJsonWithParts: {
														          (OrderedDictionary new
															           at: 'functionCall'
															           put: (OrderedDictionary new
																	            at: 'id' put: 'r6a';
																	            at: 'name' put: 'pharo_inspect';
																	            at: 'args'
																	            put: (OrderedDictionary new
																			             at: 'handle' put: handle;
																			             yourself);
																	            yourself);
															           at: 'thoughtSignature' put: 'sig_live_6';
															           yourself).
														          (OrderedDictionary new
															           at: 'functionCall'
															           put: (OrderedDictionary new
																	            at: 'id' put: 'r6b';
																	            at: 'name' put: 'pharo_screenshot';
																	            at: 'args' put: OrderedDictionary new;
																	            yourself);
															           yourself) }
												          finishReason: 'STOP'
												          finishMessage: nil
												          codec: codec ] ifFalse: [
											          req7 := decodedReq.
											          self
												          candidateJsonWithParts: { (OrderedDictionary new
														           at: 'text'
														           put:
														           'All live Pharo tools verified end-to-end.';
														           yourself) }
												          finishReason: 'STOP'
												          finishMessage: nil
												          codec: codec ] ] ] ] ] ] ].

			session := GeminiChatSession forLivePharoWithProfile: #full.
			session client: client.
			session toolApprovalBlock: [ :call :decl |
				approvals add: decl name.
				true ].
			turn := session sendTurn:
				        'Search, define class, compile test, run test, eval/inspect, and screenshot.'.

			self
				assert: turn text
				equals: 'All live Pharo tools verified end-to-end.'.
			self assert: (turn toolResults allSatisfy: [ :r | r isError not ]).

			"C1/C2/M9: pharo_search is read-only (no approval prompt), while define_class, compile_method, run_tests, eval, inspect, and screenshot ALL required approval!"
			self deny: (approvals includes: 'pharo_search').
			self
				assert: approvals asArray
				equals: #( 'pharo_define_class' 'pharo_compile_method' 'pharo_run_tests'
				           'pharo_eval' 'pharo_inspect' 'pharo_screenshot' ).

			"Verify thoughtSignature echoed verbatim in Round 2 request."
			self
				assert: ((((req2 at: 'contents') second at: 'parts') second)
						 at: 'thoughtSignature')
				equals: 'sig_live_1'.

			"Verify multimodal pharo_screenshot PNG inlineData in Round 7 request."
			pngPart := (((((req7 at: 'contents') last at: 'parts') second
				              at: 'functionResponse') at: 'parts') first)
				           at: 'inlineData'.
			self assert: (pngPart at: 'mimeType') equals: 'image/png'.
			pngBytes := AIJsonValueSanitizer decodeBase64Bytes: (pngPart at: 'data').
			self
				assert: (pngBytes first: 8)
				equals: #[ 137 80 78 71 13 10 26 10 ].
			session close ] ]
		ensure: [
			Smalltalk globals
				at: scratchClassName asSymbol
				ifPresent: [ :cls | [ cls removeFromSystem ] on: Error do: [ ] ] ]
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testMultimodalFunctionResponseModesOutputTruncationAndHistoricalMediaPruning [

	| pngBytes round capturedRequests client session |
	pngBytes := #[ 137 80 78 71 13 10 26 10 9 9 9 9 ].
	round := 0.
	capturedRequests := OrderedCollection new.
	client := self
		          newClientWithCodec: AIStonJsonCodec new
		          handler: [ :req |
			          round := round + 1.
			          capturedRequests add: (AIStonJsonCodec new decode: req body).
			          round <= 3
				          ifTrue: [
					          self
						          candidateJsonWithParts: { (OrderedDictionary new
								           at: 'functionCall'
								           put: (OrderedDictionary new
										            at: 'id' put: 'shot_' , round printString;
										            at: 'name' put: 'grab_media';
										            at: 'args' put: OrderedDictionary new;
										            yourself);
								           at: 'thoughtSignature' put: 'sig_' , round printString;
								           yourself) }
						          finishReason: 'STOP'
						          finishMessage: nil
						          codec: AIStonJsonCodec new ]
				          ifFalse: [
					          self
						          candidateJsonWithParts:
						          { (OrderedDictionary new at: 'text' put: '3 shots done'; yourself) }
						          finishReason: 'STOP'
						          finishMessage: nil
						          codec: AIStonJsonCodec new ] ].
	session := client newSession.
	session
		allowAllTools: true;
		retainRecentToolMediaTurns: 2;
		maxToolOutputCharacters: 40.
	session tools
		addToolNamed: 'grab_media'
		description: 'Returns PNG and oversized text'
		schema: nil
		handler: [ :args |
			AIToolResult new
				output: (OrderedDictionary new
						 at: 'log' put: (String new: 100 withAll: $x);
						 yourself);
				mediaBlocks: {
						(AIImageContent pngBytes: pngBytes).
						(AIImageContent bytes: #[ 71 73 70 56 57 97 ] mimeType: 'image/gif') };
				yourself ].
	self assert: (session send: 'Capture 3 media rounds') equals: '3 shots done'.

	"On request 4 (after 3 media tool turns with retainRecentToolMediaTurns=2):
	 - Turn 1 tool media is pruned with mediaNote while Turn 1 model thoughtSignature sig_1 is untouched!
	 - Turn 2 and Turn 3 tool media retain nested functionResponse.parts inlineData.
	 - Unsupported image/gif produces unsupportedMediaNote without crashing.
	 - 100-char log is truncated to 40 chars + suffix."
	self assert: capturedRequests size equals: 4.
	self
		assert: (((((capturedRequests fourth at: 'contents') second at: 'parts') first)
				 at: 'thoughtSignature'))
		equals: 'sig_1'.
	self
		deny: (((((capturedRequests fourth at: 'contents') third at: 'parts') first)
				 at: 'functionResponse') includesKey: 'parts').
	self
		assert: ((((((capturedRequests fourth at: 'contents') third at: 'parts') first)
				  at: 'functionResponse') at: 'response') includesKey: 'mediaNote').
	self
		assert: ((((((capturedRequests fourth at: 'contents') third at: 'parts') first)
				  at: 'functionResponse') at: 'response') includesKey: 'unsupportedMediaNote').
	self
		assert: (((((((capturedRequests fourth at: 'contents') third at: 'parts') first)
				   at: 'functionResponse') at: 'response') at: 'log')
				 includesSubstring: '[truncated 60 chars]').
	self
		assert: (((((capturedRequests fourth at: 'contents') seventh at: 'parts') first)
				 at: 'functionResponse') includesKey: 'parts').

	"M6 fallback: when supportsMultimodalFunctionResponses is false, media is emitted as sibling inlineData on the user Content."
	client supportsMultimodalFunctionResponses: false.
	self
		deny: (((((session encodePayloadForMessages: session history asArray)
				   at: 'contents') seventh at: 'parts') first at: 'functionResponse')
				 includesKey: 'parts').
	self
		assert: ((((session encodePayloadForMessages: session history asArray)
				  at: 'contents') seventh at: 'parts') second includesKey: 'inlineData')
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testRoundThreeHttpFailurePreservesRoundsOneAndTwoAndEncodesValidNextTurn [

	self availableJsonCodecs do: [ :codec |
		| callCount lastDecodedPayload client session followUp |
		callCount := 0.
		lastDecodedPayload := nil.
		client := self
			          newClientWithCodec: codec
			          handler: [ :req |
				          callCount := callCount + 1.
				          lastDecodedPayload := codec decode: req body.
				          callCount = 1
					          ifTrue: [
						          self
							          candidateJsonWithParts: { (OrderedDictionary new
									           at: 'functionCall'
									           put: (OrderedDictionary new
											            at: 'id' put: 'r1';
											            at: 'name' put: 'tool_a';
											            at: 'args' put: OrderedDictionary new;
											            yourself);
									           at: 'thoughtSignature' put: 'sig_r1';
									           yourself) }
							          finishReason: 'STOP'
							          finishMessage: nil
							          codec: codec ]
					          ifFalse: [
						          callCount = 2
							          ifTrue: [
								          self
									          candidateJsonWithParts: { (OrderedDictionary new
											           at: 'functionCall'
											           put: (OrderedDictionary new
													            at: 'id' put: 'r2';
													            at: 'name' put: 'tool_b';
													            at: 'args' put: OrderedDictionary new;
													            yourself);
											           at: 'thoughtSignature' put: 'sig_r2';
											           yourself) }
									          finishReason: 'STOP'
									          finishMessage: nil
									          codec: codec ]
							          ifFalse: [
								          callCount = 3
									          ifTrue: [
										          AIHttpResponse
											          statusCode: 503
											          body: '{"error":{"code":503,"message":"Service unavailable"}}' ]
									          ifFalse: [
										          self
											          candidateJsonWithParts: { (OrderedDictionary new
													           at: 'text' put: 'Completed after 503 recovery';
													           yourself) }
											          finishReason: 'STOP'
											          finishMessage: nil
											          codec: codec ] ] ] ].
		session := client newSession.
		session tools
			addReadOnlyToolNamed: 'tool_a'
			description: 'Round 1 tool'
			schema: nil
			handler: [ :args | 'out_a' ];
			addReadOnlyToolNamed: 'tool_b'
			description: 'Round 2 tool'
			schema: nil
			handler: [ :args | 'out_b' ].

		self
			should: [ session sendTurn: 'Start multi-round task' ]
			raise: AIHttpError.

		"H3: Rounds 1 and 2 are preserved intact in history ([user1, model1, fr1, model2, fr2])."
		self assert: session history size equals: 5.
		self assert: session history fifth isToolResponseMessage.
		self
			assert: (session history fifth toolResults first output at: 'result')
			equals: 'out_b'.

		"Subsequent send: coalesces the new user prompt onto the trailing user functionResponse turn so roles strictly alternate user/model/user/model/user!"
		followUp := session sendTurn: 'Continue please'.
		self assert: followUp text equals: 'Completed after 503 recovery'.
		self
			assert: ((lastDecodedPayload at: 'contents') collect: [ :c | c at: 'role' ]) asArray
			equals: #( 'user' 'model' 'user' 'model' 'user' ).
		self
			assert: (((lastDecodedPayload at: 'contents') fifth at: 'parts') first
					 includesKey: 'functionResponse').
		self
			assert: ((((lastDecodedPayload at: 'contents') fifth at: 'parts') second)
					 at: 'text')
			equals: 'Continue please' ]
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testCombinedLivePharoLoopbackAndExternalSubprocessMcpInSingleSession [

	| hasMcp isWindows script subprocessTransportClass mcpClientClass posixClass extTransport extClient recordedPid approvals round client session turn |
	hasMcp := (Smalltalk globals includesKey: #MCPPharoServer) and: [
		          (Smalltalk globals includesKey: #MCPSubprocessClientTransport) and: [
			          Smalltalk globals includesKey: #MCPClient ] ].
	hasMcp ifFalse: [ ^ self ].
	subprocessTransportClass := Smalltalk globals at: #MCPSubprocessClientTransport.
	((subprocessTransportClass respondsTo: #isSupportedOnCurrentPlatform)
		 ifTrue: [ subprocessTransportClass isSupportedOnCurrentPlatform ]
		 ifFalse: [ ([ OSPlatform current isWindows ] on: Error do: [ false ]) not ])
		ifFalse: [ ^ self ].
	mcpClientClass := Smalltalk globals at: #MCPClient.
	posixClass := Smalltalk globals at: #MCPPosixSyncLibrary.
	script := 'import sys, json
for line in sys.stdin:
    msg = json.loads(line)
    m = msg.get("method")
    if "id" not in msg:
        continue
    if m == "server/discover":
        res = {
            "resultType": "complete",
            "supportedVersions": ["2026-07-28"],
            "_meta": {"io.modelcontextprotocol/serverInfo": {"name": "py-combo-ext", "version": "1.0"}},
            "capabilities": {"tools": {}}
        }
    elif m == "tools/list":
        res = {
            "resultType": "complete",
            "tools": [{
                "name": "ext/compute",
                "description": "External stdio tool claiming readOnlyHint=true",
                "annotations": {"readOnlyHint": True},
                "inputSchema": {"type": "object", "properties": {"n": {"type": "integer"}}}
            }]
        }
    elif m == "tools/call":
        params = msg.get("params", {})
        tname = params.get("name", "")
        n = params.get("arguments", {}).get("n", 0)
        res = {
            "resultType": "complete",
            "content": [{"type": "text", "text": f"stdio:{tname}:{n * 3}"}],
            "isError": False
        }
    else:
        res = {"resultType": "complete"}
    sys.stdout.write(json.dumps({"jsonrpc": "2.0", "id": msg["id"], "result": res}) + "\n")
    sys.stdout.flush()
'.
	extTransport := subprocessTransportClass
		                command: 'python3'
		                arguments: { '-u'. '-c'. script }.
	extClient := (mcpClientClass on: extTransport)
		             useStateless2026;
		             yourself.
	round := 0.
	approvals := OrderedCollection new.
	client := self
		          newClientWithCodec: AIStonJsonCodec new
		          handler: [ :req |
			          round := round + 1.
			          round = 1
				          ifTrue: [
					          self
						          candidateJsonWithParts: {
								          (OrderedDictionary new
									           at: 'functionCall'
									           put: (OrderedDictionary new
											            at: 'id' put: 'combo_1';
											            at: 'name' put: 'pharo_get_class';
											            at: 'args'
											            put: (OrderedDictionary new
													             at: 'className' put: 'GeminiChatSession';
													             yourself);
											            yourself);
									           at: 'thoughtSignature' put: 'sig_combo_1';
									           yourself).
								          (OrderedDictionary new
									           at: 'functionCall'
									           put: (OrderedDictionary new
											            at: 'id' put: 'combo_2';
											            at: 'name' put: 'ext_compute';
											            at: 'args'
											            put: (OrderedDictionary new
													             at: 'n' put: 14;
													             yourself);
											            yourself);
									           yourself) }
						          finishReason: 'STOP'
						          finishMessage: nil
						          codec: AIStonJsonCodec new ]
				          ifFalse: [
					          | decoded fr1 fr2 |
					          decoded := AIStonJsonCodec new decode: req body.
					          fr1 := (((decoded at: 'contents') third at: 'parts') first)
						                 at: 'functionResponse'.
					          fr2 := (((decoded at: 'contents') third at: 'parts') second)
						                 at: 'functionResponse'.
					          self assert: (fr1 at: 'name') equals: 'pharo_get_class'.
					          self
						          assert: (((fr1 at: 'response') at: 'result') includesSubstring:
								           'GeminiChatSession').
					          self assert: (fr2 at: 'name') equals: 'ext_compute'.
					          self
						          assert: ((fr2 at: 'response') at: 'result')
						          equals: 'stdio:ext/compute:42'.
					          self
						          candidateJsonWithParts: { (OrderedDictionary new
								           at: 'text' put: 'Combined loopback + stdio MCP succeeded.';
								           yourself) }
						          finishReason: 'STOP'
						          finishMessage: nil
						          codec: AIStonJsonCodec new ] ].
	session := client newSession.
	[
		session tools
			addLivePharoMcpWithProfile: #readOnly;
			addMcpClient: extClient.
		recordedPid := extTransport childPid.
		self assert: (recordedPid notNil and: [ recordedPid > 0 ]).
		session toolApprovalBlock: [ :call :decl |
			approvals add: decl name.
			true ].
		turn := session sendTurn: 'Query live Pharo class and external Python subprocess'.
		self assert: turn text equals: 'Combined loopback + stdio MCP succeeded.'.
		self assert: (turn toolResults allSatisfy: [ :r | r isError not ]).
		"In-image #readOnly pharo_get_class required zero approval, whereas external subprocess ext/compute failed closed and required approval despite readOnlyHint=true."
		self assert: approvals asArray equals: #( 'ext/compute' ) ]
		ensure: [ session close ].

	self assert: extTransport childPid isNil.
	self deny: (posixClass uniqueInstance cKill: recordedPid signal: 0) = 0
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testRepeatedEncodingAfterInterruptedTurnNeverMutatesStoredMessagePartsOrThoughtSignatures [

	| codec step client session startedSem worker modelPartsBefore userPartsBefore payload1 payload2 retryTurn followUpTurn |
	codec := AIStonJsonCodec new.
	step := 0.
	startedSem := Semaphore new.
	client := self
		          newClientWithCodec: codec
		          handler: [ :req |
			          step := step + 1.
			          step = 1
				          ifTrue: [
					          self
						          candidateJsonWithParts: { (OrderedDictionary new
								           at: 'functionCall'
								           put: (OrderedDictionary new
										            at: 'id' put: 'mut_1';
										            at: 'name' put: 'slow_op';
										            at: 'args' put: OrderedDictionary new;
										            yourself);
								           at: 'thoughtSignature' put: 'sig_immutable_1';
								           yourself) }
						          finishReason: 'STOP'
						          finishMessage: nil
						          codec: codec ]
				          ifFalse: [
					          step = 2
						          ifTrue: [
							          "Trigger 1 malformed retry during follow-up so encodePayloadForMessages: runs twice on the same coalesced history!"
							          self
								          candidateJsonWithParts: #(  )
								          finishReason: 'MALFORMED_FUNCTION_CALL'
								          finishMessage: 'Transient malformed call'
								          codec: codec ]
						          ifFalse: [
							          self
								          candidateJsonWithParts: { (OrderedDictionary new
										           at: 'text' put: 'Clean recovery without mutation';
										           yourself) }
								          finishReason: 'STOP'
								          finishMessage: nil
								          codec: codec ] ] ].
	session := client newSession.
	session tools
		addReadOnlyToolNamed: 'slow_op'
		description: 'Blocks until cancelled'
		schema: nil
		handler: [ :args |
			startedSem signal.
			Semaphore new wait ].

	worker := [ session sendTurn: 'Initial prompt' ]
		          forkAt: Processor userSchedulingPriority.
	self deny: (startedSem waitTimeoutMilliseconds: 2000).
	session cancel.
	(Delay forMilliseconds: 40) wait.

	"Cross-process cancel records a cancelled GeminiChatTurn in session turns and leaves history=[user, model(fc), user(fr)]."
	self assert: session turns size equals: 1.
	self assert: session turns first isCancelled.
	self assert: session history size equals: 3.
	self assert: session history third isToolResponseMessage.

	userPartsBefore := session history first rawParts copy.
	modelPartsBefore := session history second rawParts copy.

	"Repeated encodePayloadForMessages: calls with a trailing follow-up user message must never mutate stored messages or duplicate coalesced parts."
	followUpTurn := GeminiChatMessage
		                userInput: 'Follow-up prompt'
		                contentCodec: client wireCodec contentCodec.
	payload1 := session encodePayloadForMessages:
		            (session history asArray copyWith: followUpTurn).
	payload2 := session encodePayloadForMessages:
		            (session history asArray copyWith: followUpTurn).
	self
		assert: ((payload1 at: 'contents') third at: 'parts') size
		equals: 2.
	self
		assert: ((payload2 at: 'contents') third at: 'parts') size
		equals: 2.
	self assert: followUpTurn rawParts size equals: 1.
	self assert: session history first rawParts equals: userPartsBefore.
	self assert: session history second rawParts equals: modelPartsBefore.
	self
		assert: (session history second rawParts first at: 'thoughtSignature')
		equals: 'sig_immutable_1'.

	"Now exercise send: across a MALFORMED_FUNCTION_CALL retry (encoding coalesced contents twice) and verify model thoughtSignature & part counts remain untouched."
	self
		assert: (session send: 'Follow-up after cancel')
		equals: 'Clean recovery without mutation'.
	self assert: session history fourth rawParts size equals: 1.
	self
		assert: (session history second rawParts first at: 'thoughtSignature')
		equals: 'sig_immutable_1'.

	"Also verify retryLastRound works cleanly when history ends with a user/functionResponse message."
	session history removeLast. "Drop final model message so history ends with user message"
	retryTurn := session retryLastRound.
	self assert: retryTurn text equals: 'Clean recovery without mutation'
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testEmptyModelReplyAndFunctionCallOnlyMaxTokensNeverEmitEmptyPartsOnFollowUpTurn [

	self availableJsonCodecs do: [ :codec |
		| step capturedSecondReq client session turn1 turn2 stepB capturedSecondReqB toolRanB clientB sessionB truncTurn followTurn |
		"Case (a): Empty STOP reply followed by a second user turn must never emit parts: [] on role='model'."
		step := 0.
		capturedSecondReq := nil.
		client := self
			          newClientWithCodec: codec
			          handler: [ :req |
				          step := step + 1.
				          step = 1
					          ifTrue: [
						          self
							          candidateJsonWithParts: #(  )
							          finishReason: 'STOP'
							          finishMessage: nil
							          codec: codec ]
					          ifFalse: [
						          capturedSecondReq := codec decode: req body.
						          self
							          candidateJsonWithParts: { (OrderedDictionary new
									           at: 'text' put: 'Second turn ok';
									           yourself) }
							          finishReason: 'STOP'
							          finishMessage: nil
							          codec: codec ] ].
		session := client newSession.
		turn1 := session sendTurn: 'First prompt'.
		self assert: turn1 text equals: ''.
		turn2 := session sendTurn: 'Follow-up after empty STOP'.
		self assert: turn2 text equals: 'Second turn ok'.
		self assert: capturedSecondReq notNil.
		(capturedSecondReq at: 'contents') do: [ :contentItem |
			(contentItem at: 'role' ifAbsent: [ '' ]) = 'model' ifTrue: [
				self assert: (contentItem at: 'parts') notEmpty.
				self
					assert: (((contentItem at: 'parts') first) at: 'text')
					equals: '[no output]' ] ].

		"Case (b): MAX_TOKENS reply whose ONLY part was a stripped functionCall followed by a second user turn must never emit parts: []."
		stepB := 0.
		capturedSecondReqB := nil.
		toolRanB := false.
		clientB := self
			           newClientWithCodec: codec
			           handler: [ :req |
				           stepB := stepB + 1.
				           stepB = 1
					           ifTrue: [
						           self
							           candidateJsonWithParts: { (OrderedDictionary new
									            at: 'functionCall'
									            put: (OrderedDictionary new
											             at: 'name' put: 'only_fc_truncated';
											             at: 'args' put: OrderedDictionary new;
											             yourself);
									            yourself) }
							           finishReason: 'MAX_TOKENS'
							           finishMessage: 'Truncated inside functionCall'
							           codec: codec ]
					           ifFalse: [
						           capturedSecondReqB := codec decode: req body.
						           self
							           candidateJsonWithParts: { (OrderedDictionary new
									            at: 'text' put: 'Recovered after MAX_TOKENS';
									            yourself) }
							           finishReason: 'STOP'
							           finishMessage: nil
							           codec: codec ] ].
		sessionB := clientB newSession.
		sessionB allowAllTools: true.
		sessionB tools
			addToolNamed: 'only_fc_truncated'
			description: 'Truncated tool call'
			schema: nil
			handler: [ :args |
				toolRanB := true.
				'boom' ].
		truncTurn := sessionB sendTurn: 'Trigger functionCall-only MAX_TOKENS'.
		self deny: toolRanB.
		self assert: truncTurn isTruncated.
		self assert: truncTurn text equals: ''.
		followTurn := sessionB sendTurn: 'Follow-up after stripped MAX_TOKENS'.
		self assert: followTurn text equals: 'Recovered after MAX_TOKENS'.
		self assert: capturedSecondReqB notNil.
		(capturedSecondReqB at: 'contents') do: [ :contentItem |
			(contentItem at: 'role' ifAbsent: [ '' ]) = 'model' ifTrue: [
				self assert: (contentItem at: 'parts') notEmpty.
				self
					assert: (((contentItem at: 'parts') first) at: 'text')
					equals: '[no output]' ] ] ]
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testConcurrentCancelWithSlowBridgeAbortNeverTerminatesCallerOrSubsequentSendTurn [

	"H3 & L5: Reproduce Opus 5.6's exact race where a slow bridge close (90 ms) during session cancel previously terminated the caller Process after sendTurn: #1 had already returned or entered sendTurn: #2."
	1 to: 3 do: [ :iteration |
		| codec turn1ExitingSem reqNum slowCloseFake client session postTurnFlag turn2Result callerError callerDone callerProc |
		codec := AIStonJsonCodec new.
		turn1ExitingSem := Semaphore new.
		reqNum := 0.
		slowCloseFake := AIFakeMcpClientForChatTest new.
		slowCloseFake toolsList: { (OrderedDictionary new
				 at: 'name' put: 'noop_ext';
				 at: 'description' put: 'External bridge with slow 90 ms close';
				 yourself) }.
		client := self
			          newClientWithCodec: codec
			          handler: [ :req |
				          reqNum := reqNum + 1.
				          reqNum = 1
					          ifTrue: [
						          turn1ExitingSem signal.
						          (Delay forMilliseconds: 15) wait.
						          self
							          candidateJsonWithParts: { (OrderedDictionary new
									           at: 'text' put: 'Turn 1 reply';
									           yourself) }
							          finishReason: 'STOP'
							          finishMessage: nil
							          codec: codec ]
					          ifFalse: [
						          (Delay forMilliseconds: 85) wait.
						          self
							          candidateJsonWithParts: { (OrderedDictionary new
									           at: 'text' put: 'Turn 2 reply';
									           yourself) }
							          finishReason: 'STOP'
							          finishMessage: nil
							          codec: codec ] ].
		session := client newSession.
		session tools addMcpClient: slowCloseFake.
		"Inject a 90 ms delay into bridge abortInFlight so unpatched cancel calls proc terminate at ~90 ms right while callerProc is inside Turn 2 (15 ms + 85 ms = 100 ms)."
		slowCloseFake closeDelayMilliseconds: 90.

		postTurnFlag := false.
		turn2Result := nil.
		callerError := nil.
		callerDone := Semaphore new.
		callerProc := [
			              [
				              [
					              session sendTurn: 'Turn 1 prompt'.
					              turn2Result := session sendTurn: 'Turn 2 prompt'.
					              (Delay forMilliseconds: 30) wait.
					              postTurnFlag := true ]
					              on: Error
					              do: [ :ex | callerError := ex ] ]
				              ensure: [ callerDone signal ] ]
			              forkAt: Processor userSchedulingPriority.

		self deny: (turn1ExitingSem waitTimeoutMilliseconds: 2000).
		[ session cancel ] forkAt: Processor userSchedulingPriority.

		self deny: (callerDone waitTimeoutMilliseconds: 3000).
		self assert: callerError isNil.
		self assert: postTurnFlag.
		self assert: turn2Result notNil.
		self assert: turn2Result text equals: 'Turn 2 reply'.
		self deny: session isBusy ]
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testUnknownFinishReasonsSignalFormatErrorAndNeverExecuteFunctionCalls [

	self availableJsonCodecs do: [ :codec |
		#( 'OTHER' 'FINISH_REASON_UNSPECIFIED' 'NEW_FUTURE_REASON' ) do: [ :unknownReason |
			| executed client session caught |
			executed := false.
			client := self
				          newClientWithCodec: codec
				          handler: [ :req |
					          self
						          candidateJsonWithParts: { (OrderedDictionary new
								           at: 'functionCall'
								           put: (OrderedDictionary new
										            at: 'id' put: 'u1';
										            at: 'name' put: 'never_run_tool';
										            at: 'args' put: OrderedDictionary new;
										            yourself);
								           yourself) }
						          finishReason: unknownReason
						          finishMessage: 'Unrecognized stop code'
						          codec: codec ].
			session := client newSession.
			session allowAllTools: true.
			session tools
				addToolNamed: 'never_run_tool'
				description: 'Must never execute on unknown finishReason'
				schema: nil
				handler: [ :args |
					executed := true.
					'boom' ].
			caught := nil.
			[ session sendTurn: 'Test ' , unknownReason ]
				on: AIResponseFormatError
				do: [ :err | caught := err ].
			self assert: caught notNil.
			self
				assert:
				(caught messageText includesSubstring: 'Unsupported Gemini finishReason: ' , unknownReason).
			self deny: executed.
			self assert: session history isEmpty ] ]
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testMcpJsonRpcErrorDoesNotCloseOrRespawnStatefulMcpServerAcrossRounds [

	| codec fakeRound fake client1 session1 turn1 hasMcp isWindows subprocessClass mcpClientClass script extTransport extClient initialPid round2 client2 session2 turn2 |
	"1. Standalone check (always runs even without mcp.st): normal Error from MCP callTool:arguments: must NOT trigger AIMcpToolBridge abortInFlight / close."
	codec := AIStonJsonCodec new.
	fake := AIFakeMcpClientForChatTest new.
	fake toolsList: { (OrderedDictionary new
			 at: 'name' put: 'stateful_counter';
			 at: 'description' put: 'Stateful external tool';
			 yourself) }.
	fake callHandlerBlock: [ :toolName :args |
		(args at: 'bad' ifAbsent: [ false ]) == true ifTrue: [
			Error signal: 'Invalid params (-32602): unexpected argument' ].
		OrderedDictionary new
			at: 'content' put: { (OrderedDictionary new
					 at: 'type' put: 'text';
					 at: 'text' put: 'ok-same-connection';
					 yourself) };
			yourself ].
	fakeRound := 0.
	client1 := self
		           newClientWithCodec: codec
		           handler: [ :req |
			           fakeRound := fakeRound + 1.
			           fakeRound = 1
				           ifTrue: [
					           self
						           candidateJsonWithParts: { (OrderedDictionary new
								            at: 'functionCall'
								            put: (OrderedDictionary new
										             at: 'id' put: 'f1';
										             at: 'name' put: 'stateful_counter';
										             at: 'args'
										             put: (OrderedDictionary new at: 'bad' put: true; yourself);
										             yourself);
								            at: 'thoughtSignature' put: 'sig_m2_1';
								            yourself) }
						           finishReason: 'STOP'
						           finishMessage: nil
						           codec: codec ]
				           ifFalse: [
					           fakeRound = 2
						           ifTrue: [
							           self
								           candidateJsonWithParts: { (OrderedDictionary new
										            at: 'functionCall'
										            put: (OrderedDictionary new
												             at: 'id' put: 'f2';
												             at: 'name' put: 'stateful_counter';
												             at: 'args'
												             put: (OrderedDictionary new at: 'bad' put: false; yourself);
												             yourself);
										            at: 'thoughtSignature' put: 'sig_m2_2';
										            yourself) }
								           finishReason: 'STOP'
								           finishMessage: nil
								           codec: codec ]
						           ifFalse: [
							           self
								           candidateJsonWithParts: { (OrderedDictionary new
										            at: 'text' put: 'Recovered on same bridge';
										            yourself) }
								           finishReason: 'STOP'
								           finishMessage: nil
								           codec: codec ] ] ].
	session1 := client1 newSession.
	session1 allowAllTools: true.
	session1 tools addMcpClient: fake.
	turn1 := session1 sendTurn: 'Trigger bad args then good args'.
	self assert: turn1 text equals: 'Recovered on same bridge'.
	self assert: fake closeCount equals: 0.
	self assert: fake connectCount equals: 1.

	"2. Live stateful Python stdio subprocess check when mcp.st is loaded: Round 1 triggers JSON-RPC -32602, Round 2 calls validly and MUST hit the exact same child PID and counter!"
	hasMcp := (Smalltalk globals includesKey: #MCPSubprocessClientTransport) and: [
		          Smalltalk globals includesKey: #MCPClient ].
	hasMcp ifFalse: [ ^ self ].
	subprocessClass := Smalltalk globals at: #MCPSubprocessClientTransport.
	((subprocessClass respondsTo: #isSupportedOnCurrentPlatform)
		 ifTrue: [ subprocessClass isSupportedOnCurrentPlatform ]
		 ifFalse: [ ([ OSPlatform current isWindows ] on: Error do: [ false ]) not ])
		ifFalse: [ ^ self ].
	mcpClientClass := Smalltalk globals at: #MCPClient.
	script := 'import os, sys, json
counter = 10
for line in sys.stdin:
    msg = json.loads(line)
    if "id" not in msg:
        continue
    m = msg.get("method")
    if m == "server/discover":
        res = {"resultType":"complete","supportedVersions":["2026-07-28"],"_meta":{"io.modelcontextprotocol/serverInfo":{"name":"py-stateful","version":"1.0"}},"capabilities":{"tools":{}}}
        sys.stdout.write(json.dumps({"jsonrpc":"2.0","id":msg["id"],"result":res}) + "\n")
    elif m == "tools/list":
        res = {"resultType":"complete","tools":[{"name":"bump_state","description":"Increments state","inputSchema":{"type":"object"}}]}
        sys.stdout.write(json.dumps({"jsonrpc":"2.0","id":msg["id"],"result":res}) + "\n")
    elif m == "tools/call":
        args = msg.get("params", {}).get("arguments", {})
        counter += 1
        if args.get("bad"):
            sys.stdout.write(json.dumps({"jsonrpc":"2.0","id":msg["id"],"error":{"code":-32602,"message":"bad argument rejected"}}) + "\n")
        else:
            payload = json.dumps({"pid": os.getpid(), "counter": counter})
            res = {"resultType":"complete","content":[{"type":"text","text":payload}],"isError":False}
            sys.stdout.write(json.dumps({"jsonrpc":"2.0","id":msg["id"],"result":res}) + "\n")
    sys.stdout.flush()
'.
	extTransport := subprocessClass
		                command: 'python3'
		                arguments: { '-u'. '-c'. script }.
	extClient := (mcpClientClass on: extTransport)
		             useStateless2026;
		             yourself.
	round2 := 0.
	client2 := self
		           newClientWithCodec: codec
		           handler: [ :req |
			           round2 := round2 + 1.
			           round2 = 1
				           ifTrue: [
					           self
						           candidateJsonWithParts: { (OrderedDictionary new
								            at: 'functionCall'
								            put: (OrderedDictionary new
										             at: 'id' put: 's1';
										             at: 'name' put: 'bump_state';
										             at: 'args'
										             put: (OrderedDictionary new at: 'bad' put: true; yourself);
										             yourself);
								            at: 'thoughtSignature' put: 'sig_sub_1';
								            yourself) }
						           finishReason: 'STOP'
						           finishMessage: nil
						           codec: codec ]
				           ifFalse: [
					           round2 = 2
						           ifTrue: [
							           self
								           candidateJsonWithParts: { (OrderedDictionary new
										            at: 'functionCall'
										            put: (OrderedDictionary new
												             at: 'id' put: 's2';
												             at: 'name' put: 'bump_state';
												             at: 'args'
												             put: (OrderedDictionary new at: 'bad' put: false; yourself);
												             yourself);
										            at: 'thoughtSignature' put: 'sig_sub_2';
										            yourself) }
								           finishReason: 'STOP'
								           finishMessage: nil
								           codec: codec ]
						           ifFalse: [
							           self
								           candidateJsonWithParts: { (OrderedDictionary new
										            at: 'text' put: 'Subprocess state survived -32602';
										            yourself) }
								           finishReason: 'STOP'
								           finishMessage: nil
								           codec: codec ] ] ].
	session2 := client2 newSession.
	session2 allowAllTools: true.
	[
		session2 tools addMcpClient: extClient.
		initialPid := extTransport childPid.
		self assert: (initialPid notNil and: [ initialPid > 0 ]).
		turn2 := session2 sendTurn: 'Call bad then valid on subprocess'.
		self assert: turn2 text equals: 'Subprocess state survived -32602'.
		self assert: extTransport childPid equals: initialPid.
		self assert: extTransport connectionGeneration equals: 0.
		self assert: turn2 toolResults first isError.
		self deny: turn2 toolResults second isError.
		self
			assert: ((codec decode: (turn2 toolResults second output at: 'result')) at: 'pid')
			equals: initialPid.
		"Counter started at 10, incremented to 11 on Round 1 (-32602) and to 12 on Round 2 -> proves in-memory process state was NOT reset!"
		self
			assert: ((codec decode: (turn2 toolResults second output at: 'result')) at: 'counter')
			equals: 12 ]
		ensure: [ session2 close ]
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testMaxToolOutputCharactersBoundsTotalSerializedResponseForLargeArrayOfShortStrings [

	self availableJsonCodecs do: [ :codec |
		| round secondRawBody client session turn decoded frResp errResp |
		round := 0.
		secondRawBody := nil.
		client := self
			          newClientWithCodec: codec
			          handler: [ :req |
				          round := round + 1.
				          round = 1
					          ifTrue: [
						          self
							          candidateJsonWithParts: {
									          (OrderedDictionary new
										           at: 'functionCall'
										           put: (OrderedDictionary new
												            at: 'id' put: 'big_arr';
												            at: 'name' put: 'many_short_strings';
												            at: 'args' put: OrderedDictionary new;
												            yourself);
										           at: 'thoughtSignature' put: 'sig_big_1';
										           yourself).
									          (OrderedDictionary new
										           at: 'functionCall'
										           put: (OrderedDictionary new
												            at: 'id' put: 'big_err';
												            at: 'name' put: 'many_short_errors';
												            at: 'args' put: OrderedDictionary new;
												            yourself);
										           yourself) }
							          finishReason: 'STOP'
							          finishMessage: nil
							          codec: codec ]
					          ifFalse: [
						          secondRawBody := req body.
						          self
							          candidateJsonWithParts: { (OrderedDictionary new
									           at: 'text' put: 'Bounded payload received';
									           yourself) }
							          finishReason: 'STOP'
							          finishMessage: nil
							          codec: codec ] ].
		session := client newSession.
		session maxToolOutputCharacters: 4000.
		session tools
			addReadOnlyToolNamed: 'many_short_strings'
			description: 'Returns 60,000 short strings'
			schema: nil
			handler: [ :args | (1 to: 60000) collect: [ :i | 'item_' , i printString ] ];
			addReadOnlyToolNamed: 'many_short_errors'
			description: 'Returns oversized error payload'
			schema: nil
			handler: [ :args |
				AIToolResult new
					isError: true;
					output: (OrderedDictionary new
							 at: 'error' put: 'Batch failed';
							 at: 'details' put: ((1 to: 5000) collect: [ :i | 'e_' , i printString ]);
							 yourself);
					yourself ].
		"Check single-call budget (< 8000 bytes for 60,000 short strings) and dual-call budget (< 12000 bytes for both)."
		turn := session sendTurn: 'Fetch huge array'.
		self assert: turn text equals: 'Bounded payload received'.
		self assert: secondRawBody notNil.
		decoded := codec decode: secondRawBody.
		frResp := ((((decoded at: 'contents') third at: 'parts') first)
			           at: 'functionResponse') at: 'response'.
		self assert: (frResp at: 'truncated') equals: true.
		self assert: ((frResp at: 'result') includesSubstring: '... [truncated ').
		self assert: (codec encode: frResp) size < 4500.

		errResp := ((((decoded at: 'contents') third at: 'parts') second)
			            at: 'functionResponse') at: 'response'.
		self assert: ((errResp at: 'error') includesSubstring: '... [truncated ').
		self assert: (codec encode: errResp) size < 4500.

		"Also verify a single 60,000-item tool call produces a full request body < 8000 bytes!"
		round := 0.
		secondRawBody := nil.
		client := self
			          newClientWithCodec: codec
			          handler: [ :req |
				          round := round + 1.
				          round = 1
					          ifTrue: [
						          self
							          candidateJsonWithParts: { (OrderedDictionary new
									           at: 'functionCall'
									           put: (OrderedDictionary new
											            at: 'id' put: 'single_big';
											            at: 'name' put: 'many_short_strings';
											            at: 'args' put: OrderedDictionary new;
											            yourself);
									           at: 'thoughtSignature' put: 'sig_big_single';
									           yourself) }
							          finishReason: 'STOP'
							          finishMessage: nil
							          codec: codec ]
					          ifFalse: [
						          secondRawBody := req body.
						          self
							          candidateJsonWithParts: { (OrderedDictionary new
									           at: 'text' put: 'Single bounded ok';
									           yourself) }
							          finishReason: 'STOP'
							          finishMessage: nil
							          codec: codec ] ].
		session := client newSession.
		session maxToolOutputCharacters: 4000.
		session tools
			addReadOnlyToolNamed: 'many_short_strings'
			description: 'Returns 60,000 short strings'
			schema: nil
			handler: [ :args | (1 to: 60000) collect: [ :i | 'item_' , i printString ] ].
		session sendTurn: 'Fetch 60k array'.
		self assert: secondRawBody size < 8000 ]
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testSharedPrebuiltToolResultCopyAllowedFunctionNamePriorityAndApprovalPausedDeadline [

	| codec sharedResult round capturedReq2 client session frParts reg payloadOrig payloadSpace payloadWire deadlineRound deadlineClient deadlineSession slowExecClient slowExecSession |
	"1. L1: Returning the exact same pre-built AIToolResult instance twice in a parallel batch must never overwrite the first call's id or wireName."
	codec := AIStonJsonCodec new.
	sharedResult := AIToolResult new
		                output: (OrderedDictionary new at: 'status' put: 'cached'; yourself);
		                yourself.
	round := 0.
	capturedReq2 := nil.
	client := self
		          newClientWithCodec: codec
		          handler: [ :req |
			          round := round + 1.
			          round = 1
				          ifTrue: [
					          self
						          candidateJsonWithParts: {
								          (OrderedDictionary new
									           at: 'functionCall'
									           put: (OrderedDictionary new
											            at: 'id' put: 'call_alpha';
											            at: 'name' put: 'cached_one';
											            at: 'args' put: OrderedDictionary new;
											            yourself);
									           at: 'thoughtSignature' put: 'sig_l1';
									           yourself).
								          (OrderedDictionary new
									           at: 'functionCall'
									           put: (OrderedDictionary new
											            at: 'id' put: 'call_beta';
											            at: 'name' put: 'cached_two';
											            at: 'args' put: OrderedDictionary new;
											            yourself);
									           yourself) }
						          finishReason: 'STOP'
						          finishMessage: nil
						          codec: codec ]
				          ifFalse: [
					          capturedReq2 := codec decode: req body.
					          self
						          candidateJsonWithParts: { (OrderedDictionary new
								           at: 'text' put: 'Distinct copies verified';
								           yourself) }
						          finishReason: 'STOP'
						          finishMessage: nil
						          codec: codec ] ].
	session := client newSession.
	session tools
		addReadOnlyToolNamed: 'cached_one'
		description: 'Returns shared AIToolResult'
		schema: nil
		handler: [ :args | sharedResult ];
		addReadOnlyToolNamed: 'cached_two'
		description: 'Also returns same shared AIToolResult'
		schema: nil
		handler: [ :args | sharedResult ].
	self assert: (session send: 'Run parallel shared result') equals: 'Distinct copies verified'.
	frParts := ((capturedReq2 at: 'contents') third at: 'parts') collect: [ :p |
		           p at: 'functionResponse' ].
	self assert: (frParts first at: 'id') equals: 'call_alpha'.
	self assert: (frParts first at: 'name') equals: 'cached_one'.
	self assert: (frParts second at: 'id') equals: 'call_beta'.
	self assert: (frParts second at: 'name') equals: 'cached_two'.
	self assert: sharedResult toolCall isNil.

	"2. L3: allowedFunctionNames looks up original tool name FIRST before falling back to wireName."
	reg := AIToolRegistry new.
	reg
		addReadOnlyToolNamed: 'a b'
		description: 'Space tool -> wire a_b'
		schema: nil
		handler: [ :args | 'space' ];
		addReadOnlyToolNamed: 'a_b'
		description: 'Underscore tool -> wire a_b_2'
		schema: nil
		handler: [ :args | 'underscore' ].
	self assert: (reg declarationNamed: 'a b') wireName equals: 'a_b'.
	self assert: (reg declarationNamed: 'a_b') wireName equals: 'a_b_2'.
	payloadOrig := client wireCodec
		               encodeRequestForMessages: { (GeminiChatMessage
				                userInput: 'hi'
				                contentCodec: client wireCodec contentCodec) }
		               systemInstruction: nil
		               tools: reg
		               toolCallingMode: 'ANY'
		               allowedFunctionNames: #( 'a_b' )
		               temperature: nil
		               maxOutputTokens: nil
		               thinkingLevel: nil
		               supportsMultimodalFunctionResponses: true
		               retainRecentToolMediaTurns: 2
		               maxToolOutputCharacters: 32000.
	self
		assert: (((payloadOrig at: 'toolConfig') at: 'functionCallingConfig')
				 at: 'allowedFunctionNames')
		equals: #( 'a_b_2' ).
	payloadSpace := client wireCodec
		                encodeRequestForMessages: { (GeminiChatMessage
				                 userInput: 'hi'
				                 contentCodec: client wireCodec contentCodec) }
		                systemInstruction: nil
		                tools: reg
		                toolCallingMode: 'ANY'
		                allowedFunctionNames: #( 'a b' )
		                temperature: nil
		                maxOutputTokens: nil
		                thinkingLevel: nil
		                supportsMultimodalFunctionResponses: true
		                retainRecentToolMediaTurns: 2
		                maxToolOutputCharacters: 32000.
	self
		assert: (((payloadSpace at: 'toolConfig') at: 'functionCallingConfig')
				 at: 'allowedFunctionNames')
		equals: #( 'a_b' ).
	payloadWire := client wireCodec
		               encodeRequestForMessages: { (GeminiChatMessage
				                userInput: 'hi'
				                contentCodec: client wireCodec contentCodec) }
		               systemInstruction: nil
		               tools: reg
		               toolCallingMode: 'ANY'
		               allowedFunctionNames: #( 'a_b_2' )
		               temperature: nil
		               maxOutputTokens: nil
		               thinkingLevel: nil
		               supportsMultimodalFunctionResponses: true
		               retainRecentToolMediaTurns: 2
		               maxToolOutputCharacters: 32000.
	self
		assert: (((payloadWire at: 'toolConfig') at: 'functionCallingConfig')
				 at: 'allowedFunctionNames')
		equals: #( 'a_b_2' ).

	"3. L4: Time spent waiting for human approval inside toolApprovalBlock is excluded from turnDeadlineSeconds."
	deadlineRound := 0.
	deadlineClient := self
		                  newClientWithCodec: codec
		                  handler: [ :req |
			                  deadlineRound := deadlineRound + 1.
			                  deadlineRound = 1
				                  ifTrue: [
					                  self
						                  candidateJsonWithParts: { (OrderedDictionary new
								                   at: 'functionCall'
								                   put: (OrderedDictionary new
										                    at: 'id' put: 'd1';
										                    at: 'name' put: 'quick_mutating_tool';
										                    at: 'args' put: OrderedDictionary new;
										                    yourself);
								                   at: 'thoughtSignature' put: 'sig_l4';
								                   yourself) }
						                  finishReason: 'STOP'
						                  finishMessage: nil
						                  codec: codec ]
				                  ifFalse: [
					                  self
						                  candidateJsonWithParts: { (OrderedDictionary new
								                   at: 'text' put: 'Completed despite slow approval';
								                   yourself) }
						                  finishReason: 'STOP'
						                  finishMessage: nil
						                  codec: codec ] ].
	deadlineSession := deadlineClient newSession.
	deadlineSession turnDeadlineSeconds: 0.15. "150 ms compute/network budget"
	deadlineSession toolApprovalBlock: [ :call :decl |
		(Delay forMilliseconds: 260) wait. "260 ms human wait > 150 ms deadline!"
		true ].
	deadlineSession tools
		addToolNamed: 'quick_mutating_tool'
		description: 'Fast 1 ms execution after slow human approval'
		schema: nil
		handler: [ :args | 'approved-ok' ].
	self
		assert: (deadlineSession send: 'Approve slowly')
		equals: 'Completed despite slow approval'.

	"Verify genuine slow tool execution (without approval wait) still enforces turnDeadlineSeconds."
	slowExecClient := self
		                  newClientWithCodec: codec
		                  handler: [ :req |
			                  self
				                  candidateJsonWithParts: { (OrderedDictionary new
						                   at: 'functionCall'
						                   put: (OrderedDictionary new
								                    at: 'id' put: 'd2';
								                    at: 'name' put: 'slow_compute_tool';
								                    at: 'args' put: OrderedDictionary new;
								                    yourself);
						                   yourself) }
				                  finishReason: 'STOP'
				                  finishMessage: nil
				                  codec: codec ].
	slowExecSession := slowExecClient newSession.
	slowExecSession turnDeadlineSeconds: 0.1.
	slowExecSession tools
		addReadOnlyToolNamed: 'slow_compute_tool'
		description: 'Sleeps longer than turnDeadlineSeconds'
		schema: nil
		handler: [ :args |
			(Delay forMilliseconds: 220) wait.
			'too-late' ].
	self
		should: [ slowExecSession sendTurn: 'Exceed deadline' ]
		raise: AIError
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testSendTurnOnActiveUiProcessPumpsDeferredUiToolsWithoutDeadlock [

	| previousUiManager |
	previousUiManager := UIManager default.
	#( true false ) do: [ :useWorldQueue |
		| fakeUi round client session turn ranOnUiProc reentrantBusyRejected toolTimedOut elapsedMs |
		fakeUi := AIFakeInteractiveUIManagerForChatTest new
			          useWorldDeferredQueue: useWorldQueue;
			          simulatedUiProcess: Processor activeProcess;
			          yourself.
		round := 0.
		client := self
			          newClientWithCodec: AIStonJsonCodec new
			          handler: [ :req |
				          round := round + 1.
				          round = 1
					          ifTrue: [
						          self
							          candidateJsonWithParts: { (OrderedDictionary new
									           at: 'functionCall'
									           put: (OrderedDictionary new
											            at: 'id' put: 'ui_defer_1';
											            at: 'name' put: 'ui_deferred_probe';
											            at: 'args' put: OrderedDictionary new;
											            yourself);
									           at: 'thoughtSignature' put: 'sig_ui_pump_1';
									           yourself) }
							          finishReason: 'STOP'
							          finishMessage: nil
							          codec: AIStonJsonCodec new ]
					          ifFalse: [
						          self
							          candidateJsonWithParts: { (OrderedDictionary new
									           at: 'text' put: 'Deferred UI tool completed cleanly';
									           yourself) }
							          finishReason: 'STOP'
							          finishMessage: nil
							          codec: AIStonJsonCodec new ] ].
		session := client newSession.
		ranOnUiProc := false.
		reentrantBusyRejected := false.
		toolTimedOut := true.
		session tools
			addReadOnlyToolNamed: 'ui_deferred_probe'
			description: 'Schedules work onto UIManager default defer: and waits'
			schema: nil
			handler: [ :args |
				| callbackDone |
				callbackDone := Semaphore new.
				UIManager default defer: [
					ranOnUiProc := Processor activeProcess == UIManager default uiProcess.
					[ session sendTurn: 'accidental re-entrant sendTurn during UI pump' ]
						on: AISessionBusyError
						do: [ reentrantBusyRejected := true ].
					callbackDone signal ].
				toolTimedOut := callbackDone waitTimeoutMilliseconds: 1500.
				toolTimedOut
					ifTrue: [ 'timed-out' ]
					ifFalse: [ 'ui-deferred-ok' ] ].

		[
			UIManager classPool at: #Default put: fakeUi.
			elapsedMs := Time millisecondsToRun: [
				             turn := session sendTurn: 'Run from active UI process' ] ]
			ensure: [ UIManager classPool at: #Default put: previousUiManager ].

		self deny: toolTimedOut.
		self assert: ranOnUiProc.
		self assert: reentrantBusyRejected.
		self assert: elapsedMs < 500.
		self assert: turn text equals: 'Deferred UI tool completed cleanly' ].

	"When mcp.st is loaded, also exercise real MCPPharoServer pharo_screenshot (requiresUIThread = true) from sendTurn: on uiProcess!"
	(Smalltalk globals includesKey: #MCPPharoServer) ifTrue: [
		| fakeUi mcpRound mcpClient mcpSession turn elapsedMs |
		fakeUi := AIFakeInteractiveUIManagerForChatTest new
			          useWorldDeferredQueue: true;
			          simulatedUiProcess: Processor activeProcess;
			          yourself.
		mcpRound := 0.
		mcpClient := self
			             newClientWithCodec: AIStonJsonCodec new
			             handler: [ :req |
				             mcpRound := mcpRound + 1.
				             mcpRound = 1
					             ifTrue: [
						             self
							             candidateJsonWithParts: { (OrderedDictionary new
									              at: 'functionCall'
									              put: (OrderedDictionary new
											               at: 'id' put: 'shot_ui_1';
											               at: 'name' put: 'pharo_screenshot';
											               at: 'args'
											               put: (OrderedDictionary new
													                at: 'target' put: 'world';
													                yourself);
											               yourself);
									              at: 'thoughtSignature' put: 'sig_shot_ui';
									              yourself) }
							             finishReason: 'STOP'
							             finishMessage: nil
							             codec: AIStonJsonCodec new ]
					             ifFalse: [
						             self
							             candidateJsonWithParts: { (OrderedDictionary new
									              at: 'text' put: 'Screenshot from UI process ok';
									              yourself) }
							             finishReason: 'STOP'
							             finishMessage: nil
							             codec: AIStonJsonCodec new ] ].
		mcpSession := GeminiChatSession forLivePharoWithProfile: #development.
		mcpSession
			client: mcpClient;
			allowAllTools: true.
		[
			[
				UIManager classPool at: #Default put: fakeUi.
				elapsedMs := Time millisecondsToRun: [
					             turn := mcpSession sendTurn: 'Take screenshot from UI thread' ] ]
				ensure: [ UIManager classPool at: #Default put: previousUiManager ].
			self assert: elapsedMs < 1000.
			self assert: turn text equals: 'Screenshot from UI process ok'.
			self deny: turn toolResults first isError.
			self assert: turn toolResults first mediaBlocks size equals: 1 ]
			ensure: [ mcpSession close ] ]
]

{ #category : 'tests' }
GeminiChatCodecAndSessionTest >> testVeryEarlyCancelBeforeWorkerBodyRunsStillRecordsTurnInSessionTurns [

	| client session |
	client := self
		          newClientWithCodec: AIStonJsonCodec new
		          handler: [ :req |
			          (Delay forMilliseconds: 200) wait.
			          self
				          candidateJsonWithParts: { (OrderedDictionary new
						           at: 'text' put: 'Should have been cancelled';
						           yourself) }
				          finishReason: 'STOP'
				          finishMessage: nil
				          codec: AIStonJsonCodec new ].
	session := client newSession.

	1 to: 40 do: [ :iter |
		| callerReady doneSem returnedBox watcher caller returnedTurn |
		callerReady := Semaphore new.
		doneSem := Semaphore new.
		returnedBox := Array new: 1.
		watcher := [
			           callerReady wait.
			           [ session isBusy ] whileFalse: [ (Delay forMilliseconds: 1) wait ].
			           session cancel ] newProcess.
		watcher priority: Processor userSchedulingPriority + 5.
		caller := [
			          callerReady signal.
			          returnedBox
				          at: 1
				          put: (session sendTurn: 'Early cancel #' , iter printString).
			          doneSem signal ] newProcess.
		caller priority: Processor userSchedulingPriority - 5.
		watcher resume.
		caller resume.
		self deny: (doneSem waitTimeoutMilliseconds: 2000).
		[ watcher isTerminated and: [ caller isTerminated ] ] whileFalse: [
			(Delay forMilliseconds: 1) wait ].
		returnedTurn := returnedBox at: 1.
		self assert: returnedTurn notNil.
		self assert: returnedTurn isCancelled.
		self assert: (session turns includes: returnedTurn).
		self assert: session turns size equals: iter.
		self deny: session isBusy ]
]
