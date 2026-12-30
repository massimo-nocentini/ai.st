"
I bridge an arbitrary MCP client (`listTools`, `callTool:arguments:`, `connect`, `close`) into `AIToolDeclaration` and `AIToolResult` instances with **zero compile-time dependency on `mcp.st`**.

Hardened invariants:
- External MCP servers default to `trustReadOnlyAnnotations: false` (fail-closed: external servers cannot self-exempt tools from user approval via `readOnlyHint: true`).
- Raises client transport timeouts to at least `65000 ms` / `65 s` when smaller so long tools such as `pharo_run_tests` (`60000 ms`) do not time out prematurely.
- Wraps `callTool:arguments:` in `ifCurtailed: [ completed ifFalse: [ self abortInFlight ] ]` so cancelling/stopping a turn mid-tool closes stdio/HTTP transports cleanly (preventing unread reply desynchronization) and automatically reconnects on a subsequent turn.
"
Class {
	#name : 'AIMcpToolBridge',
	#superclass : 'Object',
	#instVars : [
		'mcpClient',
		'prefix',
		'trustReadOnlyAnnotations',
		'isTrustedInImagePharoServer',
		'sourceName'
	],
	#category : 'AI-Gemini-Chat-Tools',
	#package : 'AI-Gemini-Chat',
	#tag : 'Tools'
}

{ #category : 'constants' }
AIMcpToolBridge class >> knownReadOnlyPharoToolNames [

	^ #( 'pharo_list_packages' 'pharo_search' 'pharo_get_class'
	     'pharo_get_method' 'pharo_references' )
]

{ #category : 'constants' }
AIMcpToolBridge class >> minimumTimeoutMilliseconds [

	^ 65000
]

{ #category : 'constants' }
AIMcpToolBridge class >> minimumTimeoutSeconds [

	^ 65
]

{ #category : 'instance creation' }
AIMcpToolBridge class >> onClient: anMcpClient prefix: prefixOrNil trustReadOnlyAnnotations: aBoolean [

	^ self new
		  mcpClient: anMcpClient;
		  prefix: prefixOrNil;
		  trustReadOnlyAnnotations: aBoolean;
		  yourself
]

{ #category : 'lifecycle' }
AIMcpToolBridge >> abortInFlight [
	"Abort any in-flight MCP tool execution and close the client transport without wiping loopback auth tokens so subsequent turns can reconnect cleanly."

	| tr srv |
	mcpClient ifNil: [ ^ self ].
	(mcpClient respondsTo: #transport) ifTrue: [
		tr := [ mcpClient transport ] on: Error do: [ nil ].
		(tr notNil and: [ tr respondsTo: #server ]) ifTrue: [
			srv := [ tr server ] on: Error do: [ nil ].
			srv ifNotNil: [
				(isTrustedInImagePharoServer ~= true and: [
					 (tr respondsTo: #clientScopeId) and: [
						 srv respondsTo: #cancelToolWorkersForScope: ] ])
					ifTrue: [
						[ srv cancelToolWorkersForScope: 'scope:' , tr clientScopeId asString ]
							on: Error
							do: [ ] ]
					ifFalse: [
						(srv respondsTo: #cancelActiveToolWorkers) ifTrue: [
							[ srv cancelActiveToolWorkers ] on: Error do: [ ] ] ] ] ] ].
	(mcpClient respondsTo: #close) ifTrue: [
		[ mcpClient close ] on: Error do: [ ] ]
]

{ #category : 'lifecycle' }
AIMcpToolBridge >> close [
	"Close the MCP client and clear any transient loopback auth token on disposal."

	| tr |
	self abortInFlight.
	mcpClient ifNil: [ ^ self ].
	(isTrustedInImagePharoServer == true and: [ mcpClient respondsTo: #transport ])
		ifTrue: [
			tr := [ mcpClient transport ] on: Error do: [ nil ].
			(tr notNil and: [ tr respondsTo: #authToken: ]) ifTrue: [
				[ tr authToken: nil ] on: Error do: [ ] ] ]
]

{ #category : 'private' }
AIMcpToolBridge >> decodeMcpMediaItem: itemDict mediaClass: aMediaClass defaultMime: defaultMimeString textNotes: textLines [

	| rawData mime bytes |
	rawData := (itemDict at: 'data' ifAbsent: [ '' ]) asString.
	mime := (itemDict
		         at: 'mimeType'
		         ifAbsent: [ itemDict at: 'mime_type' ifAbsent: [ defaultMimeString ] ])
		        asString.
	^ [
		  bytes := AIJsonValueSanitizer decodeBase64Bytes: rawData.
		  aMediaClass bytes: bytes mimeType: mime ]
		  on: Error
		  do: [ :err |
			  textLines add: '[Unreadable MCP media (' , mime , '): '
				  , (err messageText ifNil: [ err class name ]) , ']'.
			  nil ]
]

{ #category : 'discovery' }
AIMcpToolBridge >> discoverDeclarations [

	| toolDicts declarations |
	mcpClient ifNil: [
		AIConfigurationError signal: 'AIMcpToolBridge requires an mcpClient.' ].
	self ensureMinimumTimeoutOnClient.
	self ensureClientConnected.
	toolDicts := mcpClient listTools.
	declarations := OrderedCollection new: toolDicts size.
	toolDicts do: [ :toolDict |
		toolDict isDictionary ifTrue: [
			declarations add: (self declarationFromMcpToolDictionary: toolDict) ] ].
	^ declarations asArray
]

{ #category : 'private' }
AIMcpToolBridge >> declarationFromMcpToolDictionary: toolDict [

	| origName exposedName desc rawSchema ann decl |
	origName := (toolDict at: 'name' ifAbsent: [
		             AIResponseFormatError signal: 'MCP tools/list entry is missing ''name''.' ])
		            asString.
	exposedName := (prefix notNil and: [ prefix notEmpty ])
		               ifTrue: [ prefix , '__' , origName ]
		               ifFalse: [ origName ].
	desc := (toolDict at: 'description' ifAbsent: [ '' ]) asString.
	rawSchema := toolDict
		             at: 'inputSchema'
		             ifAbsent: [ toolDict at: 'input_schema' ifAbsent: [ nil ] ].
	ann := toolDict at: 'annotations' ifAbsent: [ nil ].
	decl := AIToolDeclaration
		        named: exposedName
		        description: desc
		        schema: rawSchema
		        handler: [ :args | self invokeToolNamed: origName arguments: args ].
	decl sourceName: self resolvedSourceName.
	decl applyAnnotations: ann trustReadOnly: trustReadOnlyAnnotations.
	(AIToolDeclaration isScreenshotToolName: origName) ifTrue: [
		decl bePrivacySensitive.
		decl isReadOnly: false ].
	(trustReadOnlyAnnotations == true and: [
		 isTrustedInImagePharoServer == true and: [
			 (self class knownReadOnlyPharoToolNames includes: origName) and: [
				 decl isPrivacySensitive not and: [
					 decl isDestructive not and: [
						 (ann isDictionary and: [
							  (ann at: 'readOnlyHint' ifAbsent: [ nil ]) == false ]) not ] ] ] ] ])
		ifTrue: [ decl beReadOnly ].
	^ decl
]

{ #category : 'private' }
AIMcpToolBridge >> ensureClientConnected [

	((mcpClient respondsTo: #isConnected) and: [ mcpClient isConnected not ])
		ifTrue: [ mcpClient connect ]
]

{ #category : 'private' }
AIMcpToolBridge >> ensureMinimumTimeoutOnClient [

	| tr |
	(mcpClient respondsTo: #transport) ifFalse: [ ^ self ].
	tr := [ mcpClient transport ] on: Error do: [ nil ].
	tr ifNil: [ ^ self ].
	((tr respondsTo: #timeoutMilliseconds) and: [
		 tr respondsTo: #timeoutMilliseconds: ]) ifTrue: [
		(tr timeoutMilliseconds isNil or: [
			 tr timeoutMilliseconds < self class minimumTimeoutMilliseconds ]) ifTrue: [
			tr timeoutMilliseconds: self class minimumTimeoutMilliseconds ] ].
	((tr respondsTo: #timeoutSeconds) and: [ tr respondsTo: #timeoutSeconds: ])
		ifTrue: [
			(tr timeoutSeconds isNil or: [
				 tr timeoutSeconds < self class minimumTimeoutSeconds ]) ifTrue: [
				tr timeoutSeconds: self class minimumTimeoutSeconds ] ]
]

{ #category : 'initialization' }
AIMcpToolBridge >> initialize [

	super initialize.
	prefix := nil.
	trustReadOnlyAnnotations := false.
	isTrustedInImagePharoServer := false.
	sourceName := nil
]

{ #category : 'invoking' }
AIMcpToolBridge >> invokeToolNamed: mcpToolName arguments: argsDict [

	| callFinishedOrErrored rawResult toolResult |
	callFinishedOrErrored := false.
	toolResult := nil.
	[
		[
			self ensureClientConnected.
			rawResult := mcpClient
				             callTool: mcpToolName
				             arguments: (argsDict ifNil: [ OrderedDictionary new ]).
			callFinishedOrErrored := true.
			toolResult := self toolResultFromMcpDictionary: rawResult ]
			on: Error
			do: [ :ex |
				callFinishedOrErrored := true.
				ex pass ] ]
		ifCurtailed: [
			callFinishedOrErrored ifFalse: [ self abortInFlight ] ].
	^ toolResult
]

{ #category : 'accessing' }
AIMcpToolBridge >> isTrustedInImagePharoServer [

	^ isTrustedInImagePharoServer == true
]

{ #category : 'accessing' }
AIMcpToolBridge >> isTrustedInImagePharoServer: aBoolean [

	isTrustedInImagePharoServer := aBoolean == true
]

{ #category : 'accessing' }
AIMcpToolBridge >> mcpClient [

	^ mcpClient
]

{ #category : 'accessing' }
AIMcpToolBridge >> mcpClient: anObject [

	mcpClient := anObject
]

{ #category : 'accessing' }
AIMcpToolBridge >> prefix [

	^ prefix
]

{ #category : 'accessing' }
AIMcpToolBridge >> prefix: aStringOrNil [

	prefix := (aStringOrNil isNil or: [ aStringOrNil asString trimBoth isEmpty ])
		          ifTrue: [ nil ]
		          ifFalse: [ aStringOrNil asString trimBoth ]
]

{ #category : 'private' }
AIMcpToolBridge >> resolvedSourceName [

	| info srvName |
	sourceName ifNotNil: [ ^ sourceName ].
	prefix ifNotNil: [ ^ 'mcp:' , prefix ].
	(mcpClient respondsTo: #serverInfo) ifTrue: [
		info := [ mcpClient serverInfo ] on: Error do: [ nil ].
		info isDictionary ifTrue: [
			srvName := info at: 'name' ifAbsent: [ nil ].
			(srvName notNil and: [ srvName asString notEmpty ]) ifTrue: [
				^ 'mcp:' , srvName asString ] ] ].
	^ 'mcp:' , mcpClient identityHash printString
]

{ #category : 'accessing' }
AIMcpToolBridge >> sourceName [

	^ sourceName
]

{ #category : 'accessing' }
AIMcpToolBridge >> sourceName: aStringOrNil [

	sourceName := aStringOrNil
]

{ #category : 'coercing' }
AIMcpToolBridge >> toolResultFromMcpDictionary: mcpResult [

	| isErr contentItems textLines mediaBlocks combinedText outDict structured |
	mcpResult isDictionary ifFalse: [
		^ AIToolResult new
			  isError: true;
			  output: (OrderedDictionary new
					   at: 'error' put: 'Invalid non-dictionary MCP tools/call result.';
					   yourself);
			  yourself ].
	isErr := (mcpResult at: 'isError' ifAbsent: [ false ]) == true.
	contentItems := mcpResult at: 'content' ifAbsent: [ #(  ) ].
	textLines := OrderedCollection new.
	mediaBlocks := OrderedCollection new.
	contentItems isCollection ifTrue: [
		contentItems do: [ :item |
			item isDictionary ifTrue: [
				| cType |
				cType := (item at: 'type' ifAbsent: [ '' ]) asString asLowercase.
				cType = 'text' ifTrue: [
					(item at: 'text' ifAbsent: [ nil ]) ifNotNil: [ :t |
						textLines add: t asString ] ].
				cType = 'image' ifTrue: [
					(self
						 decodeMcpMediaItem: item
						 mediaClass: AIImageContent
						 defaultMime: 'image/png'
						 textNotes: textLines) ifNotNil: [ :img | mediaBlocks add: img ] ].
				cType = 'audio' ifTrue: [
					(self
						 decodeMcpMediaItem: item
						 mediaClass: AIAudioContent
						 defaultMime: 'audio/wav'
						 textNotes: textLines) ifNotNil: [ :aud | mediaBlocks add: aud ] ].
				cType = 'resource' ifTrue: [
					| res |
					res := item at: 'resource' ifAbsent: [ nil ].
					res isDictionary ifTrue: [
						(res at: 'text' ifAbsent: [ nil ]) ifNotNil: [ :t |
							textLines add: t asString ].
						(res at: 'blob' ifAbsent: [ nil ]) ifNotNil: [ :b64 |
							| rMime bytes |
							rMime := (res at: 'mimeType' ifAbsent: [ 'application/octet-stream' ])
								         asString asLowercase.
							[
								bytes := AIJsonValueSanitizer decodeBase64Bytes: b64 asString.
								rMime = 'application/pdf'
									ifTrue: [ mediaBlocks add: (AIDocumentContent pdfBytes: bytes) ]
									ifFalse: [
										(rMime beginsWith: 'image/')
											ifTrue: [
												mediaBlocks add:
													(AIImageContent bytes: bytes mimeType: rMime) ]
											ifFalse: [
												textLines add: '[Attached binary resource '
													, (res at: 'uri' ifAbsent: [ '' ]) asString , ' (' , rMime
													, ')]' ] ] ]
								on: Error
								do: [ :e |
									textLines add: '[Unreadable resource blob: '
										, (e messageText ifNil: [ e class name ]) , ']' ] ] ] ] ] ] ].
	combinedText := String lf join: textLines.
	outDict := OrderedDictionary new.
	isErr
		ifTrue: [
			outDict
				at: 'error'
				put: (combinedText ifEmpty: [ 'MCP tool execution returned isError=true.' ]) ]
		ifFalse: [
			combinedText notEmpty
				ifTrue: [ outDict at: 'result' put: combinedText ]
				ifFalse: [
					mediaBlocks notEmpty ifTrue: [
						outDict
							at: 'result'
							put: 'Attached ' , mediaBlocks size printString , ' media item(s).' ] ] ].
	structured := mcpResult
		              at: 'structuredContent'
		              ifAbsent: [ mcpResult at: 'structured_content' ifAbsent: [ nil ] ].
	structured ifNotNil: [
		outDict
			at: 'structuredContent'
			put: (AIJsonValueSanitizer sanitizeForJsonEncoding: structured) ].
	outDict isEmpty ifTrue: [ outDict at: 'result' put: '' ].
	^ AIToolResult new
		  isError: isErr;
		  output: outDict;
		  mediaBlocks: mediaBlocks asArray;
		  yourself
]

{ #category : 'accessing' }
AIMcpToolBridge >> trustReadOnlyAnnotations [

	^ trustReadOnlyAnnotations == true
]

{ #category : 'accessing' }
AIMcpToolBridge >> trustReadOnlyAnnotations: aBoolean [

	trustReadOnlyAnnotations := aBoolean == true
]
