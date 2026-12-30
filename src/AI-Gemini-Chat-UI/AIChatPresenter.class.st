"
I am a Spec2 interactive presenter for conversing with Google Gemini (`:generateContent`) and orchestrating live in-image Pharo MCP tools across Pharo 12–15.

Security, Concurrency & Cross-Version Spec2 Invariants:
- **Zero modal `UIManager confirm:`**: pending mutating or privacy-sensitive tool invocations display an inline non-modal approval bar with full JSON arguments / Smalltalk source preview and `Approve` / `Deny` buttons synchronized via a `Semaphore` (accepting ONLY strict `approvalDecision == true`, and auto-denying on `Deny`, `Stop`, window close via `aWindowPresenter whenClosedDo:`, or timeout).
- **Injectable `uiScheduler`**: defaults to `UIManager default defer:` (guarded so late callbacks after window close are safe no-ops) and supports deterministic queued UI schedulers in headless unit tests.
- **Honest profile labels**: `#development` and `#full` both state explicitly that they can run arbitrary Smalltalk code, and `Require approval` defaults to checked (`true`).
- **Model-switch hygiene**: changing the model name when `session history` is non-empty resets the session so `thoughtSignature` tokens from one Gemini model are never replayed to another model.
"
Class {
	#name : 'AIChatPresenter',
	#superclass : 'SpPresenter',
	#instVars : [
		'session',
		'ownsSession',
		'previousSessionCallbacks',
		'uiScheduler',
		'isDisposed',
		'workerProcess',
		'pendingApprovalRequest',
		'displayedApprovalRequest',
		'approvalTimeoutSeconds',
		'selectedProfile',
		'toolCallLog',
		'lastErrorMessage',
		'suppressControlEvents',
		'modelInput',
		'modelPresetDropList',
		'profileDropList',
		'requireApprovalCheckBox',
		'clearButton',
		'inspectButton',
		'stopButton',
		'statusLabel',
		'usageLabel',
		'transcriptText',
		'toolCallsTable',
		'toolDetailText',
		'approvalBannerLabel',
		'approvalPreviewText',
		'approveButton',
		'denyButton',
		'promptInput',
		'sendButton'
	],
	#category : 'AI-Gemini-Chat-UI',
	#package : 'AI-Gemini-Chat-UI'
}

{ #category : 'profiles' }
AIChatPresenter class >> availableProfiles [

	^ #( #none #readOnly #development #full )
]

{ #category : 'profiles' }
AIChatPresenter class >> defaultProfile [

	^ (Smalltalk globals includesKey: #MCPPharoServer)
		  ifTrue: [ #development ]
		  ifFalse: [ #none ]
]

{ #category : 'profiles' }
AIChatPresenter class >> labelForProfile: aProfileSymbol [

	aProfileSymbol == #none ifTrue: [ ^ 'No MCP Tools (Chat Only)' ].
	aProfileSymbol == #readOnly ifTrue: [
		^ 'Live Pharo #readOnly (Safe Introspection)' ].
	aProfileSymbol == #development ifTrue: [
		^ 'Live Pharo #development (Can Run Any Code)' ].
	aProfileSymbol == #full ifTrue: [
		^ 'Live Pharo #full (Eval/Inspect - Can Run Any Code)' ].
	^ aProfileSymbol asString
]

{ #category : 'world menu' }
AIChatPresenter class >> menuCommandOn: aBuilder [

	<worldMenu>
	(aBuilder item: #'Gemini Live Image Chat')
		parent: #Tools;
		order: 494;
		action: [ self open ];
		help: 'Chat with Gemini and run consent-gated live Pharo introspection, search, compilation, SUnit test, and screenshot MCP tools.'
]

{ #category : 'constants' }
AIChatPresenter class >> modelPresets [

	^ #( 'gemini-3.5-flash-lite' 'gemini-3-flash-preview'
	     'gemini-3.1-pro-preview' )
]

{ #category : 'instance creation' }
AIChatPresenter class >> on: aGeminiChatSession [

	^ self basicNew
		  presetSession: aGeminiChatSession;
		  initialize;
		  yourself
]

{ #category : 'opening' }
AIChatPresenter class >> open [

	<script>
	^ self new open
]

{ #category : 'actions - configuration' }
AIChatPresenter >> applyModelName: aModelString [

	| trimmed hadHistory |
	trimmed := (aModelString ifNil: [ '' ]) asString trimBoth.
	trimmed isEmpty ifTrue: [ ^ self ].
	trimmed = self session model ifTrue: [ ^ self ].
	self session isBusy ifTrue: [ self stopActiveTurn ].
	hadHistory := self session history notEmpty.
	hadHistory ifTrue: [
		self session clearHistory.
		toolCallLog ifNotNil: [ toolCallLog removeAll ].
		lastErrorMessage := nil ].
	self session model: trimmed.
	statusLabel ifNotNil: [
		statusLabel label: (hadHistory
				 ifTrue: [ 'Switched model to ' , trimmed , ' (history cleared)' ]
				 ifFalse: [ 'Model: ' , trimmed ]) ].
	suppressControlEvents := true.
	[
		modelInput ifNotNil: [ modelInput text: trimmed ].
		(modelPresetDropList notNil and: [
			 self class modelPresets includes: trimmed ]) ifTrue: [
			modelPresetDropList selectItem: trimmed ] ]
		ensure: [ suppressControlEvents := false ].
	self refreshTranscriptAndTools
]

{ #category : 'actions - configuration' }
AIChatPresenter >> applyProfile: aProfileSymbol [

	selectedProfile == aProfileSymbol ifTrue: [ ^ self ].
	self session isBusy ifTrue: [ self stopActiveTurn ].
	self configureLivePharoProfileOnCurrentSession: aProfileSymbol.
	suppressControlEvents := true.
	[
		profileDropList ifNotNil: [ profileDropList selectItem: selectedProfile ] ]
		ensure: [ suppressControlEvents := false ].
	statusLabel ifNotNil: [
		statusLabel label: 'Tools: ' , (self class labelForProfile: selectedProfile) ].
	self refreshTranscriptAndTools
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> approvalBannerLabel [

	^ approvalBannerLabel
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> approvalPreviewText [

	^ approvalPreviewText
]

{ #category : 'accessing' }
AIChatPresenter >> approvalTimeoutSeconds [

	^ approvalTimeoutSeconds
]

{ #category : 'accessing' }
AIChatPresenter >> approvalTimeoutSeconds: aNumber [

	approvalTimeoutSeconds := aNumber
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> approveButton [

	^ approveButton
]

{ #category : 'actions - approval' }
AIChatPresenter >> approvePendingTool [

	| req |
	req := displayedApprovalRequest.
	(req notNil and: [
		 pendingApprovalRequest == req and: [ (req at: #resolved) not ] ])
		ifFalse: [ ^ self ].
	req
		at: #decision put: true;
		at: #resolved put: true.
	displayedApprovalRequest := nil.
	approveButton ifNotNil: [ approveButton enabled: false ].
	denyButton ifNotNil: [ denyButton enabled: false ].
	(req at: #semaphore) signal
]

{ #category : 'private' }
AIChatPresenter >> attachCallbacksToSession: aGeminiChatSession [

	aGeminiChatSession
		allowAllTools: (requireApprovalCheckBox
				 ifNil: [ false ]
				 ifNotNil: [ requireApprovalCheckBox state not ]);
		toolApprovalBlock: [ :call :decl |
			self requestInlineApprovalForCall: call declaration: decl ];
		onResponseBlock: [ :resp :roundIdx |
			self scheduleOnUI: [ self handleRoundResponse: resp round: roundIdx ] ];
		onToolCallStartBlock: [ :call :decl |
			self scheduleOnUI: [ self handleToolCallStarted: call declaration: decl ] ];
		onToolResultBlock: [ :result :call :decl |
			self scheduleOnUI: [
				self handleToolCallFinished: result call: call declaration: decl ] ]
]

{ #category : 'private - approval' }
AIChatPresenter >> cancelPendingApprovalRequest [

	| req |
	req := pendingApprovalRequest.
	displayedApprovalRequest := nil.
	pendingApprovalRequest := nil.
	(req notNil and: [ (req at: #resolved) not ]) ifTrue: [
		req
			at: #decision put: false;
			at: #resolved put: true.
		(req at: #semaphore) signal ]
]

{ #category : 'testing' }
AIChatPresenter >> canUpdateUI [

	isDisposed == true ifTrue: [ ^ false ].
	^ [
		  (self respondsTo: #hasWindow)
			  ifTrue: [ self hasWindow not or: [ self window isOpen ] ]
			  ifFalse: [ true ] ]
		  on: Error
		  do: [ isDisposed ~= true ]
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> clearButton [

	^ clearButton
]

{ #category : 'actions' }
AIChatPresenter >> clearConversation [

	self session isBusy ifTrue: [ self stopActiveTurn ].
	self session clearHistory.
	toolCallLog removeAll.
	lastErrorMessage := nil.
	self clearPendingApprovalUI.
	statusLabel label: 'Ready'.
	self refreshTranscriptAndTools
]

{ #category : 'private' }
AIChatPresenter >> clearPendingApprovalUI [

	self hasPendingApproval ifTrue: [ ^ self ].
	displayedApprovalRequest := nil.
	approvalBannerLabel ifNotNil: [
		approvalBannerLabel label: 'Idle - no pending tool approval' ].
	approvalPreviewText ifNotNil: [
		approvalPreviewText text: 'No tool call is currently awaiting user approval.' ].
	approveButton ifNotNil: [ approveButton enabled: false ].
	denyButton ifNotNil: [ denyButton enabled: false ]
]

{ #category : 'layout' }
AIChatPresenter >> defaultLayout [

	^ SpBoxLayout newTopToBottom
		  spacing: 6;
		  add: (SpBoxLayout newLeftToRight
				   spacing: 6;
				   vAlignCenter;
				   add: (self newLabel label: 'Model:') expand: false;
				   add: modelInput withConstraints: [ :c | c width: 155; height: 28 ];
				   add: modelPresetDropList withConstraints: [ :c | c width: 170; height: 28 ];
				   add: (self newLabel label: 'Tools:') expand: false;
				   add: profileDropList withConstraints: [ :c | c width: 325; height: 28 ];
				   add: requireApprovalCheckBox withConstraints: [ :c | c width: 140; height: 28 ];
				   yourself)
		  height: 32;
		  add: (SpBoxLayout newLeftToRight
				   spacing: 8;
				   vAlignCenter;
				   add: statusLabel;
				   add: usageLabel expand: false;
				   add: clearButton withConstraints: [ :c | c width: 68; height: 28 ];
				   add: inspectButton withConstraints: [ :c | c width: 74; height: 28 ];
				   add: stopButton withConstraints: [ :c | c width: 68; height: 28 ];
				   yourself)
		  height: 32;
		  add: transcriptText;
		  add: (self newLabel label: 'Live Tool Calls (select row for arguments & output JSON):')
		  height: 22;
		  add: (SpBoxLayout newLeftToRight
				   spacing: 6;
				   add: toolCallsTable;
				   add: toolDetailText;
				   yourself)
		  height: 170;
		  add: (SpBoxLayout newTopToBottom
				   spacing: 4;
				   add: (SpBoxLayout newLeftToRight
						    spacing: 6;
						    vAlignCenter;
						    add: approvalBannerLabel;
						    add: approveButton withConstraints: [ :c | c width: 88; height: 28 ];
						    add: denyButton withConstraints: [ :c | c width: 88; height: 28 ];
						    yourself)
				   height: 32;
				   add: approvalPreviewText height: 118;
				   yourself)
		  height: 156;
		  add: (SpBoxLayout newLeftToRight
				   spacing: 6;
				   vAlignCenter;
				   add: promptInput;
				   add: sendButton withConstraints: [ :c | c width: 88; height: 34 ];
				   yourself)
		  height: 52;
		  yourself
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> denyButton [

	^ denyButton
]

{ #category : 'actions - approval' }
AIChatPresenter >> denyPendingTool [

	| req |
	req := displayedApprovalRequest.
	(req notNil and: [
		 pendingApprovalRequest == req and: [ (req at: #resolved) not ] ])
		ifFalse: [ ^ self ].
	req
		at: #decision put: false;
		at: #resolved put: true.
	displayedApprovalRequest := nil.
	approveButton ifNotNil: [ approveButton enabled: false ].
	denyButton ifNotNil: [ denyButton enabled: false ].
	(req at: #semaphore) signal
]

{ #category : 'private' }
AIChatPresenter >> detachOrCloseCurrentSession [

	session ifNil: [ ^ self ].
	[ session isBusy ifTrue: [ session cancel ] ] on: Error do: [ ].
	self ownsSession
		ifTrue: [ [ session close ] on: Error do: [ ] ]
		ifFalse: [
			previousSessionCallbacks ifNotNil: [ :saved |
				session
					allowAllTools: (saved at: #allowAllTools);
					toolApprovalBlock: (saved at: #toolApprovalBlock);
					onResponseBlock: (saved at: #onResponseBlock);
					onToolCallStartBlock: (saved at: #onToolCallStartBlock);
					onToolResultBlock: (saved at: #onToolResultBlock) ] ]
]

{ #category : 'private - formatting' }
AIChatPresenter >> formatApprovalPreviewForCall: anAIToolCall declaration: anAIToolDeclaration [

	| sanitizedArgs desc maxDescLen |
	sanitizedArgs := AIJsonValueSanitizer sanitizeForJsonEncoding:
		                 (anAIToolCall arguments ifNil: [ OrderedDictionary new ]).
	desc := (anAIToolDeclaration description ifNil: [ '' ]) asString trimBoth.
	maxDescLen := 400.
	^ String streamContents: [ :stream |
		  stream
			  nextPutAll: 'Tool: ';
			  nextPutAll: anAIToolDeclaration name.
		  (anAIToolCall wireName notNil and: [
			   anAIToolCall wireName ~= anAIToolDeclaration name ]) ifTrue: [
			  stream
				  nextPutAll: ' [wire: ';
				  nextPutAll: anAIToolCall wireName;
				  nextPut: $] ].
		  stream
			  nextPutAll: ' | Source: ';
			  nextPutAll: (anAIToolDeclaration sourceName ifNil: [ 'local' ]);
			  nextPutAll: (self securityWarningSuffixFor: anAIToolDeclaration);
			  lf.
		  (sanitizedArgs isDictionary and: [ sanitizedArgs notEmpty ])
			  ifFalse: [
				  stream
					  nextPutAll: 'Arguments: (none)';
					  lf ]
			  ifTrue: [
				  stream
					  nextPutAll: 'Arguments (';
					  print: sanitizedArgs size;
					  nextPutAll: '):';
					  lf.
				  sanitizedArgs keysAndValuesDo: [ :key :val |
					  | safeKey renderedVal valLines |
					  safeKey := (((key asString copyReplaceAll: String crlf with: ' ')
						               copyReplaceAll: String cr
						               with: ' ') copyReplaceAll: String lf with: ' ').
					  renderedVal := val isString
						                 ifTrue: [ val ]
						                 ifFalse: [ STONJSON toString: val ].
					  valLines := renderedVal lines.
					  stream
						  nextPutAll: '[arg: ';
						  nextPutAll: safeKey;
						  nextPut: $];
						  lf.
					  valLines isEmpty
						  ifTrue: [
							  stream
								  nextPutAll: '    ';
								  lf ]
						  ifFalse: [
							  valLines do: [ :line |
								  stream
									  nextPutAll: '    ';
									  nextPutAll: line;
									  lf ] ] ] ].
		  desc notEmpty ifTrue: [
			  stream
				  nextPutAll: '--- Tool Description (untrusted metadata) ---';
				  lf;
				  nextPutAll: (desc size > maxDescLen
						   ifTrue: [ (desc first: maxDescLen) , '...' ]
						   ifFalse: [ desc ]) ] ]
]

{ #category : 'private - formatting' }
AIChatPresenter >> formatToolDetailForEntry: entryDict [

	| call res |
	entryDict ifNil: [ ^ 'Select a tool call above to inspect full JSON arguments and output.' ].
	call := entryDict at: #call.
	res := entryDict at: #result ifAbsent: [ nil ].
	^ String streamContents: [ :stream |
		  stream
			  nextPutAll: 'Tool: ';
			  nextPutAll: call toolName;
			  nextPutAll: ' (round ';
			  print: (entryDict at: #round);
			  nextPutAll: ', wire=';
			  nextPutAll: call wireName;
			  nextPut: $);
			  lf;
			  nextPutAll: 'Arguments: ';
			  nextPutAll: (STONJSON toString:
						   (AIJsonValueSanitizer sanitizeForJsonEncoding: call arguments));
			  lf.
		  res
			  ifNil: [ stream nextPutAll: 'Status: In progress...' ]
			  ifNotNil: [
				  stream
					  nextPutAll: 'Duration: ';
					  print: res durationMilliseconds;
					  nextPutAll: ' ms';
					  lf;
					  nextPutAll: 'Output: ';
					  nextPutAll: (STONJSON toString:
								   (AIJsonValueSanitizer sanitizeForJsonEncoding: res output)).
				  res hasMediaBlocks ifTrue: [
					  stream
						  lf;
						  nextPutAll: 'Media Attachments: ';
						  print: res mediaBlocks size;
						  nextPutAll: ' (';
						  nextPutAll:
							  (', ' join: (res mediaBlocks collect: [ :m | m mimeType asString ]));
						  nextPut: $) ] ] ]
]

{ #category : 'private - formatting' }
AIChatPresenter >> formatTranscriptText [

	| msgs |
	msgs := self session history.
	(msgs isEmpty and: [ lastErrorMessage isNil ]) ifTrue: [
		^ 'Ready. Enter a prompt below to converse with Gemini (' , self session model
		  , ').' ].
	^ String streamContents: [ :stream |
		  msgs do: [ :msg |
			  msg isToolResponseMessage
				  ifTrue: [
					  msg toolResults do: [ :res |
						  stream
							  nextPutAll: '[Tool Result -> ';
							  nextPutAll: (res toolCall
									   ifNil: [ 'tool' ]
									   ifNotNil: [ :c | c toolName ]);
							  nextPutAll: (res isError ifTrue: [ ' (ERROR)] ' ] ifFalse: [ '] ' ]);
							  nextPutAll: res summaryText;
							  lf;
							  lf ] ]
				  ifFalse: [
					  msg isUserMessage
						  ifTrue: [
							  stream
								  nextPutAll: 'You: ';
								  nextPutAll: msg text;
								  lf;
								  lf ]
						  ifFalse: [
							  msg hasToolCalls ifTrue: [
								  stream
									  nextPutAll: 'Gemini [calling ';
									  nextPutAll:
										  (', ' join: (msg toolCalls collect: [ :c | c toolName ]));
									  nextPutAll: ']';
									  lf ].
							  msg text ifNotEmpty: [ :answer |
								  stream
									  nextPutAll: 'Gemini: ';
									  nextPutAll: answer;
									  lf ].
							  stream lf ] ] ].
		  lastErrorMessage ifNotNil: [ :err |
			  stream
				  nextPutAll: '[Error] ';
				  nextPutAll: err;
				  lf ] ]
]

{ #category : 'private - events' }
AIChatPresenter >> handleRoundResponse: aGeminiChatResponse round: roundInteger [

	statusLabel label: (aGeminiChatResponse hasToolCalls
			 ifTrue: [
				 'Round ' , roundInteger printString , ': running '
				 , aGeminiChatResponse toolCalls size printString , ' tool call(s)...' ]
			 ifFalse: [ 'Received response (' , aGeminiChatResponse finishReason , ')' ]).
	self updateUsageLabelFromResponse: aGeminiChatResponse
]

{ #category : 'private - events' }
AIChatPresenter >> handleToolCallFinished: anAIToolResult call: anAIToolCall declaration: declOrNil [

	| entry |
	entry := toolCallLog
		         detect: [ :item | (item at: #call) == anAIToolCall ]
		         ifNone: [
			         | added |
			         added := OrderedDictionary new
				                  at: #index put: toolCallLog size + 1;
				                  at: #round put: anAIToolCall roundIndex;
				                  at: #call put: anAIToolCall;
				                  at: #declaration put: declOrNil;
				                  yourself.
			         toolCallLog add: added.
			         added ].
	entry
		at: #result put: anAIToolResult;
		at: #status
		put: (GeminiChatStatusPillRenderer statusSymbolForToolResult: anAIToolResult).
	toolCallsTable items: toolCallLog asArray.
	toolDetailText text: (self formatToolDetailForEntry: entry)
]

{ #category : 'private - events' }
AIChatPresenter >> handleToolCallStarted: anAIToolCall declaration: declOrNil [

	| status entry |
	status := (declOrNil notNil and: [ declOrNil isReadOnly ])
		          ifTrue: [ #read ]
		          ifFalse: [ #exec ].
	entry := OrderedDictionary new
		         at: #index put: toolCallLog size + 1;
		         at: #round put: anAIToolCall roundIndex;
		         at: #call put: anAIToolCall;
		         at: #declaration put: declOrNil;
		         at: #result put: nil;
		         at: #status put: status;
		         yourself.
	toolCallLog add: entry.
	toolCallsTable items: toolCallLog asArray.
	statusLabel label: 'Tool #' , (entry at: #index) printString , ': '
		, anAIToolCall toolName
]

{ #category : 'lifecycle' }
AIChatPresenter >> handleWindowClosed [

	| proc |
	isDisposed := true.
	self cancelPendingApprovalRequest.
	self detachOrCloseCurrentSession.
	proc := workerProcess.
	workerProcess := nil.
	(proc notNil and: [ proc ~~ Processor activeProcess ]) ifTrue: [
		[ proc terminate ] on: Error do: [ ] ]
]

{ #category : 'testing' }
AIChatPresenter >> hasPendingApproval [

	^ pendingApprovalRequest notNil and: [
		  (pendingApprovalRequest at: #resolved) not ]
]

{ #category : 'private' }
AIChatPresenter >> inferProfileFromSession: aGeminiChatSession [

	| reg |
	aGeminiChatSession ifNil: [ ^ self class defaultProfile ].
	reg := aGeminiChatSession tools.
	(reg isEmpty or: [
		 (reg mcpBridges anySatisfy: [ :b | b isTrustedInImagePharoServer ]) not ])
		ifTrue: [ ^ #none ].
	(reg declarationNamed: 'pharo_eval') ifNotNil: [ ^ #full ].
	(reg declarationNamed: 'pharo_compile_method') ifNotNil: [ ^ #development ].
	^ #readOnly
]

{ #category : 'initialization' }
AIChatPresenter >> initialize [

	isDisposed := false.
	pendingApprovalRequest := nil.
	displayedApprovalRequest := nil.
	approvalTimeoutSeconds := 300.
	toolCallLog := OrderedCollection new.
	suppressControlEvents := false.
	selectedProfile := self inferProfileFromSession: session.
	uiScheduler ifNil: [
		uiScheduler := [ :aBlock |
		               UIManager default defer: [
			               self canUpdateUI ifTrue: [ aBlock value ] ] ] ].
	session ifNil: [
		ownsSession := true.
		session := GeminiChatSession new.
		self configureLivePharoProfileOnCurrentSession: selectedProfile ].
	ownsSession ifNil: [ ownsSession := false ].
	super initialize
]

{ #category : 'initialization' }
AIChatPresenter >> initializePresenters [

	modelInput := self newTextInput
		              text: self session model;
		              yourself.
	modelPresetDropList := self newDropList
		                       items: self class modelPresets;
		                       yourself.
	(self class modelPresets includes: self session model) ifTrue: [
		modelPresetDropList selectItem: self session model ].
	profileDropList := self newDropList
		                   items: self class availableProfiles;
		                   display: [ :sym | self class labelForProfile: sym ];
		                   selectItem: selectedProfile;
		                   yourself.
	requireApprovalCheckBox := self newCheckBox
		                           label: 'Require approval';
		                           state: self session allowAllTools not;
		                           yourself.
	clearButton := self newButton
		               label: 'Clear';
		               action: [ self clearConversation ];
		               yourself.
	inspectButton := self newButton
		                 label: 'Inspect';
		                 action: [ self inspectSession ];
		                 yourself.
	stopButton := self newButton
		              label: 'Stop';
		              enabled: false;
		              action: [ self stopActiveTurn ];
		              yourself.
	statusLabel := self newLabel
		               label: 'Ready';
		               yourself.
	usageLabel := self newLabel
		              label: 'Tokens: 0 in / 0 out / 0 thought';
		              yourself.
	transcriptText := self newText
		                  beNotEditable;
		                  yourself.
	toolCallsTable := self newTable
		                  addColumn: ((SpImageTableColumn
				                    title: 'Status'
				                    evaluated: [ :e |
					                    GeminiChatStatusPillRenderer pillFormForStatus:
						                    (e at: #status ifAbsent: [ #ok ]) ]) width: 68);
		                  addColumn: ((SpStringTableColumn
				                    title: '#'
				                    evaluated: [ :e | (e at: #index) printString ]) width: 34);
		                  addColumn: ((SpStringTableColumn
				                    title: 'Tool'
				                    evaluated: [ :e | (e at: #call) toolName ]) width: 170);
		                  addColumn: ((SpStringTableColumn
				                    title: 'Time'
				                    evaluated: [ :e |
					                    (e at: #result ifAbsent: [ nil ])
						                    ifNil: [ '...' ]
						                    ifNotNil: [ :r | r durationMilliseconds printString , ' ms' ] ])
				                   width: 72);
		                  addColumn: (SpStringTableColumn
				                   title: 'Summary'
				                   evaluated: [ :e |
					                   (e at: #result ifAbsent: [ nil ])
						                   ifNil: [
							                   STONJSON toString:
								                   (AIJsonValueSanitizer sanitizeForJsonEncoding:
									                    (e at: #call) arguments) ]
						                   ifNotNil: [ :r | r summaryText ] ]);
		                  yourself.
	toolDetailText := self newText
		                  beNotEditable;
		                  text:
			                  'Select a tool call to inspect full JSON arguments and output.';
		                  yourself.
	approvalBannerLabel := self newLabel
		                       label: 'Idle - no pending tool approval';
		                       yourself.
	approvalPreviewText := self newText
		                       beNotEditable;
		                       text: 'No tool call is currently awaiting user approval.';
		                       yourself.
	approveButton := self newButton
		                 label: 'Approve';
		                 enabled: false;
		                 action: [ self approvePendingTool ];
		                 yourself.
	denyButton := self newButton
		              label: 'Deny';
		              enabled: false;
		              action: [ self denyPendingTool ];
		              yourself.
	promptInput := self newText
		               text: '';
		               yourself.
	sendButton := self newButton
		              label: 'Send';
		              action: [ self sendCurrentPrompt ];
		              yourself.

	self attachCallbacksToSession: self session.
	self wirePresenterEvents.
	self refreshTranscriptAndTools
]

{ #category : 'initialization' }
AIChatPresenter >> initializeWindow: aWindowPresenter [

	aWindowPresenter
		title: 'Gemini Live Image Chat (ai.st + mcp.st)';
		initialExtent: 980 @ 720;
		whenClosedDo: [ self handleWindowClosed ]
]

{ #category : 'actions' }
AIChatPresenter >> inspectSession [

	self session inspect
]

{ #category : 'testing' }
AIChatPresenter >> isDisposed [

	^ isDisposed == true
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> modelInput [

	^ modelInput
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> modelPresetDropList [

	^ modelPresetDropList
]

{ #category : 'testing' }
AIChatPresenter >> ownsSession [

	^ ownsSession == true
]

{ #category : 'accessing' }
AIChatPresenter >> pendingApprovalCall [

	^ self hasPendingApproval
		  ifTrue: [ pendingApprovalRequest at: #call ]
		  ifFalse: [ nil ]
]

{ #category : 'accessing' }
AIChatPresenter >> pendingApprovalDeclaration [

	^ self hasPendingApproval
		  ifTrue: [ pendingApprovalRequest at: #declaration ]
		  ifFalse: [ nil ]
]

{ #category : 'initialization' }
AIChatPresenter >> presetSession: aGeminiChatSession [

	session := aGeminiChatSession.
	ownsSession := false.
	aGeminiChatSession ifNotNil: [
		previousSessionCallbacks := IdentityDictionary new
			                            at: #allowAllTools put: aGeminiChatSession allowAllTools;
			                            at: #toolApprovalBlock put: aGeminiChatSession toolApprovalBlock;
			                            at: #onResponseBlock put: aGeminiChatSession onResponseBlock;
			                            at: #onToolCallStartBlock put: aGeminiChatSession onToolCallStartBlock;
			                            at: #onToolResultBlock put: aGeminiChatSession onToolResultBlock;
			                            yourself ]
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> profileDropList [

	^ profileDropList
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> promptInput [

	^ promptInput
]

{ #category : 'private' }
AIChatPresenter >> configureLivePharoProfileOnCurrentSession: aProfileSymbol [

	selectedProfile := aProfileSymbol.
	[ self session tools setLivePharoMcpProfile: aProfileSymbol ]
		on: AIConfigurationError
		do: [ :err |
			selectedProfile := #none.
			lastErrorMessage := err messageText ]
]

{ #category : 'updating' }
AIChatPresenter >> refreshTranscriptAndTools [

	| total |
	transcriptText ifNotNil: [ transcriptText text: self formatTranscriptText ].
	toolCallsTable ifNotNil: [ toolCallsTable items: toolCallLog asArray ].
	total := self session totalUsage.
	usageLabel ifNotNil: [
		usageLabel label:
			'Tokens: ' , total totalInputTokens printString , ' in / '
			, total totalOutputTokens printString , ' out / '
			, total totalThoughtTokens printString , ' thought' ]
]

{ #category : 'private - approval' }
AIChatPresenter >> requestInlineApprovalForCall: anAIToolCall declaration: anAIToolDeclaration [

	| sem req timedOut |
	(self isDisposed or: [ self session isCancelRequested ]) ifTrue: [ ^ false ].
	sem := Semaphore new.
	req := IdentityDictionary new
		       at: #call put: anAIToolCall;
		       at: #declaration put: anAIToolDeclaration;
		       at: #semaphore put: sem;
		       at: #decision put: nil;
		       at: #resolved put: false;
		       yourself.
	pendingApprovalRequest := req.
	self scheduleOnUI: [ self showPendingApprovalRequest: req ].
	^ [
		  timedOut := sem waitTimeoutMilliseconds:
			              (approvalTimeoutSeconds * 1000) asInteger.
		  timedOut not and: [
			  self isDisposed not and: [
				  self session isCancelRequested not and: [
					  (req at: #decision) == true ] ] ] ]
		  ensure: [
			  req at: #resolved put: true.
			  pendingApprovalRequest == req ifTrue: [ pendingApprovalRequest := nil ].
			  self scheduleOnUI: [
				  displayedApprovalRequest == req ifTrue: [
					  displayedApprovalRequest := nil ].
				  self clearPendingApprovalUI ] ]
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> requireApprovalCheckBox [

	^ requireApprovalCheckBox
]

{ #category : 'private' }
AIChatPresenter >> scheduleOnUI: aZeroArgBlock [

	self canUpdateUI ifFalse: [ ^ self ].
	uiScheduler value: [
		self canUpdateUI ifTrue: [ aZeroArgBlock value ] ]
]

{ #category : 'private - formatting' }
AIChatPresenter >> securityWarningSuffixFor: anAIToolDeclaration [

	anAIToolDeclaration isPrivacySensitive ifTrue: [
		^ ' (Captures live visual screen state)' ].
	(#( 'pharo_compile_method' 'pharo_define_class' 'pharo_run_tests'
	    'pharo_eval' 'pharo_inspect' ) includes: anAIToolDeclaration name)
		ifTrue: [ ^ ' (Can run any Smalltalk code)' ].
	anAIToolDeclaration isDestructive ifTrue: [ ^ ' (Mutating / destructive tool)' ].
	^ ' (Requires explicit user approval)'
]

{ #category : 'accessing' }
AIChatPresenter >> selectedProfile [

	^ selectedProfile
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> sendButton [

	^ sendButton
]

{ #category : 'actions' }
AIChatPresenter >> sendCurrentPrompt [

	| text |
	text := promptInput text asString trimBoth.
	text isEmpty ifTrue: [ ^ self ].
	promptInput text: ''.
	self sendPromptText: text
]

{ #category : 'actions' }
AIChatPresenter >> sendPromptText: aPromptString [

	| trimmedModel turnSession thisWorker |
	(aPromptString isNil or: [ aPromptString trimBoth isEmpty ]) ifTrue: [
		^ nil ].
	self session isBusy ifTrue: [
		AISessionBusyError signal: 'AIChatPresenter already has a turn in progress.' ].
	modelInput ifNotNil: [
		trimmedModel := modelInput text asString trimBoth.
		(trimmedModel notEmpty and: [ trimmedModel ~= self session model ]) ifTrue: [
			self applyModelName: trimmedModel ] ].
	lastErrorMessage := nil.
	turnSession := self session.
	thisWorker := nil.
	thisWorker := [
		              [
			              [
				              | turn |
				              turn := turnSession sendTurn: aPromptString.
				              self scheduleOnUI: [
					              self session == turnSession ifTrue: [
						              statusLabel label: (turn isCancelled
								               ifTrue: [ 'Cancelled' ]
								               ifFalse: [
									               turn isTruncated
										               ifTrue: [ 'Truncated (MAX_TOKENS)' ]
										               ifFalse: [ 'Ready' ] ]).
						              self refreshTranscriptAndTools ] ] ]
				              on: Error
				              do: [ :err |
					              self scheduleOnUI: [
						              self session == turnSession ifTrue: [
							              lastErrorMessage := err class name , ': '
							                                  , (err messageText ifNil: [ '' ]).
							              statusLabel label: 'Error: ' , err class name.
							              self refreshTranscriptAndTools ] ] ] ]
			              ensure: [
				              self scheduleOnUI: [
					              workerProcess == thisWorker ifTrue: [
						              workerProcess := nil.
						              self setControlsBusy: false.
						              self clearPendingApprovalUI ] ] ] ] newProcess.
	thisWorker
		priority: Processor userSchedulingPriority;
		name: 'AIChatPresenter Turn Worker'.
	workerProcess := thisWorker.
	self setControlsBusy: true.
	statusLabel ifNotNil: [ statusLabel label: 'Thinking...' ].
	thisWorker resume.
	^ thisWorker
]

{ #category : 'accessing' }
AIChatPresenter >> session [

	^ session
]

{ #category : 'private' }
AIChatPresenter >> setControlsBusy: aBoolean [

	| idle |
	idle := aBoolean not.
	sendButton ifNotNil: [ sendButton enabled: idle ].
	stopButton ifNotNil: [ stopButton enabled: aBoolean ].
	modelInput ifNotNil: [ modelInput enabled: idle ].
	modelPresetDropList ifNotNil: [ modelPresetDropList enabled: idle ].
	profileDropList ifNotNil: [ profileDropList enabled: idle ].
	clearButton ifNotNil: [ clearButton enabled: idle ]
]

{ #category : 'private - approval' }
AIChatPresenter >> showPendingApprovalRequest: reqDict [

	| anAIToolCall anAIToolDeclaration entry |
	(pendingApprovalRequest == reqDict and: [ (reqDict at: #resolved) not ])
		ifFalse: [ ^ self ].
	displayedApprovalRequest := reqDict.
	anAIToolCall := reqDict at: #call.
	anAIToolDeclaration := reqDict at: #declaration.
	approvalBannerLabel label:
		'Pending Approval: ' , anAIToolDeclaration name
		, (self securityWarningSuffixFor: anAIToolDeclaration).
	approvalPreviewText text:
		(self
			 formatApprovalPreviewForCall: anAIToolCall
			 declaration: anAIToolDeclaration).
	approveButton enabled: true.
	denyButton enabled: true.
	statusLabel label: 'Waiting for approval: ' , anAIToolDeclaration name.
	entry := toolCallLog
		         detect: [ :item | (item at: #call) == anAIToolCall ]
		         ifNone: [ nil ].
	entry ifNotNil: [
		entry at: #status put: #wait.
		toolCallsTable items: toolCallLog asArray ]
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> statusLabel [

	^ statusLabel
]

{ #category : 'actions' }
AIChatPresenter >> stopActiveTurn [

	| proc |
	self cancelPendingApprovalRequest.
	session ifNotNil: [ session cancel ].
	proc := workerProcess.
	workerProcess := nil.
	(proc notNil and: [ proc ~~ Processor activeProcess ]) ifTrue: [
		[ proc terminate ] on: Error do: [ ] ].
	self clearPendingApprovalUI.
	self setControlsBusy: false.
	statusLabel ifNotNil: [ statusLabel label: 'Stopped' ].
	self refreshTranscriptAndTools
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> stopButton [

	^ stopButton
]

{ #category : 'accessing' }
AIChatPresenter >> toolCallLog [

	^ toolCallLog
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> toolCallsTable [

	^ toolCallsTable
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> toolDetailText [

	^ toolDetailText
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> transcriptText [

	^ transcriptText
]

{ #category : 'accessing' }
AIChatPresenter >> uiScheduler [

	^ uiScheduler
]

{ #category : 'accessing' }
AIChatPresenter >> uiScheduler: aOneArgBlock [

	uiScheduler := aOneArgBlock
]

{ #category : 'private' }
AIChatPresenter >> updateUsageLabelFromResponse: aGeminiChatResponse [

	| total cur inTok outTok thoughtTok |
	total := self session totalUsage.
	cur := aGeminiChatResponse usage.
	inTok := total totalInputTokens + (cur ifNil: [ 0 ] ifNotNil: [ cur totalInputTokens ]).
	outTok := total totalOutputTokens + (cur ifNil: [ 0 ] ifNotNil: [ cur totalOutputTokens ]).
	thoughtTok := total totalThoughtTokens
	              + (cur ifNil: [ 0 ] ifNotNil: [ cur totalThoughtTokens ]).
	usageLabel ifNotNil: [
		usageLabel label:
			'Tokens: ' , inTok printString , ' in / ' , outTok printString
			, ' out / ' , thoughtTok printString , ' thought' ]
]

{ #category : 'accessing - widgets' }
AIChatPresenter >> usageLabel [

	^ usageLabel
]

{ #category : 'private' }
AIChatPresenter >> wirePresenterEvents [

	modelPresetDropList whenSelectedItemChangedDo: [ :selectedModel |
		(suppressControlEvents not and: [ selectedModel notNil ]) ifTrue: [
			self applyModelName: selectedModel ] ].
	(modelInput respondsTo: #whenSubmitDo:) ifTrue: [
		modelInput whenSubmitDo: [ :txt |
			suppressControlEvents ifFalse: [ self applyModelName: txt ] ] ].
	profileDropList whenSelectedItemChangedDo: [ :newProfile |
		(suppressControlEvents not and: [ newProfile notNil ]) ifTrue: [
			self applyProfile: newProfile ] ].
	(requireApprovalCheckBox respondsTo: #whenChangedDo:)
		ifTrue: [
			requireApprovalCheckBox whenChangedDo: [ :checked |
				self session allowAllTools: checked not ] ]
		ifFalse: [
			(requireApprovalCheckBox respondsTo: #whenActivatedDo:) ifTrue: [
				requireApprovalCheckBox whenActivatedDo: [
					self session allowAllTools: false ].
				requireApprovalCheckBox whenDeactivatedDo: [
					self session allowAllTools: true ] ] ].
	toolCallsTable whenSelectionChangedDo: [ :selection |
		| chosen |
		chosen := (selection respondsTo: #selectedItem)
			          ifTrue: [ selection selectedItem ]
			          ifFalse: [ nil ].
		toolDetailText text: (self formatToolDetailForEntry: chosen) ]
]

{ #category : 'accessing' }
AIChatPresenter >> workerProcess [

	^ workerProcess
]
