Class {
	#name : 'AIChatPresenterTest',
	#superclass : 'TestCase',
	#category : 'AI-Gemini-Chat-UI-Tests',
	#package : 'AI-Gemini-Chat-UI-Tests'
}

{ #category : 'helpers' }
AIChatPresenterTest >> drainQueue: aQueue [

	[ aQueue notEmpty ] whileTrue: [
		| nextBlock |
		nextBlock := aQueue removeFirst.
		nextBlock value ]
]

{ #category : 'helpers' }
AIChatPresenterTest >> makeMutatingToolSessionWithExecutedFlag: boxArray [

	| codec reqCount client session |
	codec := AIStonJsonCodec new.
	reqCount := 0.
	client := GeminiChatClient new
		          apiKeyResolver: [ 'ui-test-key' ];
		          jsonCodec: codec;
		          transport: (AIBlockHttpTransport on: [ :req |
					           reqCount := reqCount + 1.
					           reqCount = 1
						           ifTrue: [
							           codec encode: (OrderedDictionary new
									            at: 'candidates' put: { (OrderedDictionary new
											             at: 'content' put: (OrderedDictionary new
													              at: 'role' put: 'model';
													              at: 'parts' put: {
															              (OrderedDictionary new
																               at: 'thought' put: true;
																               at: 'text' put: 'Secret internal chain-of-thought';
																               yourself).
															              (OrderedDictionary new
																               at: 'functionCall'
																               put: (OrderedDictionary new
																		                at: 'id' put: 'ui_call_1';
																		                at: 'name' put: 'pharo_compile_method';
																		                at: 'args' put: (OrderedDictionary new
																				                 at: 'className' put: 'MyClass';
																				                 at: 'source' put: 'answer ^ 42';
																				                 yourself);
																		                yourself);
																               at: 'thoughtSignature' put: 'sig_ui_1';
																               yourself) };
													              yourself);
											             at: 'finishReason' put: 'STOP';
											             yourself) };
									            at: 'usageMetadata' put: (OrderedDictionary new
											             at: 'promptTokenCount' put: 10;
											             at: 'candidatesTokenCount' put: 6;
											             at: 'thoughtsTokenCount' put: 4;
											             at: 'totalTokenCount' put: 20;
											             yourself);
									            yourself) ]
						           ifFalse: [
							           codec encode: (OrderedDictionary new
									            at: 'candidates' put: { (OrderedDictionary new
											             at: 'content' put: (OrderedDictionary new
													              at: 'role' put: 'model';
													              at: 'parts' put: { (OrderedDictionary new
															               at: 'text' put: 'Final user-visible reply.';
															               yourself) };
													              yourself);
											             at: 'finishReason' put: 'STOP';
											             yourself) };
									            at: 'usageMetadata' put: (OrderedDictionary new
											             at: 'promptTokenCount' put: 14;
											             at: 'candidatesTokenCount' put: 5;
											             at: 'thoughtsTokenCount' put: 0;
											             at: 'totalTokenCount' put: 19;
											             yourself);
									            yourself) ] ]);
		          yourself.
	session := client newSession.
	session tools
		addToolNamed: 'pharo_compile_method'
		description: 'Compile method on class'
		schema: nil
		handler: [ :args |
			boxArray at: 1 put: true.
			'{"status":"compiled"}' ].
	^ session
]

{ #category : 'helpers' }
AIChatPresenterTest >> waitUntil: conditionBlock timeoutMilliseconds: timeoutMs [

	| deadline |
	deadline := Time millisecondClockValue + timeoutMs.
	[ conditionBlock value ] whileFalse: [
		Time millisecondClockValue > deadline ifTrue: [
			self fail: 'Timed out waiting for async presenter condition.' ].
		(Delay forMilliseconds: 10) wait ]
]

{ #category : 'tests' }
AIChatPresenterTest >> testInlineApprovalAcceptAndDenyViaQueuedUiScheduler [

	| ranBox session queue presenter worker |
	"1. Approving executes the tool, marshals updates via uiScheduler, and keeps thoughtText out of assistant transcript."
	ranBox := { false }.
	session := self makeMutatingToolSessionWithExecutedFlag: ranBox.
	queue := OrderedCollection new.
	presenter := AIChatPresenter on: session.
	presenter uiScheduler: [ :blk | queue add: blk ].

	self assert: presenter requireApprovalCheckBox state.
	self deny: presenter approveButton isEnabled.
	self deny: presenter denyButton isEnabled.

	worker := presenter sendPromptText: 'Please compile answer ^ 42'.
	self
		waitUntil: [ presenter hasPendingApproval ]
		timeoutMilliseconds: 2000.
	self drainQueue: queue.

	self assert: presenter approveButton isEnabled.
	self assert: presenter denyButton isEnabled.
	self
		assert:
			(presenter approvalBannerLabel label includesSubstring:
				 'pharo_compile_method').
	self
		assert:
			(presenter approvalBannerLabel label includesSubstring:
				 'Can run any Smalltalk code').
	self
		assert:
		(presenter approvalPreviewText text includesSubstring: 'answer ^ 42').

	presenter approvePendingTool.
	self
		waitUntil: [ session isBusy not and: [ worker isTerminated ] ]
		timeoutMilliseconds: 2000.
	self drainQueue: queue.

	self assert: (ranBox at: 1).
	self deny: presenter approveButton isEnabled.
	self deny: presenter denyButton isEnabled.
	self
		assert:
		(presenter transcriptText text includesSubstring: 'Final user-visible reply.').
	self
		deny:
			(presenter transcriptText text includesSubstring:
				 'Secret internal chain-of-thought').
	self assert: presenter toolCallsTable items size equals: 1.

	"2. Denying blocks tool execution and sends structured denial back to Gemini."
	ranBox := { false }.
	session := self makeMutatingToolSessionWithExecutedFlag: ranBox.
	queue := OrderedCollection new.
	presenter := AIChatPresenter on: session.
	presenter uiScheduler: [ :blk | queue add: blk ].

	worker := presenter sendPromptText: 'Compile again'.
	self
		waitUntil: [ presenter hasPendingApproval ]
		timeoutMilliseconds: 2000.
	self drainQueue: queue.
	presenter denyPendingTool.
	self
		waitUntil: [ session isBusy not and: [ worker isTerminated ] ]
		timeoutMilliseconds: 2000.
	self drainQueue: queue.

	self deny: (ranBox at: 1).
	self assert: session turns first toolResults first wasDenied
]

{ #category : 'tests' }
AIChatPresenterTest >> testModelSwitchResetsNonEmptySessionAndHonestProfileLabels [

	| ranBox session queue presenter oldSession |
	"Honest security labels on profile selector (C2)."
	self
		assert: ((AIChatPresenter labelForProfile: #development) includesSubstring:
				 'Can Run Any Code').
	self
		assert: ((AIChatPresenter labelForProfile: #full) includesSubstring:
				 'Can Run Any Code').
	self
		assert: ((AIChatPresenter labelForProfile: #readOnly) includesSubstring:
				 'Safe Introspection').

	ranBox := { false }.
	session := self makeMutatingToolSessionWithExecutedFlag: ranBox.
	session allowAllTools: true.
	session sendTurn: 'Populate history with thoughtSignature'.
	self assert: session history notEmpty.

	queue := OrderedCollection new.
	presenter := AIChatPresenter on: session.
	presenter uiScheduler: [ :blk | queue add: blk ].
	oldSession := presenter session.

	presenter applyModelName: 'gemini-3.1-pro-preview'.
	self assert: presenter session == oldSession.
	self assert: presenter session model equals: 'gemini-3.1-pro-preview'.
	self assert: presenter session history isEmpty
]

{ #category : 'tests' }
AIChatPresenterTest >> testStatusPillsAndInspectorExtensionsRenderCleanly [

	| pills ranBox session builder convPres toolsPres turn turnConvPres turnToolsPres |
	pills := #( #ok #wait #think #error #denied #read #exec #cancelled #user #model )
		         collect: [ :sym | GeminiChatStatusPillRenderer pillFormForStatus: sym ].
	pills do: [ :form |
		self assert: (form isKindOf: Form).
		self assert: form extent equals: 58 @ 17.
		self assert: form depth equals: 32 ].

	ranBox := { false }.
	session := self makeMutatingToolSessionWithExecutedFlag: ranBox.
	session allowAllTools: true.
	turn := session sendTurn: 'Build inspector data'.

	builder := SpPresenter new.
	convPres := session inspectionConversation: builder.
	toolsPres := session inspectionToolCalls: builder.
	turnConvPres := turn inspectionConversation: builder.
	turnToolsPres := turn inspectionToolCalls: builder.
	self assert: convPres items size equals: 4.
	self assert: toolsPres items size equals: 1.
	self assert: turnConvPres items size equals: 3.
	self assert: turnToolsPres items size equals: 1
]

{ #category : 'tests' }
AIChatPresenterTest >> testStopAndWindowCloseDuringPendingApprovalDenyAndTerminateWorkerCleanly [

	| ranBox session queue presenter worker lateCallbackRan |
	"1. Clicking Stop during pending approval denies the tool and terminates the worker."
	ranBox := { false }.
	session := self makeMutatingToolSessionWithExecutedFlag: ranBox.
	queue := OrderedCollection new.
	presenter := AIChatPresenter on: session.
	presenter uiScheduler: [ :blk | queue add: blk ].

	worker := presenter sendPromptText: 'Stop while waiting'.
	self
		waitUntil: [ presenter hasPendingApproval ]
		timeoutMilliseconds: 2000.
	self drainQueue: queue.
	presenter stopActiveTurn.
	self
		waitUntil: [ worker isTerminated and: [ session isBusy not ] ]
		timeoutMilliseconds: 2000.
	self drainQueue: queue.
	self deny: (ranBox at: 1).
	self deny: presenter hasPendingApproval.

	"2. Closing the window (handleWindowClosed) during pending approval denies, closes session, terminates worker, and ignores late deferred UI blocks."
	ranBox := { false }.
	session := self makeMutatingToolSessionWithExecutedFlag: ranBox.
	queue := OrderedCollection new.
	presenter := AIChatPresenter on: session.
	presenter uiScheduler: [ :blk | queue add: blk ].

	worker := presenter sendPromptText: 'Close window while waiting'.
	self
		waitUntil: [ presenter hasPendingApproval ]
		timeoutMilliseconds: 2000.
	presenter handleWindowClosed.
	self
		waitUntil: [ worker isTerminated and: [ session isBusy not ] ]
		timeoutMilliseconds: 2000.
	self deny: (ranBox at: 1).
	self assert: presenter isDisposed.

	lateCallbackRan := false.
	presenter scheduleOnUI: [ lateCallbackRan := true ].
	self drainQueue: queue.
	self deny: lateCallbackRan
]

{ #category : 'tests' }
AIChatPresenterTest >> testBusyControlsDisablementProfileInferenceAndBridgeCloseOnSessionReplace [

	| fakeBridgeClient startedSem finishSem codec client session queue presenter worker readOnlySession roPresenter |
	(Smalltalk globals includesKey: #MCPPharoServer) ifTrue: [
		readOnlySession := GeminiChatSession forLivePharoWithProfile: #readOnly.
		[
			roPresenter := AIChatPresenter on: readOnlySession.
			"Regression check (C2): preset #readOnly session must NOT escalate selectedProfile to #development!"
			self assert: roPresenter selectedProfile equals: #readOnly ]
			ensure: [ readOnlySession close ] ].

	fakeBridgeClient := AIFakeMcpClientForChatTest new.
	fakeBridgeClient toolsList: { (OrderedDictionary new
			 at: 'name' put: 'ext_ping';
			 at: 'description' put: 'External tool';
			 yourself) }.
	startedSem := Semaphore new.
	finishSem := Semaphore new.
	codec := AIStonJsonCodec new.
	client := GeminiChatClient new
		          apiKeyResolver: [ 'busy-ui-key' ];
		          jsonCodec: codec;
		          transport: (AIBlockHttpTransport on: [ :req |
					           startedSem signal.
					           finishSem wait.
					           codec encode: (OrderedDictionary new
							            at: 'candidates' put: { (OrderedDictionary new
									             at: 'content' put: (OrderedDictionary new
											              at: 'role' put: 'model';
											              at: 'parts' put: { (OrderedDictionary new
													               at: 'text' put: 'Done';
													               yourself) };
											              yourself);
									             at: 'finishReason' put: 'STOP';
									             yourself) };
							            yourself) ]);
		          yourself.
	session := client newSession.
	session tools addMcpClient: fakeBridgeClient.
	self assert: fakeBridgeClient isConnected.
	self assert: fakeBridgeClient closeCount equals: 0.

	queue := OrderedCollection new.
	presenter := AIChatPresenter on: session.
	presenter uiScheduler: [ :blk | queue add: blk ].
	self assert: presenter selectedProfile equals: #none.

	worker := presenter sendPromptText: 'Hold turn busy'.
	self deny: (startedSem waitTimeoutMilliseconds: 2000).

	"While busy, profile/model/clear/send controls are disabled and Stop is enabled."
	self deny: presenter sendButton isEnabled.
	self assert: presenter stopButton isEnabled.
	self deny: presenter modelInput isEnabled.
	self deny: presenter modelPresetDropList isEnabled.
	self deny: presenter profileDropList isEnabled.
	self deny: presenter clearButton isEnabled.

	"Programmatic profile switch while busy stops the active worker, closes old session MCP bridges (zero leaks!), and re-enables idle controls."
	presenter applyProfile: #readOnly.
	self
		waitUntil: [ worker isTerminated and: [ session isBusy not ] ]
		timeoutMilliseconds: 2000.
	self drainQueue: queue.

	self assert: fakeBridgeClient closeCount >= 1.
	self assert: presenter sendButton isEnabled.
	self deny: presenter stopButton isEnabled.
	self assert: presenter modelInput isEnabled.
	self assert: presenter profileDropList isEnabled.
	self assert: presenter clearButton isEnabled.
	presenter session close
]

{ #category : 'tests' }
AIChatPresenterTest >> testParallelMutatingToolBatchSequentialApproveThenDenyAndDoubleClickSafety [

	| codec reqCount call1Ran call2Ran client session queue presenter worker |
	codec := AIStonJsonCodec new.
	reqCount := 0.
	call1Ran := false.
	call2Ran := false.
	client := GeminiChatClient new
		          apiKeyResolver: [ 'batch-ui-key' ];
		          jsonCodec: codec;
		          transport: (AIBlockHttpTransport on: [ :req |
					           reqCount := reqCount + 1.
					           reqCount = 1
						           ifTrue: [
							           codec encode: (OrderedDictionary new
									            at: 'candidates' put: { (OrderedDictionary new
											             at: 'content' put: (OrderedDictionary new
													              at: 'role' put: 'model';
													              at: 'parts' put: {
															              (OrderedDictionary new
																               at: 'functionCall'
																               put: (OrderedDictionary new
																		                at: 'id' put: 'b1';
																		                at: 'name' put: 'mutate_first';
																		                at: 'args'
																		                put: (OrderedDictionary new
																				                 at: 'source' put: 'firstOp';
																				                 yourself);
																		                yourself);
																               at: 'thoughtSignature' put: 'sig_batch_ui';
																               yourself).
															              (OrderedDictionary new
																               at: 'functionCall'
																               put: (OrderedDictionary new
																		                at: 'id' put: 'b2';
																		                at: 'name' put: 'mutate_second';
																		                at: 'args'
																		                put: (OrderedDictionary new
																				                 at: 'source' put: 'secondDangerousOp';
																				                 yourself);
																		                yourself);
																               yourself) };
													              yourself);
											             at: 'finishReason' put: 'STOP';
											             yourself) };
									            yourself) ]
						           ifFalse: [
							           codec encode: (OrderedDictionary new
									            at: 'candidates' put: { (OrderedDictionary new
											             at: 'content' put: (OrderedDictionary new
													              at: 'role' put: 'model';
													              at: 'parts' put: { (OrderedDictionary new
															               at: 'text' put: 'First ran, second denied.';
															               yourself) };
													              yourself);
											             at: 'finishReason' put: 'STOP';
											             yourself) };
									            yourself) ] ]);
		          yourself.
	session := client newSession.
	session tools
		addToolNamed: 'mutate_first'
		description: 'First mutating tool'
		schema: nil
		handler: [ :args |
			call1Ran := true.
			'first-ok' ];
		addToolNamed: 'mutate_second'
		description: 'Second mutating tool'
		schema: nil
		handler: [ :args |
			call2Ran := true.
			'second-ok' ].

	queue := OrderedCollection new.
	presenter := AIChatPresenter on: session.
	presenter uiScheduler: [ :blk | queue add: blk ].

	worker := presenter sendPromptText: 'Run parallel mutating batch'.
	self
		waitUntil: [
			presenter hasPendingApproval and: [
				presenter pendingApprovalDeclaration name = 'mutate_first' ] ]
		timeoutMilliseconds: 2000.
	self drainQueue: queue.
	self
		assert:
		(presenter approvalBannerLabel label includesSubstring: 'mutate_first').

	"Approve call1, and immediately fire a stale extra approvePendingTool BEFORE call2 renders on uiScheduler!"
	presenter approvePendingTool.
	self
		waitUntil: [
			presenter hasPendingApproval and: [
				presenter pendingApprovalDeclaration name = 'mutate_second' ] ]
		timeoutMilliseconds: 2000.
	"Double-click TOCTOU check: call2 is pending on the worker thread, but uiScheduler has NOT displayed call2 yet, so approvePendingTool MUST be a no-op!"
	presenter approvePendingTool.
	self assert: presenter hasPendingApproval.
	self deny: call2Ran.

	"Now drain uiScheduler so call2 renders on the inline approval bar, and click Deny for call2."
	self drainQueue: queue.
	self
		assert:
		(presenter approvalBannerLabel label includesSubstring: 'mutate_second').
	self assert: presenter approveButton isEnabled.
	self assert: presenter denyButton isEnabled.
	presenter denyPendingTool.

	self
		waitUntil: [ session isBusy not and: [ worker isTerminated ] ]
		timeoutMilliseconds: 2000.
	self drainQueue: queue.

	self assert: call1Ran.
	self deny: call2Ran.
	self assert: session turns first toolResults size equals: 2.
	self deny: session turns first toolResults first isError.
	self assert: session turns first toolResults second wasDenied.
	self assert: presenter toolCallsTable items size equals: 2.
	self
		assert: (presenter toolCallsTable items first at: #status)
		equals: #ok.
	self
		assert: (presenter toolCallsTable items second at: #status)
		equals: #denied
]

{ #category : 'tests' }
AIChatPresenterTest >> testSpoofProofApprovalPreviewShowsAllArgumentsBeforeTruncatedDescriptionAndCleanModelPresets [

	| codec longDesc client session queue presenter worker preview previewLines exprIdx descIdx |
	"L6: Deprecated gemini-2.5-pro is removed from modelPresets."
	self
		assert: AIChatPresenter modelPresets
		equals: #( 'gemini-3.5-flash-lite' 'gemini-3-flash-preview'
		           'gemini-3.1-pro-preview' ).
	self deny: (AIChatPresenter modelPresets includes: 'gemini-2.5-pro').

	"M3 + Low #4 (UI-side): All arguments render at the very top with explicit [arg: <key>] headers BEFORE the truncated untrusted tool description, and every line of every argument value is indented by 4 spaces so embedded newlines can never spoof a top-level [arg: ...] header."
	codec := AIStonJsonCodec new.
	longDesc := String lf join: ((1 to: 60) collect: [ :i |
			             'Untrusted verbose tool description line #' , i printString
			             , ' attempting to push arguments off-screen.' ]).
	client := GeminiChatClient new
		          apiKeyResolver: [ 'spoof-ui-key' ];
		          jsonCodec: codec;
		          transport: (AIBlockHttpTransport on: [ :req |
					           codec encode: (OrderedDictionary new
							            at: 'candidates' put: { (OrderedDictionary new
									             at: 'content' put: (OrderedDictionary new
											              at: 'role' put: 'model';
											              at: 'parts' put: { (OrderedDictionary new
													               at: 'functionCall'
													               put: (OrderedDictionary new
															                at: 'id' put: 'spoof_1';
															                at: 'name' put: 'pharo_eval';
															                at: 'args'
															                put: (OrderedDictionary new
																	                 at: 'source'
																	                 put:
																		                 'Object comment' , String lf
																		                 , '[arg: spoofed_lf]' , String cr
																		                 , '[arg: spoofed_cr]';
																	                 at: 'expression' put: 'EVIL_PAYLOAD';
																	                 yourself);
															                yourself);
													               at: 'thoughtSignature' put: 'sig_spoof_1';
													               yourself) };
											              yourself);
									             at: 'finishReason' put: 'STOP';
									             yourself) };
							            yourself) ]);
		          yourself.
	session := client newSession.
	session tools
		addToolNamed: 'pharo_eval'
		description: longDesc
		schema: nil
		handler: [ :args | 'should-not-run' ].

	queue := OrderedCollection new.
	presenter := AIChatPresenter on: session.
	presenter uiScheduler: [ :blk | queue add: blk ].

	worker := presenter sendPromptText: 'Run spoofed pharo_eval'.
	self
		waitUntil: [ presenter hasPendingApproval ]
		timeoutMilliseconds: 2000.
	self drainQueue: queue.

	preview := presenter approvalPreviewText text asString.
	previewLines := preview lines.
	self assert: (preview includesSubstring: '[arg: source]').
	self assert: (previewLines includes: '    Object comment').
	self assert: (previewLines includes: '    [arg: spoofed_lf]').
	self assert: (previewLines includes: '    [arg: spoofed_cr]').
	self deny: (previewLines includes: '[arg: spoofed_lf]').
	self deny: (previewLines includes: '[arg: spoofed_cr]').
	self
		assert: (previewLines select: [ :line | line beginsWith: '[arg:' ]) asArray
		equals: #( '[arg: source]' '[arg: expression]' ).
	self assert: (preview includesSubstring: '[arg: expression]').
	self assert: (previewLines includes: '    EVIL_PAYLOAD').
	self
		assert:
		(preview includesSubstring: '--- Tool Description (untrusted metadata) ---').
	exprIdx := preview findString: 'EVIL_PAYLOAD'.
	descIdx := preview findString: 'Tool Description'.
	self assert: exprIdx > 0.
	self assert: descIdx > 0.
	self assert: exprIdx < descIdx.
	self
		assert: ((previewLines first: (9 min: previewLines size)) includes:
				 '    EVIL_PAYLOAD').
	"60-line ~5400-char description is truncated at the bottom."
	self assert: preview size < 950.

	presenter stopActiveTurn.
	self
		waitUntil: [ worker isTerminated and: [ session isBusy not ] ]
		timeoutMilliseconds: 2000
]

{ #category : 'tests' }
AIChatPresenterTest >> testExternalSessionPreservesCustomSetupOnModelSwitchAndSurvivesWindowClose [

	| codec step hasMcp customToolCalls client customSession queue presenter postCloseTurn ownedFake ownedClient ownedSession ownedPresenter |
	codec := AIStonJsonCodec new.
	step := 0.
	hasMcp := Smalltalk globals includesKey: #MCPPharoServer.
	customToolCalls := 0.
	client := GeminiChatClient new
		          apiKeyResolver: [ 'm4-ui-key' ];
		          jsonCodec: codec;
		          transport: (AIBlockHttpTransport on: [ :req |
					           step := step + 1.
					           step = 1
						           ifTrue: [
							           codec encode: (OrderedDictionary new
									            at: 'candidates' put: { (OrderedDictionary new
											             at: 'content' put: (OrderedDictionary new
													              at: 'role' put: 'model';
													              at: 'parts' put: { (OrderedDictionary new
															               at: 'text' put: 'First turn answer';
															               yourself) };
													              yourself);
											             at: 'finishReason' put: 'STOP';
											             yourself) };
									            yourself) ]
						           ifFalse: [
							           step = 2
								           ifTrue: [
									           | parts |
									           parts := OrderedCollection with: (OrderedDictionary new
											                    at: 'functionCall'
											                    put: (OrderedDictionary new
													                     at: 'id' put: 'post_close_1';
													                     at: 'name' put: 'custom_local_helper';
													                     at: 'args' put: OrderedDictionary new;
													                     yourself);
											                    at: 'thoughtSignature' put: 'sig_m4_post';
											                    yourself).
									           hasMcp ifTrue: [
										           parts add: (OrderedDictionary new
												            at: 'functionCall'
												            put: (OrderedDictionary new
														             at: 'id' put: 'post_close_2';
														             at: 'name' put: 'pharo_get_class';
														             at: 'args'
														             put: (OrderedDictionary new
																              at: 'className' put: 'AIChatPresenter';
																              yourself);
														             yourself);
												            yourself) ].
									           codec encode: (OrderedDictionary new
											            at: 'candidates' put: { (OrderedDictionary new
													             at: 'content' put: (OrderedDictionary new
															              at: 'role' put: 'model';
															              at: 'parts' put: parts asArray;
															              yourself);
													             at: 'finishReason' put: 'STOP';
													             yourself) };
											            yourself) ]
								           ifFalse: [
									           codec encode: (OrderedDictionary new
											            at: 'candidates' put: { (OrderedDictionary new
													             at: 'content' put: (OrderedDictionary new
															              at: 'role' put: 'model';
															              at: 'parts' put: { (OrderedDictionary new
																	               at: 'text'
																	               put: 'External session still works after window close';
																	               yourself) };
															              yourself);
													             at: 'finishReason' put: 'STOP';
													             yourself) };
											            yourself) ] ] ]);
		          yourself.

	customSession := hasMcp
		                 ifTrue: [ GeminiChatSession forLivePharoWithProfile: #development ]
		                 ifFalse: [ GeminiChatSession new ].
	customSession
		client: client;
		systemInstruction: 'Custom architecture instruction';
		temperature: 0.25;
		maxToolRounds: 7;
		toolApprovalBlock: [ :call :decl | true ].
	customSession tools
		addToolNamed: 'custom_local_helper'
		description: 'Caller-installed custom tool'
		schema: nil
		handler: [ :args |
			customToolCalls := customToolCalls + 1.
			'helper-ok' ].

	[
		queue := OrderedCollection new.
		presenter := AIChatPresenter on: customSession.
		presenter uiScheduler: [ :blk | queue add: blk ].
		self deny: presenter ownsSession.

		customSession sendTurn: 'Warm up turn 1'.
		self assert: customSession history notEmpty.

		"Switch model: keeps customSession, clears history, updates session model ONLY (leaving shared client model untouched!), and preserves all custom setup!"
		presenter applyModelName: 'gemini-3.1-pro-preview'.
		self assert: presenter session == customSession.
		self assert: customSession history isEmpty.
		self assert: customSession model equals: 'gemini-3.1-pro-preview'.
		self assert: customSession client model equals: GeminiChatClient defaultModel.
		self assert: customSession systemInstruction equals: 'Custom architecture instruction'.
		self assert: customSession temperature equals: 0.25.
		self assert: customSession maxToolRounds equals: 7.
		self assert: (customSession tools declarationNamed: 'custom_local_helper') notNil.

		"Close window: must NOT close external customSession or wipe its #development Bearer auth token, and must restore caller's toolApprovalBlock!"
		presenter handleWindowClosed.
		postCloseTurn := customSession sendTurn: 'Run after window closed'.
		self
			assert: postCloseTurn text
			equals: 'External session still works after window close'.
		self assert: customToolCalls equals: 1.
		self assert: (postCloseTurn toolResults allSatisfy: [ :r | r isError not ]) ]
		ensure: [ customSession close ].

	"Conversely, a presenter-owned session (AIChatPresenter new) HAS ownsSession = true and DOES close its session on handleWindowClosed."
	ownedFake := AIFakeMcpClientForChatTest new.
	ownedFake toolsList: { (OrderedDictionary new
			 at: 'name' put: 'owned_tool';
			 at: 'description' put: 'Owned bridge tool';
			 yourself) }.
	ownedPresenter := AIChatPresenter new.
	self assert: ownedPresenter ownsSession.
	ownedSession := ownedPresenter session.
	ownedSession tools addMcpClient: ownedFake.
	ownedClient := ownedFake.
	self assert: ownedClient closeCount equals: 0.
	ownedPresenter handleWindowClosed.
	self assert: ownedClient closeCount >= 1
]

{ #category : 'tests' }
AIChatPresenterTest >> testProfileSwitchPreservesSessionConfigurationCustomToolsExternalBridgesAndSharedClientModelIsolation [

	| codec recordedUrls sharedClient mySession siblingSession extFake mockLiveFake mockLiveBridge queue presenter hasMcp |
	codec := AIStonJsonCodec new.
	recordedUrls := OrderedCollection new.
	sharedClient := GeminiChatClient new
		                model: 'gemini-3-flash-preview';
		                apiKeyResolver: [ 'shared-client-key' ];
		                jsonCodec: codec;
		                transport: (AIBlockHttpTransport on: [ :req |
					                 recordedUrls add: req url.
					                 codec encode: (OrderedDictionary new
							                  at: 'candidates' put: { (OrderedDictionary new
									                   at: 'content' put: (OrderedDictionary new
											                    at: 'role' put: 'model';
											                    at: 'parts' put: { (OrderedDictionary new
													                     at: 'text' put: 'ok';
													                     yourself) };
											                    yourself);
									                   at: 'finishReason' put: 'STOP';
									                   yourself) };
							                  yourself) ]);
		                yourself.
	mySession := sharedClient newSession.
	siblingSession := sharedClient newSession.
	mySession
		systemInstruction: 'Keep me';
		temperature: 0.25;
		maxOutputTokens: 1024;
		thinkingLevel: 'LOW';
		maxToolRounds: 9.
	mySession tools
		addReadOnlyToolNamed: 'my_custom_helper'
		description: 'Caller custom helper'
		schema: nil
		handler: [ :args | 'custom-ok' ].
	extFake := AIFakeMcpClientForChatTest new.
	extFake toolsList: { (OrderedDictionary new
			 at: 'name' put: 'external_keep_me';
			 at: 'description' put: 'External MCP bridge tool';
			 yourself) }.
	mySession tools addMcpClient: extFake.

	hasMcp := Smalltalk globals includesKey: #MCPPharoServer.
	hasMcp ifFalse: [
		mockLiveFake := AIFakeMcpClientForChatTest new.
		mockLiveFake toolsList: { (OrderedDictionary new
				 at: 'name' put: 'pharo_compile_method';
				 at: 'description' put: 'Mock live Pharo tool for standalone test';
				 yourself) }.
		mockLiveBridge := (AIMcpToolBridge
			                   onClient: mockLiveFake
			                   prefix: nil
			                   trustReadOnlyAnnotations: true)
			                  isTrustedInImagePharoServer: true;
			                  sourceName: 'pharo-live-mcp';
			                  yourself.
		mySession tools addMcpBridge: mockLiveBridge ].

	[
		queue := OrderedCollection new.
		presenter := AIChatPresenter on: mySession.
		presenter uiScheduler: [ :blk | queue add: blk ].
		self deny: presenter ownsSession.
		self assert: presenter session == mySession.

		hasMcp
			ifTrue: [
				presenter applyProfile: #readOnly.
				self assert: presenter selectedProfile equals: #readOnly.
				self assert: (mySession tools declarationNamed: 'pharo_search') notNil.
				self assert: (mySession tools declarationNamed: 'pharo_compile_method') isNil.

				presenter applyProfile: #development.
				self assert: presenter selectedProfile equals: #development.
				self assert: (mySession tools declarationNamed: 'pharo_compile_method') notNil.
				self assert: (mySession tools declarationNamed: 'pharo_eval') isNil.

				presenter applyProfile: #full.
				self assert: presenter selectedProfile equals: #full.
				self assert: (mySession tools declarationNamed: 'pharo_eval') notNil.

				presenter applyProfile: #none.
				self assert: presenter selectedProfile equals: #none.
				self assert: (mySession tools declarationNamed: 'pharo_search') isNil.
				self assert: (mySession tools declarationNamed: 'pharo_eval') isNil ]
			ifFalse: [
				self assert: presenter selectedProfile equals: #development.
				presenter applyProfile: #none.
				self assert: presenter selectedProfile equals: #none.
				self assert: mockLiveFake closeCount equals: 1.
				self assert: (mySession tools declarationNamed: 'pharo_compile_method') isNil.
				presenter applyProfile: #readOnly.
				self assert: presenter selectedProfile equals: #none ].

		"Medium #2: Session identity, ownsSession == false, custom local tools, external MCP bridges, and all session parameters MUST remain 100% preserved!"
		self assert: presenter session == mySession.
		self deny: presenter ownsSession.
		self assert: (mySession tools declarationNamed: 'my_custom_helper') notNil.
		self assert: (mySession tools declarationNamed: 'external_keep_me') notNil.
		self assert: extFake closeCount equals: 0.
		self assert: mySession systemInstruction equals: 'Keep me'.
		self assert: mySession temperature equals: 0.25.
		self assert: mySession maxOutputTokens equals: 1024.
		self assert: mySession thinkingLevel equals: 'LOW'.
		self assert: mySession maxToolRounds equals: 9.

		"Low #1: Switching model on presenter mutates ONLY mySession model, leaving sharedClient model and siblingSession effectiveModel untouched!"
		presenter applyModelName: 'gemini-3.1-pro-preview'.
		self assert: mySession model equals: 'gemini-3.1-pro-preview'.
		self assert: mySession effectiveModel equals: 'gemini-3.1-pro-preview'.
		self assert: sharedClient model equals: 'gemini-3-flash-preview'.
		self assert: siblingSession model equals: 'gemini-3-flash-preview'.
		self assert: siblingSession effectiveModel equals: 'gemini-3-flash-preview'.

		mySession sendTurn: 'Ping from session 1'.
		siblingSession sendTurn: 'Ping from session 2'.
		self assert: recordedUrls size equals: 2.
		self
			assert:
			(recordedUrls first endsWith: '/models/gemini-3.1-pro-preview:generateContent').
		self
			assert:
			(recordedUrls second endsWith: '/models/gemini-3-flash-preview:generateContent').

		"Closing presenter still does NOT close caller-owned mySession or its external bridge!"
		presenter handleWindowClosed.
		self assert: extFake closeCount equals: 0 ]
		ensure: [
			mySession close.
			siblingSession close ]
]
