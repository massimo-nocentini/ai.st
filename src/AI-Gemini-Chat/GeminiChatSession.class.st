"
I manage a stateful multi-turn Gemini conversation and automatic tool-calling agent loop.

Hardened Protocol, Concurrency & Security Invariants:
- **Non-reentrant busy guard**: concurrent or re-entrant `sendTurn:` / `send:` / `retryLastRound` calls fail immediately with `AISessionBusyError` without deadlocking.
- **Fail-closed consent gate**: `allowAllTools` defaults to `false` and `toolApprovalBlock` defaults to `nil`. Any tool with `requiresApproval == true` (`isReadOnly not or: [ isPrivacySensitive ]`) is denied with a structured `functionResponse` error unless `allowAllTools == true` or `(toolApprovalBlock cull: call cull: decl) == true` (strict boolean `== true`).
- **Per-round atomic history commit & cancellation accounting**: if Round 1 fails before any tool executes, `history` remains untouched. Once a model turn with `K` tool calls begins executing, an `ensure:` guard guarantees that `model(functionCall_1..K)` and `user(functionResponse_1..K)` are committed together — completed tools preserve their outputs, an interrupted in-flight tool records `'Cancelled while tool was executing; side-effect outcome unknown.'`, and unstarted tools record `'Cancelled before execution; tool did not run.'`.
"
Class {
	#name : 'GeminiChatSession',
	#superclass : 'Object',
	#instVars : [
		'client',
		'modelOverride',
		'systemInstruction',
		'history',
		'turns',
		'tools',
		'toolCallingMode',
		'allowedFunctionNames',
		'temperatureOverride',
		'maxOutputTokensOverride',
		'thinkingLevelOverride',
		'allowAllTools',
		'toolApprovalBlock',
		'trapToolErrors',
		'maxToolRounds',
		'maxMalformedRetries',
		'turnDeadlineSeconds',
		'maxToolOutputCharacters',
		'retainRecentToolMediaTurns',
		'isBusy',
		'cancelRequested',
		'activeTurnToken',
		'activeTurnWorker',
		'stateMutex',
		'onResponseBlock',
		'onToolCallStartBlock',
		'onToolResultBlock'
	],
	#category : 'AI-Gemini-Chat-Client',
	#package : 'AI-Gemini-Chat',
	#tag : 'Client'
}

{ #category : 'instance creation' }
GeminiChatSession class >> forLivePharo [

	^ self forLivePharoWithProfile: #readOnly
]

{ #category : 'instance creation' }
GeminiChatSession class >> forLivePharoWithProfile: aProfileSymbol [

	| session |
	session := self new.
	session tools addLivePharoMcpWithProfile: aProfileSymbol.
	^ session
]

{ #category : 'instance creation' }
GeminiChatSession class >> on: aGeminiChatClient [

	^ self new
		  client: aGeminiChatClient;
		  yourself
]

{ #category : 'accessing' }
GeminiChatSession >> allowAllTools [

	^ allowAllTools == true
]

{ #category : 'accessing' }
GeminiChatSession >> allowAllTools: aBoolean [

	allowAllTools := aBoolean == true
]

{ #category : 'accessing' }
GeminiChatSession >> allowedFunctionNames [

	^ allowedFunctionNames
]

{ #category : 'accessing' }
GeminiChatSession >> allowedFunctionNames: aCollectionOrNil [

	allowedFunctionNames := aCollectionOrNil ifNotNil: [ :c |
		                        (c collect: #asString) asArray ]
]

{ #category : 'lifecycle' }
GeminiChatSession >> cancel [

	^ self cancelTurnToken: nil
]

{ #category : 'private' }
GeminiChatSession >> cancelTurnToken: expectedTokenOrNil [

	| capturedState workerToTerminate |
	capturedState := nil.
	workerToTerminate := nil.
	stateMutex critical: [
		isBusy ifFalse: [ ^ false ].
		(expectedTokenOrNil notNil and: [ activeTurnToken ~~ expectedTokenOrNil ])
			ifTrue: [ ^ false ].
		activeTurnToken ifNil: [ ^ false ].
		((activeTurnToken at: #workerDone) == true and: [
			 (activeTurnToken at: #cancellingCount) = 0 ]) ifTrue: [ ^ false ].
		capturedState := activeTurnToken.
		capturedState at: #cancelRequested put: true.
		capturedState
			at: #cancellingCount
			put: (capturedState at: #cancellingCount) + 1.
		cancelRequested := true.
		workerToTerminate := capturedState at: #worker.
		workerToTerminate == Processor activeProcess ifTrue: [
			workerToTerminate := nil ] ].
	[
		workerToTerminate ifNotNil: [
			(stateMutex critical: [ activeTurnToken == capturedState ]) ifTrue: [
				[ workerToTerminate terminate ] on: Error do: [ ] ] ].
		tools abortInFlightBridges ]
		ensure: [
			stateMutex critical: [
				| remaining |
				(workerToTerminate notNil and: [
					 workerToTerminate isTerminated and: [
						 (capturedState at: #workerDone) not ] ]) ifTrue: [
					((capturedState at: #resultBox) at: 1) ifNil: [
						self
							unlockedFinalizeCancelledTurnWithUserMessage:
							((capturedState at: #userMsgBox) at: 1)
							responses: #(  )
							toolCalls: #(  )
							toolResults: #(  )
							intoBox: (capturedState at: #cancelledTurnBox) ].
					capturedState at: #workerDone put: true.
					(capturedState at: #turnDoneSem) signal ].
				remaining := (capturedState at: #cancellingCount) - 1.
				capturedState at: #cancellingCount put: (remaining max: 0).
				(remaining <= 0 and: [ (capturedState at: #workerDone) == true ])
					ifTrue: [
						activeTurnToken == capturedState ifTrue: [
							isBusy := false.
							cancelRequested := false.
							activeTurnToken := nil.
							activeTurnWorker := nil ].
						(capturedState at: #allSettledSem) signal ] ] ].
	^ true
]

{ #category : 'private' }
GeminiChatSession >> checkTurnDeadlineBox: deadlineBox [

	| deadlineMs |
	deadlineBox ifNil: [ ^ self ].
	deadlineMs := deadlineBox at: 1.
	(deadlineMs notNil and: [ Time millisecondClockValue > deadlineMs ]) ifTrue: [
		AIError signal:
			'GeminiChatSession turn exceeded turnDeadlineSeconds ('
			, turnDeadlineSeconds printString , ' s).' ]
]

{ #category : 'lifecycle' }
GeminiChatSession >> clearHistory [

	self isBusy ifTrue: [
		AISessionBusyError signal:
			'Cannot clearHistory while GeminiChatSession is executing a turn.' ].
	history removeAll.
	turns removeAll
]

{ #category : 'accessing' }
GeminiChatSession >> client [

	^ client ifNil: [ client := GeminiChatClient new ]
]

{ #category : 'accessing' }
GeminiChatSession >> client: aGeminiChatClient [

	client := aGeminiChatClient
]

{ #category : 'lifecycle' }
GeminiChatSession >> close [

	self isBusy ifTrue: [ self cancel ].
	tools close
]

{ #category : 'accessing' }
GeminiChatSession >> effectiveModel [

	^ self model
]

{ #category : 'private' }
GeminiChatSession >> encodePayloadForMessages: messagesArray [

	| c |
	c := self client.
	^ c wireCodec
		  encodeRequestForMessages: messagesArray
		  systemInstruction: systemInstruction
		  tools: tools
		  toolCallingMode: toolCallingMode
		  allowedFunctionNames: allowedFunctionNames
		  temperature: self temperature
		  maxOutputTokens: self maxOutputTokens
		  thinkingLevel: self thinkingLevel
		  supportsMultimodalFunctionResponses: c supportsMultimodalFunctionResponses
		  retainRecentToolMediaTurns: retainRecentToolMediaTurns
		  maxToolOutputCharacters: maxToolOutputCharacters
]

{ #category : 'private' }
GeminiChatSession >> executeSingleToolCall: anAIToolCall roundIndex: roundInteger stepIndex: stepInteger [

	^ self
		  executeSingleToolCall: anAIToolCall
		  roundIndex: roundInteger
		  stepIndex: stepInteger
		  deadlineBox: nil
]

{ #category : 'private' }
GeminiChatSession >> executeSingleToolCall: anAIToolCall roundIndex: roundInteger stepIndex: stepInteger deadlineBox: deadlineBox [

	| decl approvalStartMs startMs approved rawValue result |
	anAIToolCall
		roundIndex: roundInteger;
		stepIndex: stepInteger.
	decl := tools declarationForWireName: anAIToolCall wireName.
	onToolCallStartBlock ifNotNil: [
		[ onToolCallStartBlock cull: anAIToolCall cull: decl ]
			on: Error
			do: [ ] ].
	decl ifNil: [
		^ AIToolResult
			  errorForCall: anAIToolCall
			  message: 'Unknown tool: ' , anAIToolCall wireName ].
	anAIToolCall toolName: decl name.
	(decl requiresApproval and: [ self allowAllTools not ]) ifTrue: [
		toolApprovalBlock ifNil: [
			^ AIToolResult
				  deniedForCall: anAIToolCall
				  message:
				  'Tool ''' , decl name , ''' requires explicit user approval.' ].
		approvalStartMs := Time millisecondClockValue.
		approved := [
			            [ (toolApprovalBlock cull: anAIToolCall cull: decl) == true ]
				            on: Error
				            do: [ false ] ]
			            ensure: [
				            | approvalElapsedMs |
				            approvalElapsedMs := (Time millisecondClockValue - approvalStartMs) max: 0.
				            (deadlineBox notNil and: [ (deadlineBox at: 1) notNil ]) ifTrue: [
					            deadlineBox at: 1 put: (deadlineBox at: 1) + approvalElapsedMs ] ].
		approved ifFalse: [
			^ self isCancelRequested
				  ifTrue: [ AIToolResult cancelledBeforeExecutionFor: anAIToolCall ]
				  ifFalse: [
					  AIToolResult
						  deniedForCall: anAIToolCall
						  message:
						  'Tool ''' , decl name , ''' was denied by user approval policy.' ] ] ].
	self isCancelRequested ifTrue: [
		^ AIToolResult cancelledBeforeExecutionFor: anAIToolCall ].
	startMs := Time millisecondClockValue.
	trapToolErrors
		ifTrue: [
			[
				rawValue := decl handlerBlock
					            cull: anAIToolCall arguments
					            cull: anAIToolCall.
				result := AIToolResult forCall: anAIToolCall value: rawValue ]
				on: Error
				do: [ :ex |
					(ex isKindOf: AISessionBusyError) ifTrue: [ ex pass ].
					result := self isCancelRequested
						          ifTrue: [ AIToolResult cancelledInFlightFor: anAIToolCall ]
						          ifFalse: [
							          AIToolResult
								          errorForCall: anAIToolCall
								          message: ex class name , ': '
									          , (ex messageText ifNil: [ 'Tool failed' ]) ] ] ]
		ifFalse: [
			rawValue := decl handlerBlock
				            cull: anAIToolCall arguments
				            cull: anAIToolCall.
			result := AIToolResult forCall: anAIToolCall value: rawValue ].
	result durationMilliseconds:
		((Time millisecondClockValue - startMs) max: 0).
	^ result
]

{ #category : 'private' }
GeminiChatSession >> executeTurnWithPendingUserMessage: initialUserMessageOrNil cancelledTurnBox: cancelledTurnBox [

	| pendingUserMsg initialDeadlineMs deadlineBox roundResponses allToolCalls allToolResults roundCount deadlineError turnResult |
	pendingUserMsg := initialUserMessageOrNil.
	initialDeadlineMs := (turnDeadlineSeconds notNil and: [ turnDeadlineSeconds > 0 ])
		                     ifTrue: [
		                     Time millisecondClockValue + (turnDeadlineSeconds * 1000) asInteger ]
		                     ifFalse: [ nil ].
	deadlineBox := Array with: initialDeadlineMs.
	roundResponses := OrderedCollection new.
	allToolCalls := OrderedCollection new.
	allToolResults := OrderedCollection new.
	roundCount := 0.
	deadlineError := nil.
	turnResult := nil.

	[
		[ turnResult isNil ] whileTrue: [
			| currentMessages response calls resultsArray inFlightIndex |
			self isCancelRequested
				ifTrue: [
					turnResult := self
						              finalizeCancelledTurnWithUserMessage: initialUserMessageOrNil
						              responses: roundResponses
						              toolCalls: allToolCalls
						              toolResults: allToolResults
						              intoBox: cancelledTurnBox ]
				ifFalse: [
					self checkTurnDeadlineBox: deadlineBox.
					currentMessages := pendingUserMsg
						                   ifNil: [ history asArray ]
						                   ifNotNil: [ history asArray copyWith: pendingUserMsg ].
					response := self
						            requestRoundResponseForMessages: currentMessages
						            deadlineBox: deadlineBox.
					response
						ifNil: [
							turnResult := self
								              finalizeCancelledTurnWithUserMessage: initialUserMessageOrNil
								              responses: roundResponses
								              toolCalls: allToolCalls
								              toolResults: allToolResults
								              intoBox: cancelledTurnBox ]
						ifNotNil: [
							roundResponses add: response.
							onResponseBlock ifNotNil: [
								[ onResponseBlock cull: response cull: roundResponses size ]
									on: Error
									do: [ ] ].

							calls := response toolCalls.
							calls isEmpty
								ifTrue: [
									pendingUserMsg ifNotNil: [
										history add: pendingUserMsg.
										pendingUserMsg := nil ].
									history add: response message.
									turnResult := self
										              recordCompletedTurnWithUserMessage: initialUserMessageOrNil
										              finalResponse: response
										              responses: roundResponses
										              toolCalls: allToolCalls
										              toolResults: allToolResults ]
								ifFalse: [
									roundCount := roundCount + 1.
									roundCount > maxToolRounds ifTrue: [
										AIToolLoopLimitError
											signalForLimit: maxToolRounds
											roundsCompleted: roundCount - 1 ].

									resultsArray := Array new: calls size.
									inFlightIndex := nil.
									[
										1 to: calls size do: [ :i |
											(self isCancelRequested or: [ deadlineError notNil ]) ifFalse: [
												((deadlineBox at: 1) notNil and: [
													 Time millisecondClockValue > (deadlineBox at: 1) ])
													ifTrue: [
														deadlineError := 'GeminiChatSession turn exceeded turnDeadlineSeconds ('
														                 , turnDeadlineSeconds printString , ' s).' ]
													ifFalse: [
														| call decl res |
														call := calls at: i.
														decl := tools declarationForWireName: call wireName.
														inFlightIndex := i.
														res := self
															       executeSingleToolCall: call
															       roundIndex: roundCount
															       stepIndex: i
															       deadlineBox: deadlineBox.
														(self isCancelRequested and: [
															 res isError and: [ res wasCancelled not ] ]) ifTrue: [
															res := (AIToolResult cancelledInFlightFor: call)
																       durationMilliseconds: res durationMilliseconds;
																       yourself ].
														resultsArray at: i put: res.
														inFlightIndex := nil.
														onToolResultBlock ifNotNil: [
															[ onToolResultBlock cull: res cull: call cull: decl ]
																on: Error
																do: [ ] ]
														"Re-check deadline right after tool finishes in case a single tool exceeded turnDeadlineSeconds." ] ].
											(self isCancelRequested not and: [
												 deadlineError isNil and: [
													 (deadlineBox at: 1) notNil and: [
														 Time millisecondClockValue > (deadlineBox at: 1) ] ] ])
												ifTrue: [
													deadlineError := 'GeminiChatSession turn exceeded turnDeadlineSeconds ('
													                 , turnDeadlineSeconds printString , ' s).' ] ] ]
										ensure: [
											| toolResponseMsg |
											1 to: calls size do: [ :idx |
												(resultsArray at: idx) ifNil: [
													| fillResult fillCall fillDecl |
													fillCall := calls at: idx.
													fillDecl := tools declarationForWireName: fillCall wireName.
													fillCall
														roundIndex: roundCount;
														stepIndex: idx.
													fillDecl ifNotNil: [ fillCall toolName: fillDecl name ].
													fillResult := idx = inFlightIndex
														              ifTrue: [ AIToolResult cancelledInFlightFor: fillCall ]
														              ifFalse: [
															              deadlineError notNil
																              ifTrue: [
																	              AIToolResult
																		              errorForCall: fillCall
																		              message:
																		              'Skipped because turn deadline expired before execution.' ]
																              ifFalse: [
																	              AIToolResult cancelledBeforeExecutionFor: fillCall ] ].
													resultsArray at: idx put: fillResult.
													onToolResultBlock ifNotNil: [
														[ onToolResultBlock cull: fillResult cull: fillCall cull: fillDecl ]
															on: Error
															do: [ ] ] ] ].
											toolResponseMsg := GeminiChatMessage toolResults: resultsArray.
											pendingUserMsg ifNotNil: [
												history add: pendingUserMsg.
												pendingUserMsg := nil ].
											history add: response message.
											history add: toolResponseMsg.
											allToolCalls addAll: calls.
											allToolResults addAll: resultsArray ].

									deadlineError ifNotNil: [ AIError signal: deadlineError ].
									self isCancelRequested ifTrue: [
										turnResult := self
											              finalizeCancelledTurnWithUserMessage: initialUserMessageOrNil
											              responses: roundResponses
											              toolCalls: allToolCalls
											              toolResults: allToolResults
											              intoBox: cancelledTurnBox ] ] ] ] ] ]
		ifCurtailed: [
			(turnResult isNil and: [ self isCancelRequested ]) ifTrue: [
				self
					finalizeCancelledTurnWithUserMessage: initialUserMessageOrNil
					responses: roundResponses
					toolCalls: allToolCalls
					toolResults: allToolResults
					intoBox: cancelledTurnBox ] ].
	^ turnResult
]

{ #category : 'private' }
GeminiChatSession >> evaluateDeferredUiActionSafely: aValuable [

	aValuable ifNil: [ ^ self ].
	[ aValuable value ]
		on: Error
		do: [ :err |
			"Isolate unrelated deferred UI errors so they cannot abort an in-flight turn waiting on the UI process." ]
]

{ #category : 'private' }
GeminiChatSession >> finalizeCancelledTurnWithUserMessage: userMsgOrNil responses: roundResponses toolCalls: allToolCalls toolResults: allToolResults intoBox: cancelledTurnBoxOrNil [

	^ stateMutex critical: [
		  self
			  unlockedFinalizeCancelledTurnWithUserMessage: userMsgOrNil
			  responses: roundResponses
			  toolCalls: allToolCalls
			  toolResults: allToolResults
			  intoBox: cancelledTurnBoxOrNil ]
]

{ #category : 'private' }
GeminiChatSession >> unlockedFinalizeCancelledTurnWithUserMessage: userMsgOrNil responses: roundResponses toolCalls: allToolCalls toolResults: allToolResults intoBox: cancelledTurnBoxOrNil [

	| lastResp turn |
	(cancelledTurnBoxOrNil notNil and: [ (cancelledTurnBoxOrNil at: 1) notNil ])
		ifTrue: [ ^ cancelledTurnBoxOrNil at: 1 ].
	lastResp := roundResponses
		            ifEmpty: [ nil ]
		            ifNotEmpty: [ roundResponses last ].
	turn := GeminiChatTurn new
		        userMessage: userMsgOrNil;
		        finalMessage: (lastResp ifNotNil: [ lastResp message ]);
		        responses: roundResponses asArray;
		        toolCalls: allToolCalls asArray;
		        toolResults: allToolResults asArray;
		        finishReason: 'CANCELLED';
		        isTruncated: false;
		        isCancelled: true;
		        model: self model;
		        yourself.
	(turns includes: turn) ifFalse: [ turns add: turn ].
	cancelledTurnBoxOrNil ifNotNil: [ cancelledTurnBoxOrNil at: 1 put: turn ].
	^ turn
]

{ #category : 'accessing' }
GeminiChatSession >> history [

	^ history
]

{ #category : 'initialization' }
GeminiChatSession >> initialize [

	super initialize.
	client := nil.
	modelOverride := nil.
	systemInstruction := nil.
	history := OrderedCollection new.
	turns := OrderedCollection new.
	tools := AIToolRegistry new.
	toolCallingMode := nil.
	allowedFunctionNames := nil.
	temperatureOverride := nil.
	maxOutputTokensOverride := nil.
	thinkingLevelOverride := nil.
	allowAllTools := false.
	toolApprovalBlock := nil.
	trapToolErrors := true.
	maxToolRounds := 15.
	maxMalformedRetries := 1.
	turnDeadlineSeconds := 300.
	maxToolOutputCharacters := 32000.
	retainRecentToolMediaTurns := 2.
	isBusy := false.
	cancelRequested := false.
	activeTurnToken := nil.
	activeTurnWorker := nil.
	stateMutex := Mutex new
]

{ #category : 'testing' }
GeminiChatSession >> isBusy [

	^ stateMutex critical: [ isBusy == true ]
]

{ #category : 'testing' }
GeminiChatSession >> isCancelRequested [

	^ stateMutex critical: [ cancelRequested == true ]
]

{ #category : 'accessing' }
GeminiChatSession >> maxMalformedRetries [

	^ maxMalformedRetries
]

{ #category : 'accessing' }
GeminiChatSession >> maxMalformedRetries: anInteger [

	maxMalformedRetries := anInteger max: 0
]

{ #category : 'accessing' }
GeminiChatSession >> maxOutputTokens [

	^ maxOutputTokensOverride ifNil: [ self client maxOutputTokens ]
]

{ #category : 'accessing' }
GeminiChatSession >> maxOutputTokens: anIntegerOrNil [

	maxOutputTokensOverride := anIntegerOrNil
]

{ #category : 'accessing' }
GeminiChatSession >> maxToolOutputCharacters [

	^ maxToolOutputCharacters
]

{ #category : 'accessing' }
GeminiChatSession >> maxToolOutputCharacters: anIntegerOrNil [

	maxToolOutputCharacters := anIntegerOrNil
]

{ #category : 'accessing' }
GeminiChatSession >> maxToolRounds [

	^ maxToolRounds
]

{ #category : 'accessing' }
GeminiChatSession >> maxToolRounds: anInteger [

	maxToolRounds := anInteger
]

{ #category : 'accessing' }
GeminiChatSession >> model [

	^ modelOverride ifNil: [ self client model ]
]

{ #category : 'accessing' }
GeminiChatSession >> model: aModelString [

	modelOverride := aModelString
]

{ #category : 'accessing - callbacks' }
GeminiChatSession >> onResponseBlock [

	^ onResponseBlock
]

{ #category : 'accessing - callbacks' }
GeminiChatSession >> onResponseBlock: aBlockOrNil [

	onResponseBlock := aBlockOrNil
]

{ #category : 'accessing - callbacks' }
GeminiChatSession >> onToolCallStartBlock [

	^ onToolCallStartBlock
]

{ #category : 'accessing - callbacks' }
GeminiChatSession >> onToolCallStartBlock: aBlockOrNil [

	onToolCallStartBlock := aBlockOrNil
]

{ #category : 'accessing - callbacks' }
GeminiChatSession >> onToolResultBlock [

	^ onToolResultBlock
]

{ #category : 'accessing - callbacks' }
GeminiChatSession >> onToolResultBlock: aBlockOrNil [

	onToolResultBlock := aBlockOrNil
]

{ #category : 'printing' }
GeminiChatSession >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: self model;
		nextPutAll: ' messages=';
		print: history size;
		nextPutAll: ' tools=';
		print: tools size;
		nextPut: $)
]

{ #category : 'private' }
GeminiChatSession >> pumpDeferredActionsFromQueue: aQueue [

	| nextAction |
	(aQueue notNil and: [ aQueue respondsTo: #nextOrNil ]) ifFalse: [ ^ false ].
	[ (nextAction := aQueue nextOrNil) notNil ] whileTrue: [
		self evaluateDeferredUiActionSafely: nextAction ].
	^ true
]

{ #category : 'private' }
GeminiChatSession >> pumpDeferredActionsFromWorld: aWorld [

	| ws |
	aWorld ifNil: [ ^ self ].
	(aWorld respondsTo: #worldState) ifTrue: [
		ws := [ aWorld worldState ] on: Error do: [ nil ].
		(ws notNil and: [ ws respondsTo: #deferredUIMessages ]) ifTrue: [
			(self pumpDeferredActionsFromQueue:
				 ([ ws deferredUIMessages ] on: Error do: [ nil ])) ifTrue: [
				^ self ] ].
		(ws notNil and: [ ws respondsTo: #runStepMethodsIn: ]) ifTrue: [
			[ ws runStepMethodsIn: aWorld ] on: Error do: [ ].
			^ self ] ].
	(aWorld respondsTo: #runStepMethods) ifTrue: [
		[ aWorld runStepMethods ] on: Error do: [ ] ]
]

{ #category : 'private' }
GeminiChatSession >> pumpUiDeferredActionsSafely [
	"Drain pending `UIManager default defer:` actions while `sendTurn:` is waiting on the active UI process across Pharo 12 and Pharo 15 without processing mouse/keyboard events or triggering deprecations."

	| uiMgr currentWorld globalWorld |
	uiMgr := [ UIManager default ] on: Error do: [ nil ].
	uiMgr ifNil: [ ^ self ].
	(uiMgr respondsTo: #deferredUIMessages) ifTrue: [
		self pumpDeferredActionsFromQueue:
			([ uiMgr deferredUIMessages ] on: Error do: [ nil ]) ].
	currentWorld := (uiMgr respondsTo: #currentWorld)
		                ifTrue: [ [ uiMgr currentWorld ] on: Error do: [ nil ] ]
		                ifFalse: [ nil ].
	globalWorld := Smalltalk globals at: #World ifAbsent: [ nil ].
	self pumpDeferredActionsFromWorld: currentWorld.
	(globalWorld notNil and: [ globalWorld ~~ currentWorld ]) ifTrue: [
		self pumpDeferredActionsFromWorld: globalWorld ]
]

{ #category : 'private' }
GeminiChatSession >> recordCompletedTurnWithUserMessage: userMsgOrNil finalResponse: finalResponse responses: roundResponses toolCalls: allToolCalls toolResults: allToolResults [

	| turn |
	turn := GeminiChatTurn new
		        userMessage: userMsgOrNil;
		        finalMessage: finalResponse message;
		        responses: roundResponses asArray;
		        toolCalls: allToolCalls asArray;
		        toolResults: allToolResults asArray;
		        finishReason: finalResponse finishReason;
		        isTruncated: finalResponse isTruncated;
		        isCancelled: false;
		        model: self model;
		        yourself.
	stateMutex critical: [
		(turns includes: turn) ifFalse: [ turns add: turn ] ].
	^ turn
]

{ #category : 'private' }
GeminiChatSession >> requestRoundResponseForMessages: messagesArray deadlineBox: deadlineBox [

	| attempts payload |
	attempts := 0.
	[
		self checkTurnDeadlineBox: deadlineBox.
		self isCancelRequested ifTrue: [ ^ nil ].
		payload := self encodePayloadForMessages: messagesArray.
		[
			^ self client
				  sendChatPayload: payload
				  modelName: self model
				  toolRegistry: tools ]
			on: AIMalformedFunctionCallError
			do: [ :err |
				self isCancelRequested ifTrue: [ ^ nil ].
				attempts < maxMalformedRetries ifFalse: [ err pass ].
				attempts := attempts + 1 ] ] repeat
]

{ #category : 'accessing' }
GeminiChatSession >> retainRecentToolMediaTurns [

	^ retainRecentToolMediaTurns
]

{ #category : 'accessing' }
GeminiChatSession >> retainRecentToolMediaTurns: anIntegerOrNil [

	retainRecentToolMediaTurns := anIntegerOrNil
]

{ #category : 'sending' }
GeminiChatSession >> retryLastRound [
	"Resume `:generateContent` directly from `history` when a previous turn failed or was interrupted after committing a user/functionResponse message."

	^ self
		  runIsolatedTurnWithUserInputBlock: [
			  (history isEmpty or: [ history last isUserMessage not ]) ifTrue: [
				  AIValidationError signal:
					  'retryLastRound requires a non-empty history ending with a user or functionResponse message.' ].
			  nil ]
]

{ #category : 'private' }
GeminiChatSession >> runIsolatedTurnWithUserInputBlock: userMessageBuilderBlock [
	"Execute a turn inside a dedicated internal worker Process so external `session cancel` never terminates the caller's Process or races with subsequent caller code (H3 & L5)."

	| turnDone allSettled resultBox errorBox cancelledTurnBox userMsgBox turnState worker |
	turnDone := Semaphore new.
	allSettled := Semaphore new.
	resultBox := Array new: 1.
	errorBox := Array new: 1.
	cancelledTurnBox := Array new: 1.
	userMsgBox := Array new: 1.
	turnState := nil.
	worker := nil.
	[
		stateMutex critical: [
			isBusy ifTrue: [
				AISessionBusyError signal:
					'GeminiChatSession is already executing a turn; concurrent or re-entrant sendTurn: is not permitted.' ].
			isBusy := true.
			cancelRequested := false.
			turnState := IdentityDictionary new
				             at: #workerDone put: false;
				             at: #workerResumed put: false;
				             at: #cancellingCount put: 0;
				             at: #cancelRequested put: false;
				             at: #turnDoneSem put: turnDone;
				             at: #allSettledSem put: allSettled;
				             at: #resultBox put: resultBox;
				             at: #cancelledTurnBox put: cancelledTurnBox;
				             at: #userMsgBox put: userMsgBox;
				             yourself.
			worker := [
				          [
					          [
						          | userMsg |
						          userMsg := userMessageBuilderBlock value.
						          userMsgBox at: 1 put: userMsg.
						          resultBox
							          at: 1
							          put: (self
									           executeTurnWithPendingUserMessage: userMsg
									           cancelledTurnBox: cancelledTurnBox) ]
						          on: Error , Halt
						          do: [ :ex | errorBox at: 1 put: ex ] ]
					          ensure: [
						          ((turnState at: #cancelRequested) == true and: [
							           (resultBox at: 1) isNil and: [
								           (cancelledTurnBox at: 1) isNil ] ]) ifTrue: [
							          self
								          finalizeCancelledTurnWithUserMessage: (userMsgBox at: 1)
								          responses: #(  )
								          toolCalls: #(  )
								          toolResults: #(  )
								          intoBox: cancelledTurnBox ].
						          stateMutex critical: [
							          turnState at: #workerDone put: true.
							          (turnState at: #cancellingCount) <= 0 ifTrue: [
								          activeTurnToken == turnState ifTrue: [
									          isBusy := false.
									          cancelRequested := false.
									          activeTurnToken := nil.
									          activeTurnWorker := nil ].
								          allSettled signal ] ].
						          turnDone signal ] ] newProcess.
			worker
				priority: Processor activePriority;
				name: 'GeminiChatSession Turn Worker'.
			turnState at: #worker put: worker.
			activeTurnToken := turnState.
			activeTurnWorker := worker ].
		[
			turnState at: #workerResumed put: true.
			worker resume.
			self waitForTurnCompletionOn: turnDone.
			self waitForTurnCompletionOn: allSettled ]
			ifCurtailed: [
				self cancelTurnToken: turnState.
				turnDone waitTimeoutMilliseconds: 500 ] ]
		ensure: [
			turnState ifNotNil: [
				(stateMutex critical: [ activeTurnToken == turnState ]) ifTrue: [
					(turnState at: #workerResumed)
						ifTrue: [
							self cancelTurnToken: turnState.
							turnDone waitTimeoutMilliseconds: 500 ]
						ifFalse: [
							stateMutex critical: [
								turnState at: #workerDone put: true.
								(turnState at: #cancellingCount) <= 0 ifTrue: [
									activeTurnToken == turnState ifTrue: [
										isBusy := false.
										cancelRequested := false.
										activeTurnToken := nil.
										activeTurnWorker := nil ].
									allSettled signal ] ] ] ] ] ].
	((turnState at: #cancelRequested) == true and: [
		 ((errorBox at: 1) isKindOf: AISessionBusyError) not ]) ifTrue: [
		| settledTurn |
		settledTurn := (resultBox at: 1) ifNil: [
			               (cancelledTurnBox at: 1) ifNil: [
				               self
					               finalizeCancelledTurnWithUserMessage: (userMsgBox at: 1)
					               responses: #(  )
					               toolCalls: #(  )
					               toolResults: #(  )
					               intoBox: cancelledTurnBox ] ].
		stateMutex critical: [
			(turns includes: settledTurn) ifFalse: [ turns add: settledTurn ] ].
		^ settledTurn ].
	(errorBox at: 1) ifNotNil: [ :err | err copy signal ].
	^ resultBox at: 1
]

{ #category : 'private' }
GeminiChatSession >> waitForTurnCompletionOn: aSemaphore [

	| uiProc |
	uiProc := [ UIManager default uiProcess ] on: Error do: [ nil ].
	Processor activeProcess == uiProc ifFalse: [
		aSemaphore wait.
		^ self ].
	[ aSemaphore waitTimeoutMilliseconds: 10 ] whileTrue: [
		self pumpUiDeferredActionsSafely ]
]

{ #category : 'sending' }
GeminiChatSession >> send: anInput [

	^ (self sendTurn: anInput) text
]

{ #category : 'sending' }
GeminiChatSession >> sendTurn: anInput [

	^ self
		  runIsolatedTurnWithUserInputBlock: [
			  GeminiChatMessage
				  userInput: anInput
				  contentCodec: self client wireCodec contentCodec ]
]

{ #category : 'accessing' }
GeminiChatSession >> systemInstruction [

	^ systemInstruction
]

{ #category : 'accessing' }
GeminiChatSession >> systemInstruction: aStringOrNil [

	systemInstruction := aStringOrNil
]

{ #category : 'accessing' }
GeminiChatSession >> temperature [

	^ temperatureOverride ifNil: [ self client temperature ]
]

{ #category : 'accessing' }
GeminiChatSession >> temperature: aFloatOrNil [

	temperatureOverride := aFloatOrNil
]

{ #category : 'accessing' }
GeminiChatSession >> thinkingLevel [

	^ thinkingLevelOverride ifNil: [ self client thinkingLevel ]
]

{ #category : 'accessing' }
GeminiChatSession >> thinkingLevel: aStringOrSymbolOrNil [

	thinkingLevelOverride := aStringOrSymbolOrNil
]

{ #category : 'accessing' }
GeminiChatSession >> toolApprovalBlock [

	^ toolApprovalBlock
]

{ #category : 'accessing' }
GeminiChatSession >> toolApprovalBlock: aTwoArgBlockOrNil [

	toolApprovalBlock := aTwoArgBlockOrNil
]

{ #category : 'accessing' }
GeminiChatSession >> toolCallingMode [

	^ toolCallingMode
]

{ #category : 'accessing' }
GeminiChatSession >> toolCallingMode: aModeStringOrNil [

	toolCallingMode := aModeStringOrNil
]

{ #category : 'accessing' }
GeminiChatSession >> tools [

	^ tools
]

{ #category : 'accessing' }
GeminiChatSession >> tools: anAIToolRegistry [

	tools := anAIToolRegistry
]

{ #category : 'accessing' }
GeminiChatSession >> totalUsage [

	^ GeminiChatTurn aggregateUsageFromUsages:
		  (turns collect: [ :turn | turn usage ])
]

{ #category : 'accessing' }
GeminiChatSession >> trapToolErrors [

	^ trapToolErrors == true
]

{ #category : 'accessing' }
GeminiChatSession >> trapToolErrors: aBoolean [

	trapToolErrors := aBoolean == true
]

{ #category : 'accessing' }
GeminiChatSession >> turnDeadlineSeconds [

	^ turnDeadlineSeconds
]

{ #category : 'accessing' }
GeminiChatSession >> turnDeadlineSeconds: aNumberOrNil [

	turnDeadlineSeconds := aNumberOrNil
]

{ #category : 'accessing' }
GeminiChatSession >> turns [

	^ turns
]
