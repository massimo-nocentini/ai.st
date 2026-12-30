"
I maintain the ordered set of `AIToolDeclaration`s available to a `GeminiChatSession`, providing:
- Bijective Gemini-safe wire-name mapping (`[A-Za-z_][A-Za-z0-9_.-]{0,63}`) with collision/length disambiguation (`declarationsByWireName` <-> `declarationsByOriginalName`) and duplicate `(source, name)` rejection unless `replace:` is used;
- Local Smalltalk tool helpers (`addToolNamed:description:schema:handler:` fail-closed by default, `addReadOnlyToolNamed:description:schema:handler:`);
- Dynamic zero-dependency MCP client bridges (`addMcpClient:` untrusted by default, `addMcpClient:prefix:trustReadOnlyAnnotations:`, and `addLivePharoMcpWithProfile:` looking up `#MCPPharoServer`, `#MCPLoopbackTransport`, and `#MCPClient` dynamically in `Smalltalk globals`).
"
Class {
	#name : 'AIToolRegistry',
	#superclass : 'Object',
	#instVars : [
		'declarationsByWireName',
		'declarationsByOriginalName',
		'declarationsBySourceKey',
		'mcpBridges'
	],
	#category : 'AI-Gemini-Chat-Tools',
	#package : 'AI-Gemini-Chat',
	#tag : 'Tools'
}

{ #category : 'sanitizing' }
AIToolRegistry class >> isAsciiAlphaOrUnderscore: aCharacter [

	| code |
	code := aCharacter asciiValue.
	^ (code between: 65 and: 90) or: [
		  (code between: 97 and: 122) or: [ code = 95 ] ]
]

{ #category : 'sanitizing' }
AIToolRegistry class >> isValidWireCharacter: aCharacter [

	| code |
	(self isAsciiAlphaOrUnderscore: aCharacter) ifTrue: [ ^ true ].
	code := aCharacter asciiValue.
	^ (code between: 48 and: 57) or: [ code = 45 or: [ code = 46 ] ]
]

{ #category : 'sanitizing' }
AIToolRegistry class >> sanitizeBaseWireName: aRawNameString [

	| str mapped |
	str := (aRawNameString ifNil: [ '' ]) asString.
	mapped := String streamContents: [ :stream |
		          str do: [ :ch |
			          stream nextPut: ((self isValidWireCharacter: ch)
					           ifTrue: [ ch ]
					           ifFalse: [ $_ ]) ] ].
	mapped isEmpty ifTrue: [ ^ '_tool' ].
	(self isAsciiAlphaOrUnderscore: mapped first) ifFalse: [
		mapped := '_' , mapped ].
	^ AIJsonValueSanitizer plainStringFrom: mapped
]

{ #category : 'lifecycle' }
AIToolRegistry >> abortInFlightBridges [

	mcpBridges do: [ :bridge |
		[ bridge abortInFlight ] on: Error do: [ ] ]
]

{ #category : 'mcp' }
AIToolRegistry >> addLivePharoMcpWithProfile: aProfileSymbol [

	| pharoServerClass loopbackClass mcpClientClass server transport client bridge |
	pharoServerClass := Smalltalk globals at: #MCPPharoServer ifAbsent: [ nil ].
	loopbackClass := Smalltalk globals at: #MCPLoopbackTransport ifAbsent: [ nil ].
	mcpClientClass := Smalltalk globals at: #MCPClient ifAbsent: [ nil ].
	(pharoServerClass isNil or: [ loopbackClass isNil or: [ mcpClientClass isNil ] ])
		ifTrue: [
			AIConfigurationError signal:
				'mcp.st (BaselineOfMCP) is not loaded in this Pharo image.' ].
	server := pharoServerClass serverWithProfile: aProfileSymbol.
	transport := (loopbackClass on: server)
		             authToken: server authToken;
		             yourself.
	client := mcpClientClass on: transport.
	bridge := (AIMcpToolBridge
		           onClient: client
		           prefix: nil
		           trustReadOnlyAnnotations: true)
		          isTrustedInImagePharoServer: true;
		          sourceName: 'pharo-live-mcp';
		          yourself.
	^ self addMcpBridge: bridge
]

{ #category : 'mcp' }
AIToolRegistry >> addMcpBridge: anAIMcpToolBridge [

	| discovered candidateSource uniqueSource suffixCounter |
	(mcpBridges anySatisfy: [ :existing |
		 existing == anAIMcpToolBridge or: [
			 existing mcpClient notNil and: [
				 existing mcpClient == anAIMcpToolBridge mcpClient and: [
					 existing prefix = anAIMcpToolBridge prefix ] ] ] ]) ifTrue: [
		AIValidationError signal:
			'Duplicate MCP client registration on AIToolRegistry.' ].
	discovered := anAIMcpToolBridge discoverDeclarations.
	candidateSource := anAIMcpToolBridge resolvedSourceName.
	uniqueSource := candidateSource.
	suffixCounter := 2.
	[
		mcpBridges anySatisfy: [ :existing |
			existing resolvedSourceName = uniqueSource ] ] whileTrue: [
		uniqueSource := candidateSource , '#' , suffixCounter printString.
		suffixCounter := suffixCounter + 1 ].
	anAIMcpToolBridge sourceName: uniqueSource.
	discovered do: [ :decl | decl sourceName: uniqueSource ].
	mcpBridges add: anAIMcpToolBridge.
	discovered do: [ :decl | self register: decl ].
	^ discovered
]

{ #category : 'mcp' }
AIToolRegistry >> removeLivePharoMcpBridges [

	| liveBridges |
	liveBridges := (mcpBridges select: [ :bridge |
		                bridge isTrustedInImagePharoServer ]) asArray.
	liveBridges do: [ :bridge | self removeMcpBridge: bridge ].
	^ liveBridges size
]

{ #category : 'mcp' }
AIToolRegistry >> removeMcpBridge: anAIMcpToolBridge [

	| bridgeSource removedFromList matchingDecls |
	anAIMcpToolBridge ifNil: [ ^ false ].
	bridgeSource := anAIMcpToolBridge resolvedSourceName.
	removedFromList := (mcpBridges remove: anAIMcpToolBridge ifAbsent: [ nil ])
		                   notNil.
	[ anAIMcpToolBridge close ] on: Error do: [ ].
	matchingDecls := (declarationsByWireName values select: [ :decl |
		                  decl sourceName = bridgeSource ]) asArray.
	matchingDecls do: [ :decl |
		declarationsByWireName removeKey: decl wireName ifAbsent: [ ].
		declarationsBySourceKey
			removeKey: (self sourceKeyFor: decl)
			ifAbsent: [ ].
		(declarationsByOriginalName at: decl name ifAbsent: [ nil ]) == decl
			ifTrue: [
				declarationsByOriginalName removeKey: decl name ifAbsent: [ ].
				(declarationsByWireName values
					 detect: [ :remaining | remaining name = decl name ]
					 ifNone: [ nil ]) ifNotNil: [ :survivor |
					declarationsByOriginalName at: survivor name put: survivor ] ] ].
	^ removedFromList or: [ matchingDecls notEmpty ]
]

{ #category : 'mcp' }
AIToolRegistry >> setLivePharoMcpProfile: aProfileSymbol [

	aProfileSymbol == #none ifTrue: [
		self removeLivePharoMcpBridges.
		^ #(  ) ].
	(#( #readOnly #development #full ) includes: aProfileSymbol) ifFalse: [
		AIValidationError signal:
			'Unsupported live Pharo MCP profile: ' , aProfileSymbol printString ].
	self removeLivePharoMcpBridges.
	^ self addLivePharoMcpWithProfile: aProfileSymbol
]

{ #category : 'mcp' }
AIToolRegistry >> addMcpClient: anMcpClient [
	"External MCP clients default to trustReadOnlyAnnotations: false (fail-closed: all external tools require explicit user approval)."

	^ self
		  addMcpClient: anMcpClient
		  prefix: nil
		  trustReadOnlyAnnotations: false
]

{ #category : 'mcp' }
AIToolRegistry >> addMcpClient: anMcpClient prefix: prefixOrNil trustReadOnlyAnnotations: trustBoolean [

	| bridge |
	bridge := AIMcpToolBridge
		          onClient: anMcpClient
		          prefix: prefixOrNil
		          trustReadOnlyAnnotations: trustBoolean.
	^ self addMcpBridge: bridge
]

{ #category : 'registration' }
AIToolRegistry >> addReadOnlyToolNamed: aName description: aDescription schema: aSchemaOrDictOrNil handler: aBlock [

	| decl |
	decl := (AIToolDeclaration
		         named: aName
		         description: aDescription
		         schema: aSchemaOrDictOrNil
		         handler: aBlock)
		        beReadOnly;
		        yourself.
	^ self register: decl
]

{ #category : 'registration' }
AIToolRegistry >> addToolNamed: aName description: aDescription schema: aSchemaOrDictOrNil handler: aBlock [

	| decl |
	decl := AIToolDeclaration
		        named: aName
		        description: aDescription
		        schema: aSchemaOrDictOrNil
		        handler: aBlock.
	^ self register: decl
]

{ #category : 'private' }
AIToolRegistry >> allocateUniqueWireNameFor: rawCandidate [

	| sanitized base suffix candidate counter |
	sanitized := self class sanitizeBaseWireName: rawCandidate.
	(sanitized size <= 64 and: [
		 (declarationsByWireName includesKey: sanitized) not ]) ifTrue: [
		^ sanitized ].
	base := sanitized first: (sanitized size min: 56).
	counter := sanitized size > 64
		           ifTrue: [ 1 ]
		           ifFalse: [ 2 ].
	[
		suffix := '_' , counter printString.
		candidate := (base first: (base size min: 64 - suffix size)) , suffix.
		declarationsByWireName includesKey: candidate ] whileTrue: [
		counter := counter + 1 ].
	^ AIJsonValueSanitizer plainStringFrom: candidate
]

{ #category : 'converting' }
AIToolRegistry >> asGeminiToolsPayload [

	self isEmpty ifTrue: [ ^ nil ].
	^ { (OrderedDictionary new
		   at: 'functionDeclarations'
		   put: (self declarations collect: #asGeminiFunctionDeclaration);
		   yourself) }
]

{ #category : 'lifecycle' }
AIToolRegistry >> clear [

	self close.
	declarationsByWireName removeAll.
	declarationsByOriginalName removeAll.
	declarationsBySourceKey removeAll
]

{ #category : 'lifecycle' }
AIToolRegistry >> close [

	mcpBridges do: [ :bridge |
		[ bridge close ] on: Error do: [ ] ].
	mcpBridges removeAll
]

{ #category : 'lookup' }
AIToolRegistry >> declarationForWireName: aWireName [

	aWireName ifNil: [ ^ nil ].
	^ declarationsByWireName
		  at: aWireName asString
		  ifAbsent: [
			  declarationsByOriginalName
				  at: aWireName asString
				  ifAbsent: [ nil ] ]
]

{ #category : 'lookup' }
AIToolRegistry >> declarationNamed: aToolName [

	aToolName ifNil: [ ^ nil ].
	^ declarationsByOriginalName
		  at: aToolName asString
		  ifAbsent: [
			  declarationsByWireName
				  at: aToolName asString
				  ifAbsent: [ nil ] ]
]

{ #category : 'lookup' }
AIToolRegistry >> resolveWireNameForAllowedName: aNameString [

	| keyStr decl |
	keyStr := aNameString asString.
	decl := self declarationNamed: keyStr.
	^ decl
		  ifNil: [ keyStr ]
		  ifNotNil: [ decl wireName ]
]

{ #category : 'accessing' }
AIToolRegistry >> declarations [

	^ declarationsByWireName values asArray
]

{ #category : 'initialization' }
AIToolRegistry >> initialize [

	super initialize.
	declarationsByWireName := OrderedDictionary new.
	declarationsByOriginalName := OrderedDictionary new.
	declarationsBySourceKey := OrderedDictionary new.
	mcpBridges := OrderedCollection new
]

{ #category : 'testing' }
AIToolRegistry >> isEmpty [

	^ declarationsByWireName isEmpty
]

{ #category : 'accessing' }
AIToolRegistry >> mcpBridges [

	^ mcpBridges asArray
]

{ #category : 'testing' }
AIToolRegistry >> notEmpty [

	^ declarationsByWireName notEmpty
]

{ #category : 'registration' }
AIToolRegistry >> register: anAIToolDeclaration [

	^ self register: anAIToolDeclaration replace: false
]

{ #category : 'registration' }
AIToolRegistry >> register: anAIToolDeclaration replace: replaceBoolean [

	| srcKey existing assignedWire |
	srcKey := self sourceKeyFor: anAIToolDeclaration.
	existing := declarationsBySourceKey at: srcKey ifAbsent: [ nil ].
	existing ifNotNil: [
		replaceBoolean == true ifFalse: [
			AIValidationError signal:
				'Duplicate tool registration for ''' , anAIToolDeclaration name
				, ''' in source ''' , anAIToolDeclaration sourceName
				, '''. Use replace: to overwrite an existing tool.' ].
		declarationsByWireName removeKey: existing wireName ifAbsent: [ ].
		(declarationsByOriginalName at: existing name ifAbsent: [ nil ]) == existing
			ifTrue: [ declarationsByOriginalName removeKey: existing name ifAbsent: [ ] ].
		declarationsBySourceKey removeKey: srcKey ifAbsent: [ ] ].
	assignedWire := self allocateUniqueWireNameFor:
		                (anAIToolDeclaration rawWireCandidateIfAny ifNil: [
			                 anAIToolDeclaration name ]).
	anAIToolDeclaration wireName: assignedWire.
	declarationsByWireName at: assignedWire put: anAIToolDeclaration.
	(declarationsByOriginalName includesKey: anAIToolDeclaration name) ifFalse: [
		declarationsByOriginalName
			at: anAIToolDeclaration name
			put: anAIToolDeclaration ].
	declarationsBySourceKey at: srcKey put: anAIToolDeclaration.
	^ anAIToolDeclaration
]

{ #category : 'registration' }
AIToolRegistry >> replace: anAIToolDeclaration [

	^ self register: anAIToolDeclaration replace: true
]

{ #category : 'accessing' }
AIToolRegistry >> size [

	^ declarationsByWireName size
]

{ #category : 'private' }
AIToolRegistry >> sourceKeyFor: anAIToolDeclaration [

	^ (anAIToolDeclaration sourceName ifNil: [ 'local' ]) , '::'
	  , anAIToolDeclaration name
]
