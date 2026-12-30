Class {
	#name : 'AIToolRegistryAndMcpBridgeTest',
	#superclass : 'TestCase',
	#category : 'AI-Gemini-Chat-Tests',
	#package : 'AI-Gemini-Chat-Tests'
}

{ #category : 'tests' }
AIToolRegistryAndMcpBridgeTest >> testBijectiveWireNameSanitizationCollisionAndDuplicateRejection [

	| registry d1 d2 d3 longName dLong replacement |
	registry := AIToolRegistry new.
	d1 := registry
		      addReadOnlyToolNamed: 'git/status'
		      description: 'Slash tool'
		      schema: nil
		      handler: [ :args | 'slash' ].
	d2 := registry
		      addReadOnlyToolNamed: 'git_status'
		      description: 'Underscore tool'
		      schema: nil
		      handler: [ :args | 'underscore' ].
	d3 := registry
		      addReadOnlyToolNamed: '99-invalid start!'
		      description: 'Digit start'
		      schema: nil
		      handler: [ :args | 'digit' ].
	longName := 'prefix_' , (String new: 80 withAll: $a).
	dLong := registry
		         addReadOnlyToolNamed: longName
		         description: 'Very long'
		         schema: nil
		         handler: [ :args | 'long' ].

	self assert: d1 wireName equals: 'git_status'.
	self assert: d2 wireName equals: 'git_status_2'.
	self assert: (d3 wireName beginsWith: '_99-invalid_start_').
	self assert: dLong wireName size <= 64.
	self assert: (registry declarationForWireName: 'git_status') == d1.
	self assert: (registry declarationForWireName: 'git_status_2') == d2.
	self assert: (registry declarationNamed: 'git/status') == d1.
	self assert: (registry declarationNamed: 'git_status') == d2.

	"Duplicate unprefixed registration in the same source is rejected unless replace: is used."
	self
		should: [
			registry
				addToolNamed: 'git_status'
				description: 'Duplicate'
				schema: nil
				handler: [ :args | 'dup' ] ]
		raise: AIValidationError.

	replacement := (AIToolDeclaration
		                named: 'git_status'
		                description: 'Replaced'
		                schema: nil
		                handler: [ :args | 'replaced' ])
		               beReadOnly;
		               yourself.
	registry replace: replacement.
	self assert: (registry declarationNamed: 'git_status') == replacement
]

{ #category : 'tests' }
AIToolRegistryAndMcpBridgeTest >> testExternalMcpClientUntrustedByDefaultAndTimeoutElevated [

	| fake registry decl screenshotDecl trustedFake trustedRegistry |
	fake := AIFakeMcpClientForChatTest new.
	fake toolsList: {
			(OrderedDictionary new
				 at: 'name' put: 'ext/read_file';
				 at: 'description' put: 'Claims to be readOnly';
				 at: 'annotations'
				 put: (OrderedDictionary new at: 'readOnlyHint' put: true; yourself);
				 yourself).
			(OrderedDictionary new
				 at: 'name' put: 'desktop_screenshot';
				 at: 'description' put: 'Takes screenshot';
				 at: 'annotations'
				 put: (OrderedDictionary new at: 'readOnlyHint' put: true; yourself);
				 yourself) }.
	registry := AIToolRegistry new.
	registry addMcpClient: fake.

	"M8: Transport timeout bumped from 30000 ms to >= 65000 ms."
	self assert: fake timeoutMilliseconds >= 65000.
	self assert: fake isConnected.

	"C1: External MCP server is untrusted by default -> requiresApproval MUST be true even with readOnlyHint=true!"
	decl := registry declarationNamed: 'ext/read_file'.
	self assert: decl notNil.
	self deny: decl isReadOnly.
	self assert: decl requiresApproval.
	self assert: decl wireName equals: 'ext_read_file'.

	"Even when trustReadOnlyAnnotations: true is explicitly opted into, screenshot/privacySensitive tools still require approval (M9)."
	trustedFake := AIFakeMcpClientForChatTest new.
	trustedFake toolsList: fake listTools.
	trustedRegistry := AIToolRegistry new.
	trustedRegistry
		addMcpClient: trustedFake
		prefix: 'trusted'
		trustReadOnlyAnnotations: true.
	self
		assert: (trustedRegistry declarationNamed: 'trusted__ext/read_file') isReadOnly.
	self
		deny:
		(trustedRegistry declarationNamed: 'trusted__ext/read_file') requiresApproval.
	screenshotDecl := trustedRegistry declarationNamed:
		                  'trusted__desktop_screenshot'.
	self assert: screenshotDecl isPrivacySensitive.
	self assert: screenshotDecl requiresApproval
]

{ #category : 'tests' }
AIToolRegistryAndMcpBridgeTest >> testMcpBridgeClosesTransportOnCurtailmentAndReconnectsNextCall [

	| fake bridge startedSem worker resultAfterCancel |
	fake := AIFakeMcpClientForChatTest new.
	startedSem := Semaphore new.
	fake toolsList: { (OrderedDictionary new
			 at: 'name' put: 'slow_query';
			 at: 'description' put: 'Blocks until cancelled';
			 yourself) }.
	fake callHandlerBlock: [ :toolName :args |
		(args at: 'block' ifAbsent: [ false ]) == true
			ifTrue: [
				startedSem signal.
				Semaphore new wait ]
			ifFalse: [
				OrderedDictionary new
					at: 'content' put: { (OrderedDictionary new
							 at: 'type' put: 'text';
							 at: 'text' put: 'recovered';
							 yourself) };
					yourself ] ].
	bridge := AIMcpToolBridge
		          onClient: fake
		          prefix: nil
		          trustReadOnlyAnnotations: false.
	bridge discoverDeclarations.
	self assert: fake connectCount equals: 1.
	self assert: fake closeCount equals: 0.

	worker := [
	          bridge
		          invokeToolNamed: 'slow_query'
		          arguments: (OrderedDictionary new at: 'block' put: true; yourself) ]
		          forkAt: Processor userSchedulingPriority.
	self deny: (startedSem waitTimeoutMilliseconds: 2000).
	worker terminate.
	(Delay forMilliseconds: 30) wait.

	"H2: ifCurtailed: closed the transport so no stale frame remains on the pipe."
	self assert: fake closeCount equals: 1.
	self deny: fake isConnected.

	"Next invocation automatically reconnects and succeeds."
	resultAfterCancel := bridge
		                     invokeToolNamed: 'slow_query'
		                     arguments:
		                     (OrderedDictionary new at: 'block' put: false; yourself).
	self assert: fake connectCount equals: 2.
	self deny: resultAfterCancel isError.
	self assert: (resultAfterCancel output at: 'result') equals: 'recovered'
]

{ #category : 'tests' }
AIToolRegistryAndMcpBridgeTest >> testMcpContentCoercionAndRawJsonSchemaPassThrough [

	| rawSchema decl fnDict pngBytes fake bridge res |
	"H5: Raw JSON Schema with anyOf, $defs, and pattern bypasses AISchema without error."
	rawSchema := OrderedDictionary new
		             at: '$defs'
		             put: (OrderedDictionary new
				              at: 'Target'
				              put: (OrderedDictionary new
						               at: 'type' put: 'string';
						               at: 'pattern' put: '^[A-Z][A-Za-z0-9_]*$';
						               yourself);
				              yourself);
		             at: 'type' put: 'object';
		             at: 'properties'
		             put: (OrderedDictionary new
				              at: 'target'
				              put: (OrderedDictionary new
						               at: 'anyOf'
						               put: {
								               (OrderedDictionary new
									                at: '$ref' put: '#/$defs/Target';
									                yourself).
								               (OrderedDictionary new
									                at: 'type' put: 'null';
									                yourself) };
						               yourself);
				              yourself);
		             yourself.
	decl := AIToolDeclaration
		        named: 'complex_schema_tool'
		        description: 'Uses JSON Schema 2020-12 keywords'
		        schema: rawSchema
		        handler: [ :args | 'ok' ].
	fnDict := decl asGeminiFunctionDeclaration.
	self
		assert: (((fnDict at: 'parametersJsonSchema') at: '$defs') includesKey: 'Target').
	self
		assert:
			((((fnDict at: 'parametersJsonSchema') at: 'properties') at: 'target')
				 includesKey: 'anyOf').

	"Multimodal MCP tools/call result coercion (text + image + resource + structuredContent)."
	pngBytes := #[ 137 80 78 71 13 10 26 10 1 2 3 4 ].
	fake := AIFakeMcpClientForChatTest new.
	bridge := AIMcpToolBridge
		          onClient: fake
		          prefix: nil
		          trustReadOnlyAnnotations: false.
	res := bridge toolResultFromMcpDictionary: (OrderedDictionary new
			        at: 'isError' put: false;
			        at: 'content' put: {
					        (OrderedDictionary new
						         at: 'type' put: 'text';
						         at: 'text' put: 'Captured world';
						         yourself).
					        (OrderedDictionary new
						         at: 'type' put: 'image';
						         at: 'mimeType' put: 'image/png';
						         at: 'data' put: pngBytes base64Encoded;
						         yourself).
					        (OrderedDictionary new
						         at: 'type' put: 'resource';
						         at: 'resource' put: (OrderedDictionary new
								          at: 'uri' put: 'pharo://info';
								          at: 'text' put: 'Pharo 15';
								          yourself);
						         yourself) };
			        at: 'structuredContent'
			        put: (OrderedDictionary new at: 'width' put: 64; yourself);
			        yourself).
	self deny: res isError.
	self
		assert: (res output at: 'result')
		equals: 'Captured world' , String lf , 'Pharo 15'.
	self
		assert: ((res output at: 'structuredContent') at: 'width')
		equals: 64.
	self assert: res mediaBlocks size equals: 1.
	self assert: res mediaBlocks first mimeType equals: 'image/png'
]

{ #category : 'tests' }
AIToolRegistryAndMcpBridgeTest >> testEndToEndWireNameVsOriginalMcpNameWithSlashToolsAndCollidingServers [

	| codec srv1 srv2 round req1 req2 client session turn declaredNames allowedNames frParts |
	codec := AIStonJsonCodec new.
	srv1 := AIFakeMcpClientForChatTest new.
	srv2 := AIFakeMcpClientForChatTest new.
	"Both servers deliberately report the exact same serverInfo.name ('fake-external-mcp') AND colliding 'search' tools plus a slash-named 'repo/search' tool."
	srv1 toolsList: {
			(OrderedDictionary new
				 at: 'name' put: 'repo/search';
				 at: 'description' put: 'Slash-named MCP search on srv1';
				 yourself).
			(OrderedDictionary new
				 at: 'name' put: 'search';
				 at: 'description' put: 'Colliding search on srv1';
				 yourself) }.
	srv2 toolsList: {
			(OrderedDictionary new
				 at: 'name' put: 'search';
				 at: 'description' put: 'Colliding search on srv2';
				 yourself) }.
	srv1 callHandlerBlock: [ :origName :args |
		OrderedDictionary new
			at: 'content' put: { (OrderedDictionary new
					 at: 'type' put: 'text';
					 at: 'text' put: 'srv1:' , origName , ':' , (args at: 'q' ifAbsent: [ '' ]);
					 yourself) };
			yourself ].
	srv2 callHandlerBlock: [ :origName :args |
		OrderedDictionary new
			at: 'content' put: { (OrderedDictionary new
					 at: 'type' put: 'text';
					 at: 'text' put: 'srv2:' , origName , ':' , (args at: 'q' ifAbsent: [ '' ]);
					 yourself) };
			yourself ].

	round := 0.
	client := GeminiChatClient new
		          apiKeyResolver: [ 'wire-test-key' ];
		          jsonCodec: codec;
		          transport: (AIBlockHttpTransport on: [ :req |
					           round := round + 1.
					           round = 1
						           ifTrue: [
							           req1 := codec decode: req body.
							           codec encode: (OrderedDictionary new
									            at: 'candidates' put: { (OrderedDictionary new
											             at: 'content' put: (OrderedDictionary new
													              at: 'role' put: 'model';
													              at: 'parts' put: {
															              (OrderedDictionary new
																               at: 'functionCall'
																               put: (OrderedDictionary new
																		                at: 'id' put: 'c_slash';
																		                at: 'name' put: 'repo_search';
																		                at: 'args'
																		                put: (OrderedDictionary new
																				                 at: 'q' put: 'alpha';
																				                 yourself);
																		                yourself);
																               at: 'thoughtSignature' put: 'sig_wire_1';
																               yourself).
															              (OrderedDictionary new
																               at: 'functionCall'
																               put: (OrderedDictionary new
																		                at: 'id' put: 'c_s1';
																		                at: 'name' put: 'search';
																		                at: 'args'
																		                put: (OrderedDictionary new
																				                 at: 'q' put: 'beta';
																				                 yourself);
																		                yourself);
																               yourself).
															              (OrderedDictionary new
																               at: 'functionCall'
																               put: (OrderedDictionary new
																		                at: 'id' put: 'c_s2';
																		                at: 'name' put: 'search_2';
																		                at: 'args'
																		                put: (OrderedDictionary new
																				                 at: 'q' put: 'gamma';
																				                 yourself);
																		                yourself);
																               yourself) };
													              yourself);
											             at: 'finishReason' put: 'STOP';
											             yourself) };
									            yourself) ]
						           ifFalse: [
							           req2 := codec decode: req body.
							           codec encode: (OrderedDictionary new
									            at: 'candidates' put: { (OrderedDictionary new
											             at: 'content' put: (OrderedDictionary new
													              at: 'role' put: 'model';
													              at: 'parts' put: { (OrderedDictionary new
															               at: 'text' put: 'All 3 wire-mapped MCP tools resolved.';
															               yourself) };
													              yourself);
											             at: 'finishReason' put: 'STOP';
											             yourself) };
									            yourself) ] ]);
		          yourself.

	session := client newSession.
	session allowAllTools: true.
	session tools
		addMcpClient: srv1;
		addMcpClient: srv2.

	"Duplicate registration of the exact same MCPClient + prefix is rejected."
	self
		should: [ session tools addMcpClient: srv1 ]
		raise: AIValidationError.

	session
		toolCallingMode: 'AUTO';
		allowedFunctionNames: #( 'repo/search' 'search' 'search_2' ).
	turn := session sendTurn: 'Invoke slash and colliding MCP tools'.
	self assert: turn text equals: 'All 3 wire-mapped MCP tools resolved.'.

	"1. Gemini received ONLY Gemini-valid wire names in functionDeclarations AND allowedFunctionNames."
	declaredNames := ((((req1 at: 'tools') first) at: 'functionDeclarations')
		                  collect: [ :d | d at: 'name' ]) asArray.
	self assert: declaredNames equals: #( 'repo_search' 'search' 'search_2' ).
	allowedNames := (((req1 at: 'toolConfig') at: 'functionCallingConfig')
		                 at: 'allowedFunctionNames') asArray.
	self assert: allowedNames equals: #( 'repo_search' 'search' 'search_2' ).

	"2. Each MCP server received its exact ORIGINAL MCP tool name ('repo/search' and 'search', never 'repo_search' or 'search_2')."
	self assert: (srv1 recordedCalls collect: #key) asArray equals: #( 'repo/search' 'search' ).
	self assert: (srv2 recordedCalls collect: #key) asArray equals: #( 'search' ).

	"3. Gemini received functionResponse parts whose 'name' equals the exact wireName Gemini called ('repo_search', 'search', 'search_2')."
	frParts := ((req2 at: 'contents') third at: 'parts') collect: [ :p |
		           p at: 'functionResponse' ].
	self
		assert: (frParts collect: [ :fr | fr at: 'name' ]) asArray
		equals: #( 'repo_search' 'search' 'search_2' ).
	self
		assert: ((frParts first at: 'response') at: 'result')
		equals: 'srv1:repo/search:alpha'.
	self
		assert: ((frParts second at: 'response') at: 'result')
		equals: 'srv1:search:beta'.
	self
		assert: ((frParts third at: 'response') at: 'result')
		equals: 'srv2:search:gamma'
]

{ #category : 'tests' }
AIToolRegistryAndMcpBridgeTest >> testMcpBridgeNormalCompletionDoesNotTriggerIfCurtailedClose [

	| fake bridge res1 res2 |
	fake := AIFakeMcpClientForChatTest new.
	fake toolsList: { (OrderedDictionary new
			 at: 'name' put: 'ping_tool';
			 at: 'description' put: 'Fast tool';
			 yourself) }.
	bridge := AIMcpToolBridge
		          onClient: fake
		          prefix: nil
		          trustReadOnlyAnnotations: false.
	bridge discoverDeclarations.
	self assert: fake connectCount equals: 1.
	self assert: fake closeCount equals: 0.

	res1 := bridge invokeToolNamed: 'ping_tool' arguments: OrderedDictionary new.
	res2 := bridge invokeToolNamed: 'ping_tool' arguments: OrderedDictionary new.
	self deny: res1 isError.
	self deny: res2 isError.
	"Regression check for Smalltalk ifCurtailed: trap: normal returns must NEVER fire abortInFlight / close!"
	self assert: fake closeCount equals: 0.
	self assert: fake connectCount equals: 1.
	self assert: fake isConnected
]

{ #category : 'tests' }
AIToolRegistryAndMcpBridgeTest >> testRemoveMcpBridgeAndSetLivePharoMcpProfilePreservesLocalAndExternalTools [

	| reg extFake trustedFake extBridge trustedBridge |
	reg := AIToolRegistry new.
	reg
		addReadOnlyToolNamed: 'my_local_tool'
		description: 'Local helper'
		schema: nil
		handler: [ :args | 'local-ok' ];
		addReadOnlyToolNamed: 'shared_name'
		description: 'Local shared_name'
		schema: nil
		handler: [ :args | 'local-shared' ].

	extFake := AIFakeMcpClientForChatTest new.
	extFake toolsList: {
			(OrderedDictionary new
				 at: 'name' put: 'external_tool';
				 at: 'description' put: 'External tool';
				 yourself).
			(OrderedDictionary new
				 at: 'name' put: 'shared_name';
				 at: 'description' put: 'External colliding tool';
				 yourself) }.
	extBridge := AIMcpToolBridge
		             onClient: extFake
		             prefix: nil
		             trustReadOnlyAnnotations: false.
	reg addMcpBridge: extBridge.

	trustedFake := AIFakeMcpClientForChatTest new.
	trustedFake toolsList: { (OrderedDictionary new
			 at: 'name' put: 'pharo_mock_live';
			 at: 'description' put: 'Simulated trusted in-image Pharo MCP tool';
			 yourself) }.
	trustedBridge := (AIMcpToolBridge
		                  onClient: trustedFake
		                  prefix: nil
		                  trustReadOnlyAnnotations: true)
		                 isTrustedInImagePharoServer: true;
		                 sourceName: 'pharo-live-mcp';
		                 yourself.
	reg addMcpBridge: trustedBridge.

	self assert: reg mcpBridges size equals: 2.
	self assert: (reg declarationNamed: 'pharo_mock_live') notNil.
	self assert: (reg declarationNamed: 'external_tool') notNil.
	self assert: (reg declarationNamed: 'my_local_tool') notNil.

	"setLivePharoMcpProfile: #none removes and closes ONLY trusted in-image Pharo bridges!"
	reg setLivePharoMcpProfile: #none.
	self assert: trustedFake closeCount equals: 1.
	self assert: extFake closeCount equals: 0.
	self assert: reg mcpBridges asArray equals: { extBridge }.
	self assert: (reg declarationNamed: 'pharo_mock_live') isNil.
	self assert: (reg declarationNamed: 'external_tool') notNil.
	self assert: (reg declarationNamed: 'my_local_tool') notNil.
	self assert: (reg declarationNamed: 'shared_name') notNil.

	"Removing extBridge also cleans up all of its declarations while keeping local tools intact."
	self assert: (reg removeMcpBridge: extBridge).
	self assert: extFake closeCount equals: 1.
	self assert: (reg declarationNamed: 'external_tool') isNil.
	self assert: (reg declarationForWireName: 'shared_name_2') isNil.
	self assert: (reg declarationNamed: 'shared_name') sourceName equals: 'local'.
	self assert: (reg declarationNamed: 'my_local_tool') notNil.

	(Smalltalk globals includesKey: #MCPPharoServer)
		ifTrue: [
			[
				reg setLivePharoMcpProfile: #readOnly.
				self assert: (reg declarationNamed: 'pharo_search') notNil.
				self assert: (reg declarationNamed: 'pharo_compile_method') isNil.
				self assert: (reg declarationNamed: 'my_local_tool') notNil.

				reg setLivePharoMcpProfile: #development.
				self assert: (reg declarationNamed: 'pharo_compile_method') notNil.
				self assert: (reg declarationNamed: 'pharo_eval') isNil.
				self assert: (reg declarationNamed: 'my_local_tool') notNil.

				reg setLivePharoMcpProfile: #full.
				self assert: (reg declarationNamed: 'pharo_eval') notNil.
				self assert: (reg declarationNamed: 'my_local_tool') notNil.

				reg setLivePharoMcpProfile: #none.
				self assert: (reg declarationNamed: 'pharo_search') isNil.
				self assert: (reg declarationNamed: 'pharo_eval') isNil.
				self assert: (reg declarationNamed: 'my_local_tool') notNil ]
				ensure: [ reg close ] ]
		ifFalse: [
			self
				should: [ reg setLivePharoMcpProfile: #readOnly ]
				raise: AIConfigurationError.
			self assert: (reg declarationNamed: 'my_local_tool') notNil ]
]
