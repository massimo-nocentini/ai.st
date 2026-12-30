"
I am a lightweight mock MCP client and transport used by `AI-Gemini-Chat-Tests` to test `AIMcpToolBridge` discovery, timeout elevation, fail-closed external `readOnlyHint` handling, multimodal content decoding, and `ifCurtailed:` transport teardown without requiring `mcp.st` to be loaded.
"
Class {
	#name : 'AIFakeMcpClientForChatTest',
	#superclass : 'Object',
	#instVars : [
		'connected',
		'connectCount',
		'closeCount',
		'closeDelayMilliseconds',
		'timeoutMilliseconds',
		'toolsList',
		'callHandlerBlock',
		'recordedCalls',
		'serverInfo'
	],
	#category : 'AI-Gemini-Chat-Tests',
	#package : 'AI-Gemini-Chat-Tests'
}

{ #category : 'operations' }
AIFakeMcpClientForChatTest >> callTool: aToolName arguments: argsDict [

	recordedCalls add: aToolName -> argsDict.
	^ callHandlerBlock value: aToolName value: argsDict
]

{ #category : 'accessing' }
AIFakeMcpClientForChatTest >> callHandlerBlock: aTwoArgBlock [

	callHandlerBlock := aTwoArgBlock
]

{ #category : 'lifecycle' }
AIFakeMcpClientForChatTest >> close [

	(closeDelayMilliseconds notNil and: [ closeDelayMilliseconds > 0 ]) ifTrue: [
		(Delay forMilliseconds: closeDelayMilliseconds) wait ].
	connected := false.
	closeCount := closeCount + 1
]

{ #category : 'accessing' }
AIFakeMcpClientForChatTest >> closeDelayMilliseconds: anInteger [

	closeDelayMilliseconds := anInteger
]

{ #category : 'accessing' }
AIFakeMcpClientForChatTest >> closeCount [

	^ closeCount
]

{ #category : 'lifecycle' }
AIFakeMcpClientForChatTest >> connect [

	connected := true.
	connectCount := connectCount + 1
]

{ #category : 'accessing' }
AIFakeMcpClientForChatTest >> connectCount [

	^ connectCount
]

{ #category : 'initialization' }
AIFakeMcpClientForChatTest >> initialize [

	super initialize.
	connected := false.
	connectCount := 0.
	closeCount := 0.
	timeoutMilliseconds := 30000.
	toolsList := #(  ).
	recordedCalls := OrderedCollection new.
	serverInfo := OrderedDictionary new
		              at: 'name' put: 'fake-external-mcp';
		              yourself.
	callHandlerBlock := [ :name :args |
	                    OrderedDictionary new
		                    at: 'content' put: { (OrderedDictionary new
				                     at: 'type' put: 'text';
				                     at: 'text' put: 'ok:' , name;
				                     yourself) };
		                    yourself ]
]

{ #category : 'testing' }
AIFakeMcpClientForChatTest >> isConnected [

	^ connected == true
]

{ #category : 'operations' }
AIFakeMcpClientForChatTest >> listTools [

	^ toolsList
]

{ #category : 'accessing' }
AIFakeMcpClientForChatTest >> recordedCalls [

	^ recordedCalls
]

{ #category : 'accessing' }
AIFakeMcpClientForChatTest >> serverInfo [

	^ serverInfo
]

{ #category : 'accessing' }
AIFakeMcpClientForChatTest >> timeoutMilliseconds [

	^ timeoutMilliseconds
]

{ #category : 'accessing' }
AIFakeMcpClientForChatTest >> timeoutMilliseconds: anInteger [

	timeoutMilliseconds := anInteger
]

{ #category : 'accessing' }
AIFakeMcpClientForChatTest >> toolsList: anArray [

	toolsList := anArray
]

{ #category : 'accessing' }
AIFakeMcpClientForChatTest >> transport [

	^ self
]
