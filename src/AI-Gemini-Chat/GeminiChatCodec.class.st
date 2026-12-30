"
I isolate the Gemini REST `v1beta` `:generateContent` wire format for multi-turn chat, function calling, thinking parts (`thought` + `thoughtSignature`), and multimodal `functionResponse` turns.

Hardened invariants:
- Sanitizes every outgoing request payload through `AIJsonValueSanitizer` so `AIStonJsonCodec` and `AISimdJsonCodec` serialize identical JSON even on shared DAG arrays/dictionaries, Symbols, or Fractions.
- Prunes base64 media payloads from older tool-response turns (`retainRecentToolMediaTurns`) and bounds oversized tool string outputs (`maxToolOutputCharacters`) while keeping all model `rawParts` (`thoughtSignature`) 100% intact.
- Coalesces adjacent `'role' = 'user'` content entries on the wire (for example, when a new user prompt follows an interrupted turn whose last committed entry was a `functionResponse` user turn) so turn alternation remains strictly valid.
- Implements an explicit `finishReason` dispatch table covering all safety codes (`AISafetyError` with `finishMessage`), `MAX_TOKENS` (never executing partial `functionCall` parts), retryable malformed call codes (`AIMalformedFunctionCallError`), protocol failure codes (`TOO_MANY_TOOL_CALLS`, `MISSING_THOUGHT_SIGNATURE`, `CONTINUATION`), and empty/thought-only `STOP` candidates.
"
Class {
	#name : 'GeminiChatCodec',
	#superclass : 'Object',
	#instVars : [
		'contentCodec'
	],
	#category : 'AI-Gemini-Chat-Codec',
	#package : 'AI-Gemini-Chat',
	#tag : 'Codec'
}

{ #category : 'constants' }
GeminiChatCodec class >> malformedFunctionCallFinishReasons [

	^ #( 'MALFORMED_FUNCTION_CALL' 'UNEXPECTED_TOOL_CALL' 'MALFORMED_RESPONSE' )
]

{ #category : 'constants' }
GeminiChatCodec class >> protocolErrorFinishReasons [

	^ #( 'TOO_MANY_TOOL_CALLS' 'MISSING_THOUGHT_SIGNATURE' )
]

{ #category : 'constants' }
GeminiChatCodec class >> safetyFinishReasons [

	^ #( 'SAFETY' 'RECITATION' 'BLOCKLIST' 'PROHIBITED_CONTENT' 'SPII'
	     'IMAGE_SAFETY' 'LANGUAGE' 'IMAGE_PROHIBITED_CONTENT'
	     'IMAGE_RECITATION' 'IMAGE_OTHER' 'NO_IMAGE' 'ESCALATION'
	     'PUP_LIMITED_DISABLED' )
]

{ #category : 'private' }
GeminiChatCodec >> coalesceAdjacentUserContents: contentDictionaries [

	| coalesced |
	coalesced := OrderedCollection new: contentDictionaries size.
	contentDictionaries do: [ :entry |
		| prev |
		prev := coalesced ifEmpty: [ nil ] ifNotEmpty: [ coalesced last ].
		(prev notNil and: [
			 (prev at: 'role' ifAbsent: [ '' ]) = 'user' and: [
				 (entry at: 'role' ifAbsent: [ '' ]) = 'user' ] ])
			ifTrue: [
				| mergedParts |
				mergedParts := (prev at: 'parts' ifAbsent: [ #(  ) ])
				               , (entry at: 'parts' ifAbsent: [ #(  ) ]).
				prev at: 'parts' put: mergedParts ]
			ifFalse: [ coalesced add: entry ] ].
	^ coalesced asArray
]

{ #category : 'accessing' }
GeminiChatCodec >> contentCodec [

	^ contentCodec
]

{ #category : 'decoding' }
GeminiChatCodec >> decodeHttpResponse: anAIHttpResponse model: aModelString toolRegistry: anAIToolRegistryOrNil jsonCodec: anAIJsonCodec [

	| parsed candidates candidate finishReason upperReason finishMessage rawContent rawParts cleanParts calls usage modelMsg |
	anAIHttpResponse isSuccess ifFalse: [
		contentCodec
			signalHttpErrorFor: anAIHttpResponse
			jsonCodec: anAIJsonCodec ].
	parsed := anAIJsonCodec decode: anAIHttpResponse body.
	(parsed isNil or: [ parsed isDictionary not ]) ifTrue: [
		AIResponseFormatError signal:
			'Gemini generateContent response must be a JSON object.' ].
	contentCodec checkPromptFeedback: parsed httpResponse: anAIHttpResponse.
	candidates := parsed at: 'candidates' ifAbsent: [ #(  ) ].
	(candidates isCollection and: [ candidates notEmpty ]) ifFalse: [
		AIResponseFormatError signal:
			'Gemini generateContent response contains no candidates.' ].
	candidate := candidates first.
	candidate isDictionary ifFalse: [
		AIResponseFormatError signal:
			'Gemini candidate entry must be a JSON object.' ].
	finishReason := ((candidate
		                  at: 'finishReason'
		                  ifAbsent: [ candidate at: 'finish_reason' ifAbsent: [ 'STOP' ] ])
		                 ifNil: [ 'STOP' ]) asString trimBoth.
	finishReason isEmpty ifTrue: [ finishReason := 'STOP' ].
	upperReason := finishReason asUppercase.
	finishMessage := candidate
		                 at: 'finishMessage'
		                 ifAbsent: [ candidate at: 'finish_message' ifAbsent: [ nil ] ].
	finishMessage ifNotNil: [ finishMessage := finishMessage asString ].

	(self class safetyFinishReasons includes: upperReason) ifTrue: [
		| errMsg |
		errMsg := (finishMessage notNil and: [ finishMessage notEmpty ])
			          ifTrue: [
			          'Candidate stopped due to ' , finishReason , ': ' , finishMessage ]
			          ifFalse: [ 'Candidate stopped due to ' , finishReason ].
		(AISafetyError
			 statusCode: anAIHttpResponse statusCode
			 apiErrorCode: finishReason
			 apiErrorMessage: errMsg
			 responseBody: anAIHttpResponse body
			 headers: anAIHttpResponse headers) signal ].

	(self class malformedFunctionCallFinishReasons includes: upperReason) ifTrue: [
		(AIMalformedFunctionCallError
			 finishReason: finishReason
			 finishMessage: finishMessage) signal ].

	(self class protocolErrorFinishReasons includes: upperReason) ifTrue: [
		| msg |
		msg := 'Gemini candidate failed with finishReason=' , finishReason.
		(finishMessage notNil and: [ finishMessage notEmpty ]) ifTrue: [
			msg := msg , ': ' , finishMessage ].
		AIResponseFormatError signal: msg ].

	upperReason = 'CONTINUATION' ifTrue: [
		| msg |
		msg := 'Gemini candidate returned finishReason=CONTINUATION; continuation token resumption is not supported.'.
		(finishMessage notNil and: [ finishMessage notEmpty ]) ifTrue: [
			msg := msg , ' (' , finishMessage , ')' ].
		AIResponseFormatError signal: msg ].

	(#( 'STOP' 'MAX_TOKENS' ) includes: upperReason) ifFalse: [
		| msg |
		msg := 'Unsupported Gemini finishReason: ' , finishReason.
		(finishMessage notNil and: [ finishMessage notEmpty ]) ifTrue: [
			msg := msg , ' (' , finishMessage , ')' ].
		AIResponseFormatError signal: msg ].

	rawContent := candidate at: 'content' ifAbsent: [ nil ].
	rawParts := rawContent isDictionary
		            ifTrue: [ rawContent at: 'parts' ifAbsent: [ #(  ) ] ]
		            ifFalse: [ #(  ) ].
	rawParts isCollection ifFalse: [ rawParts := #(  ) ].
	cleanParts := OrderedCollection new: rawParts size.
	rawParts do: [ :part |
		part isDictionary ifFalse: [
			AIResponseFormatError signal:
				'Gemini candidate content.parts element must be a JSON object.' ].
		cleanParts add: part ].

	usage := AIUsage fromGeminiUsageMetadata:
		         (parsed
			          at: 'usageMetadata'
			          ifAbsent: [ parsed at: 'usage_metadata' ifAbsent: [ nil ] ]).

	upperReason = 'MAX_TOKENS' ifTrue: [
		| safeTruncatedParts |
		"Never execute partial/truncated functionCall parts on MAX_TOKENS, and omit them from committed history so history never holds an unmatched functionCall."
		safeTruncatedParts := (cleanParts reject: [ :p |
			                       p includesKey: 'functionCall' ]) asArray.
		modelMsg := GeminiChatMessage
			            modelRawParts: safeTruncatedParts
			            toolCalls: #(  ).
		^ GeminiChatResponse new
			  message: modelMsg;
			  finishReason: finishReason;
			  finishMessage: finishMessage;
			  isTruncated: true;
			  usage: usage;
			  model: aModelString;
			  rawDictionary: parsed;
			  yourself ].

	calls := OrderedCollection new.
	cleanParts do: [ :part |
		(part includesKey: 'functionCall') ifTrue: [
			| call |
			call := AIToolCall fromGeminiPartDictionary: part.
			anAIToolRegistryOrNil ifNotNil: [
				(anAIToolRegistryOrNil declarationForWireName: call wireName)
					ifNotNil: [ :decl | call toolName: decl name ] ].
			calls add: call ] ].
	modelMsg := GeminiChatMessage
		            modelRawParts: cleanParts asArray
		            toolCalls: calls asArray.
	^ GeminiChatResponse new
		  message: modelMsg;
		  finishReason: finishReason;
		  finishMessage: finishMessage;
		  isTruncated: false;
		  usage: usage;
		  model: aModelString;
		  rawDictionary: parsed;
		  yourself
]

{ #category : 'encoding' }
GeminiChatCodec >> encodeContentsFromMessages: messagesArray supportsMultimodalFunctionResponses: supportsMultimodalBoolean retainRecentToolMediaTurns: retainTurnsOrNil maxToolOutputCharacters: maxCharsOrNil [

	| mediaIndices retainedSet rawContents |
	mediaIndices := OrderedCollection new.
	messagesArray withIndexDo: [ :msg :idx |
		(msg isToolResponseMessage and: [ msg hasMediaBlocks ]) ifTrue: [
			mediaIndices add: idx ] ].
	retainedSet := Set new.
	retainTurnsOrNil
		ifNil: [ retainedSet addAll: mediaIndices ]
		ifNotNil: [ :keepCount |
			keepCount > 0 ifTrue: [
				| startIdx |
				startIdx := (mediaIndices size - keepCount + 1) max: 1.
				startIdx to: mediaIndices size do: [ :pos |
					retainedSet add: (mediaIndices at: pos) ] ] ].
	rawContents := OrderedCollection new: messagesArray size.
	messagesArray withIndexDo: [ :msg :idx |
		| opts |
		opts := OrderedDictionary new
			        at: #supportsMultimodalFunctionResponses put: supportsMultimodalBoolean;
			        at: #includeMedia put: (retainedSet includes: idx);
			        at: #maxToolOutputCharacters put: maxCharsOrNil;
			        yourself.
		rawContents add: (msg asGeminiContentDictionaryWithOptions: opts) ].
	^ self coalesceAdjacentUserContents: rawContents
]

{ #category : 'encoding' }
GeminiChatCodec >> encodeRequestForMessages: messagesArray systemInstruction: instructionsOrNil tools: anAIToolRegistryOrNil toolCallingMode: modeOrNil allowedFunctionNames: allowedNamesOrNil temperature: tempOrNil maxOutputTokens: maxTokensOrNil thinkingLevel: thinkingLevelOrNil supportsMultimodalFunctionResponses: supportsMultimodalBoolean retainRecentToolMediaTurns: retainTurnsOrNil maxToolOutputCharacters: maxCharsOrNil [

	| payload genConfig fcConfig |
	(messagesArray isNil or: [ messagesArray isEmpty ]) ifTrue: [
		AIValidationError signal:
			'Gemini generateContent requires at least one message in contents.' ].
	payload := OrderedDictionary new.
	(instructionsOrNil notNil and: [ instructionsOrNil asString notEmpty ])
		ifTrue: [
			payload
				at: 'systemInstruction'
				put: (contentCodec encodeContent: instructionsOrNil asString) ].
	payload
		at: 'contents'
		put: (self
				 encodeContentsFromMessages: messagesArray
				 supportsMultimodalFunctionResponses: supportsMultimodalBoolean
				 retainRecentToolMediaTurns: retainTurnsOrNil
				 maxToolOutputCharacters: maxCharsOrNil).
	(anAIToolRegistryOrNil notNil and: [ anAIToolRegistryOrNil notEmpty ])
		ifTrue: [ payload at: 'tools' put: anAIToolRegistryOrNil asGeminiToolsPayload ].
	modeOrNil ifNotNil: [
		fcConfig := OrderedDictionary new
			            at: 'mode' put: modeOrNil asString asUppercase;
			            yourself.
		(allowedNamesOrNil notNil and: [ allowedNamesOrNil notEmpty ]) ifTrue: [
			| resolvedAllowed |
			resolvedAllowed := allowedNamesOrNil collect: [ :rawAllowed |
				                   | keyStr |
				                   keyStr := rawAllowed asString.
				                   anAIToolRegistryOrNil
					                   ifNil: [ keyStr ]
					                   ifNotNil: [ :reg | reg resolveWireNameForAllowedName: keyStr ] ].
			fcConfig at: 'allowedFunctionNames' put: resolvedAllowed asArray ].
		payload
			at: 'toolConfig'
			put: (OrderedDictionary new
					 at: 'functionCallingConfig' put: fcConfig;
					 yourself) ].
	genConfig := OrderedDictionary new.
	tempOrNil ifNotNil: [ genConfig at: 'temperature' put: tempOrNil asFloat ].
	maxTokensOrNil ifNotNil: [
		genConfig at: 'maxOutputTokens' put: maxTokensOrNil asInteger ].
	thinkingLevelOrNil ifNotNil: [ :lvl |
		genConfig
			at: 'thinkingConfig'
			put: (OrderedDictionary new
					 at: 'thinkingLevel' put: lvl asString asUppercase;
					 yourself) ].
	genConfig notEmpty ifTrue: [ payload at: 'generationConfig' put: genConfig ].
	^ AIJsonValueSanitizer sanitizeForJsonEncoding: payload
]

{ #category : 'initialization' }
GeminiChatCodec >> initialize [

	super initialize.
	contentCodec := AIGeminiContentCodec new
]

{ #category : 'encoding' }
GeminiChatCodec >> qualifiedModelNameFor: aModelString [

	(aModelString isNil or: [ aModelString isString not or: [ aModelString isEmpty ] ])
		ifTrue: [
			AIConfigurationError signal:
				'Gemini chat model must be a non-empty String.' ].
	((aModelString beginsWith: 'models/') or: [
		 aModelString beginsWith: 'tunedModels/' ]) ifTrue: [ ^ aModelString ].
	^ 'models/' , aModelString
]
