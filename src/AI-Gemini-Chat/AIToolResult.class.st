"
I hold the sanitized JSON-safe `output` (`OrderedDictionary`), optional `mediaBlocks` (`Array` of `AIMediaContent`), error/cancellation flags, and execution `durationMilliseconds` for a single `AIToolCall`, and encode Gemini `v1beta` `functionResponse` parts (supporting both nested multimodal `functionResponse.parts` and sibling `inlineData` fallback, plus context-size truncation and historical media pruning).
"
Class {
	#name : 'AIToolResult',
	#superclass : 'Object',
	#instVars : [
		'toolCall',
		'output',
		'mediaBlocks',
		'isError',
		'wasCancelled',
		'wasInFlightWhenCancelled',
		'wasDenied',
		'durationMilliseconds'
	],
	#category : 'AI-Gemini-Chat-Tools',
	#package : 'AI-Gemini-Chat',
	#tag : 'Tools'
}

{ #category : 'instance creation' }
AIToolResult class >> cancelledBeforeExecutionFor: anAIToolCall [

	^ self new
		  toolCall: anAIToolCall;
		  isError: true;
		  wasCancelled: true;
		  wasInFlightWhenCancelled: false;
		  output: (OrderedDictionary new
				   at: 'error'
				   put: 'Cancelled before execution; tool did not run.';
				   yourself);
		  yourself
]

{ #category : 'instance creation' }
AIToolResult class >> cancelledInFlightFor: anAIToolCall [

	^ self new
		  toolCall: anAIToolCall;
		  isError: true;
		  wasCancelled: true;
		  wasInFlightWhenCancelled: true;
		  output: (OrderedDictionary new
				   at: 'error'
				   put: 'Cancelled while tool was executing; side-effect outcome unknown.';
				   yourself);
		  yourself
]

{ #category : 'private' }
AIToolResult class >> coerceHeadlessVisualOrNil: anObject [

	| formClass morphClass pngWriterClass targetForm pngBytes |
	formClass := Smalltalk globals at: #Form ifAbsent: [ nil ].
	morphClass := Smalltalk globals at: #Morph ifAbsent: [ nil ].
	targetForm := (formClass notNil and: [ anObject isKindOf: formClass ])
		              ifTrue: [ anObject ]
		              ifFalse: [
			              (morphClass notNil and: [ anObject isKindOf: morphClass ])
				              ifTrue: [
					              (anObject respondsTo: #imageForm)
						              ifTrue: [ [ anObject imageForm ] on: Error do: [ nil ] ]
						              ifFalse: [ nil ] ]
				              ifFalse: [ nil ] ].
	targetForm ifNil: [
		((formClass notNil and: [ anObject isKindOf: formClass ]) or: [
			 morphClass notNil and: [ anObject isKindOf: morphClass ] ]) ifTrue: [
			^ #headlessImageConversionUnavailable ].
		^ nil ].
	pngWriterClass := Smalltalk globals at: #PNGReadWriter ifAbsent: [ nil ].
	pngWriterClass ifNil: [ ^ #headlessImageConversionUnavailable ].
	pngBytes := [
		            ByteArray streamContents: [ :stream |
			            pngWriterClass putForm: targetForm onStream: stream ] ]
		            on: Error
		            do: [ nil ].
	pngBytes ifNil: [ ^ #headlessImageConversionUnavailable ].
	^ AIImageContent pngBytes: pngBytes
]

{ #category : 'instance creation' }
AIToolResult class >> deniedForCall: anAIToolCall message: aReasonString [

	^ self new
		  toolCall: anAIToolCall;
		  isError: true;
		  wasDenied: true;
		  output: (OrderedDictionary new
				   at: 'error' put: aReasonString asString;
				   yourself);
		  yourself
]

{ #category : 'instance creation' }
AIToolResult class >> errorForCall: anAIToolCall message: anErrorMessage [

	^ self new
		  toolCall: anAIToolCall;
		  isError: true;
		  output: (OrderedDictionary new
				   at: 'error' put: anErrorMessage asString;
				   yourself);
		  yourself
]

{ #category : 'instance creation' }
AIToolResult class >> forCall: anAIToolCall value: aReturnValue [

	| headlessMedia |
	(aReturnValue isKindOf: self) ifTrue: [
		^ aReturnValue copyForToolCall: anAIToolCall ].
	(aReturnValue isKindOf: AIMediaContent) ifTrue: [
		^ self new
			  toolCall: anAIToolCall;
			  output: (OrderedDictionary new
					   at: 'result'
					   put: 'Attached media (' , (aReturnValue mimeType ifNil: [ 'unknown' ]) asString , ')';
					   yourself);
			  mediaBlocks: { aReturnValue };
			  yourself ].
	(aReturnValue respondsTo: #asAIImageContent) ifTrue: [
		^ self forCall: anAIToolCall value: aReturnValue asAIImageContent ].
	headlessMedia := self coerceHeadlessVisualOrNil: aReturnValue.
	headlessMedia == #headlessImageConversionUnavailable ifTrue: [
		^ self
			  errorForCall: anAIToolCall
			  message:
			  'Image conversion unavailable in headless package without AI-Gemini-Decisions-UI.' ].
	headlessMedia ifNotNil: [
		^ self forCall: anAIToolCall value: headlessMedia ].
	aReturnValue isDictionary ifTrue: [
		^ self new
			  toolCall: anAIToolCall;
			  output: (AIJsonValueSanitizer sanitizeForJsonEncoding: aReturnValue);
			  yourself ].
	^ self new
		  toolCall: anAIToolCall;
		  output: (OrderedDictionary new
				   at: 'result'
				   put: (AIJsonValueSanitizer sanitizeForJsonEncoding: aReturnValue);
				   yourself);
		  yourself
]

{ #category : 'testing' }
AIToolResult class >> isSupportedFunctionResponseMimeType: aMimeString [

	| normalized |
	(aMimeString isNil or: [ aMimeString isString not ]) ifTrue: [ ^ false ].
	normalized := aMimeString trimBoth asLowercase.
	(#( 'image/png' 'image/jpeg' 'image/webp' 'application/pdf' 'text/plain' )
		 includes: normalized) ifTrue: [ ^ true ].
	^ (normalized beginsWith: 'audio/') or: [ normalized beginsWith: 'video/' ]
]

{ #category : 'copying' }
AIToolResult >> copyForToolCall: anAIToolCall [

	^ self class new
		  toolCall: anAIToolCall;
		  output: output;
		  mediaBlocks: (mediaBlocks ifNotNil: [ :m | m copy ]);
		  isError: self isError;
		  wasCancelled: self wasCancelled;
		  wasInFlightWhenCancelled: self wasInFlightWhenCancelled;
		  wasDenied: self wasDenied;
		  durationMilliseconds: durationMilliseconds;
		  yourself
]

{ #category : 'private' }
AIToolResult >> displayNameForMediaAt: anIndex mimeType: aMimeString [

	| base ext mime |
	base := toolCall
		        ifNil: [ 'tool_media' ]
		        ifNotNil: [ :c | c wireName ifNil: [ 'tool_media' ] ].
	mime := (aMimeString ifNil: [ '' ]) asString asLowercase.
	ext := (mime includesSubstring: '/')
		       ifTrue: [ (mime copyAfterLast: $/) copyUpTo: $; ]
		       ifFalse: [ 'bin' ].
	ext = 'plain' ifTrue: [ ext := 'txt' ].
	ext = 'mpeg' ifTrue: [ ext := 'mp3' ].
	^ base , '_' , anIndex printString , '.' , ext
]

{ #category : 'accessing' }
AIToolResult >> durationMilliseconds [

	^ durationMilliseconds
]

{ #category : 'accessing' }
AIToolResult >> durationMilliseconds: anInteger [

	durationMilliseconds := anInteger
]

{ #category : 'encoding' }
AIToolResult >> encodeFunctionResponseAndSiblingPartsWithOptions: optionsDict [
	"Answer a two-element Array: { functionResponsePartDictionary . siblingMediaPartsArray }."

	| supportsMultimodal includeMedia maxChars responseDict supportedMedia unsupportedMedia frDict nestedParts siblingParts wireName |
	supportsMultimodal := optionsDict
		                      at: #supportsMultimodalFunctionResponses
		                      ifAbsent: [ true ].
	includeMedia := optionsDict at: #includeMedia ifAbsent: [ true ].
	maxChars := optionsDict at: #maxToolOutputCharacters ifAbsent: [ 32000 ].
	responseDict := self truncatedValue: output maxCharacters: maxChars.
	responseDict isDictionary ifFalse: [
		responseDict := OrderedDictionary new
			                at: 'result' put: responseDict;
			                yourself ].
	responseDict := self
		                enforceTotalCharacterBudgetOn: responseDict
		                maxCharacters: maxChars.
	supportedMedia := OrderedCollection new.
	unsupportedMedia := OrderedCollection new.
	(mediaBlocks ifNil: [ #(  ) ]) do: [ :block |
		((block isKindOf: AIMediaContent) and: [
			 block data notNil and: [
				 self class isSupportedFunctionResponseMimeType: block mimeType ] ])
			ifTrue: [ supportedMedia add: block ]
			ifFalse: [ unsupportedMedia add: block ] ].
	unsupportedMedia notEmpty ifTrue: [
		responseDict
			at: 'unsupportedMediaNote'
			put: 'Omitted unsupported functionResponse media MIME type(s): '
				, (', ' join: (unsupportedMedia collect: [ :b |
						  (b respondsTo: #mimeType)
							  ifTrue: [ (b mimeType ifNil: [ 'unknown' ]) asString ]
							  ifFalse: [ b class name ] ])) ].
	nestedParts := OrderedCollection new.
	siblingParts := OrderedCollection new.
	supportedMedia notEmpty ifTrue: [
		includeMedia
			ifFalse: [
				responseDict
					at: 'mediaNote'
					put: '[earlier media attachment omitted to bound context size]' ]
			ifTrue: [
				supportedMedia withIndexDo: [ :block :idx |
					| cleanB64 mime |
					cleanB64 := block data reject: [ :ch | ch isSeparator ].
					mime := block mimeType asString asLowercase.
					supportsMultimodal
						ifTrue: [
							nestedParts add: (OrderedDictionary new
									 at: 'inlineData'
									 put: (OrderedDictionary new
											  at: 'mimeType' put: mime;
											  at: 'data' put: cleanB64;
											  at: 'displayName'
											  put: (self displayNameForMediaAt: idx mimeType: mime);
											  yourself);
									 yourself) ]
						ifFalse: [
							siblingParts add: (OrderedDictionary new
									 at: 'inlineData'
									 put: (OrderedDictionary new
											  at: 'mimeType' put: mime;
											  at: 'data' put: cleanB64;
											  yourself);
									 yourself) ] ] ] ].
	wireName := toolCall
		            ifNil: [ 'unknown_tool' ]
		            ifNotNil: [ :c | c wireName ifNil: [ c toolName ifNil: [ 'unknown_tool' ] ] ].
	frDict := OrderedDictionary new.
	(toolCall notNil and: [ toolCall id notNil and: [ toolCall id notEmpty ] ]) ifTrue: [
		frDict at: 'id' put: toolCall id ].
	frDict at: 'name' put: wireName.
	frDict at: 'response' put: responseDict.
	nestedParts notEmpty ifTrue: [ frDict at: 'parts' put: nestedParts asArray ].
	^ {
		  (OrderedDictionary new
			   at: 'functionResponse' put: frDict;
			   yourself).
		  siblingParts asArray }
]

{ #category : 'testing' }
AIToolResult >> hasMediaBlocks [

	^ mediaBlocks notNil and: [ mediaBlocks notEmpty ]
]

{ #category : 'initialization' }
AIToolResult >> initialize [

	super initialize.
	output := OrderedDictionary new.
	mediaBlocks := #(  ).
	isError := false.
	wasCancelled := false.
	wasInFlightWhenCancelled := false.
	wasDenied := false.
	durationMilliseconds := 0
]

{ #category : 'testing' }
AIToolResult >> isError [

	^ isError == true
]

{ #category : 'accessing' }
AIToolResult >> isError: aBoolean [

	isError := aBoolean == true
]

{ #category : 'accessing' }
AIToolResult >> mediaBlocks [

	^ mediaBlocks
]

{ #category : 'accessing' }
AIToolResult >> mediaBlocks: aCollection [

	mediaBlocks := aCollection ifNil: [ #(  ) ] ifNotNil: [ :c | c asArray ]
]

{ #category : 'accessing' }
AIToolResult >> output [

	^ output
]

{ #category : 'accessing' }
AIToolResult >> output: aDictionary [

	output := AIJsonValueSanitizer sanitizeForJsonEncoding:
		          (aDictionary ifNil: [ OrderedDictionary new ])
]

{ #category : 'printing' }
AIToolResult >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: (toolCall ifNil: [ '?' ] ifNotNil: [ :c | c toolName ]);
		nextPutAll: (isError ifTrue: [ ' ERROR' ] ifFalse: [ ' OK' ]);
		nextPut: $)
]

{ #category : 'accessing' }
AIToolResult >> summaryText [

	| base |
	output isDictionary ifTrue: [
		(output at: 'error' ifAbsent: [ nil ]) ifNotNil: [ :err |
			base := err asString.
			^ base size > 120
				  ifTrue: [ (base first: 120) , '...' ]
				  ifFalse: [ base ] ].
		(output at: 'result' ifAbsent: [ nil ]) ifNotNil: [ :res |
			base := res isString
				        ifTrue: [ res ]
				        ifFalse: [ STONJSON toString: (AIJsonValueSanitizer sanitizeForJsonEncoding: res) ].
			^ base size > 120
				  ifTrue: [ (base first: 120) , '...' ]
				  ifFalse: [ base ] ] ].
	base := STONJSON toString: (AIJsonValueSanitizer sanitizeForJsonEncoding: output).
	^ base size > 120
		  ifTrue: [ (base first: 120) , '...' ]
		  ifFalse: [ base ]
]

{ #category : 'accessing' }
AIToolResult >> toolCall [

	^ toolCall
]

{ #category : 'accessing' }
AIToolResult >> toolCall: anAIToolCall [

	toolCall := anAIToolCall
]

{ #category : 'private' }
AIToolResult >> enforceTotalCharacterBudgetOn: responseDictionary maxCharacters: maxCharsOrNil [

	| limit serialized prefix prefixEnd jsonCost ch code truncatedText |
	(maxCharsOrNil isNil or: [ maxCharsOrNil <= 0 ]) ifTrue: [ ^ responseDictionary ].
	limit := maxCharsOrNil asInteger.
	(responseDictionary size = 1 and: [
		 | soleKey soleVal |
		 soleKey := responseDictionary keys first.
		 soleVal := responseDictionary values first.
		 soleKey asString size <= 64 and: [ soleVal isString ] ]) ifTrue: [
		^ responseDictionary ].
	serialized := STONJSON toString: responseDictionary.
	serialized size <= limit ifTrue: [ ^ responseDictionary ].
	"Account for JSON string-escaping overhead (quotes, backslashes, control chars) so re-encoding the truncated preview never exceeds the character budget."
	prefixEnd := 0.
	jsonCost := 0.
	1 to: (serialized size min: limit) do: [ :idx |
		jsonCost < limit ifTrue: [
			ch := serialized at: idx.
			code := ch codePoint.
			jsonCost := jsonCost + ((ch = $" or: [ ch = $\ ])
				             ifTrue: [ 2 ]
				             ifFalse: [
					             code < 32
						             ifTrue: [
							             (#( 8 9 10 12 13 ) includes: code)
								             ifTrue: [ 2 ]
								             ifFalse: [ 6 ] ]
						             ifFalse: [ 1 ] ]).
			jsonCost <= limit ifTrue: [ prefixEnd := idx ] ] ].
	prefix := prefixEnd > 0
		          ifTrue: [ serialized first: prefixEnd ]
		          ifFalse: [ '' ].
	truncatedText := prefix , '... [truncated '
	                 , (serialized size - prefix size) printString , ' chars]'.
	^ self isError
		  ifTrue: [
			  OrderedDictionary new
				  at: 'error' put: truncatedText;
				  yourself ]
		  ifFalse: [
			  OrderedDictionary new
				  at: 'result' put: truncatedText;
				  at: 'truncated' put: true;
				  yourself ]
]

{ #category : 'private' }
AIToolResult >> truncatedValue: anObject maxCharacters: maxCharsOrNil [

	| sanitized limit |
	sanitized := AIJsonValueSanitizer sanitizeForJsonEncoding: anObject.
	(maxCharsOrNil isNil or: [ maxCharsOrNil <= 0 ]) ifTrue: [ ^ sanitized ].
	limit := maxCharsOrNil asInteger.
	^ self truncateSanitizedNode: sanitized limit: limit
]

{ #category : 'private' }
AIToolResult >> truncateSanitizedNode: node limit: limit [

	node isString ifTrue: [
		^ node size > limit
			  ifTrue: [
				  (node first: limit) , '... [truncated '
				  , (node size - limit) printString , ' chars]' ]
			  ifFalse: [ node ] ].
	node isDictionary ifTrue: [
		| out |
		out := OrderedDictionary new: node size.
		node keysAndValuesDo: [ :k :v |
			out at: k put: (self truncateSanitizedNode: v limit: limit) ].
		^ out ].
	node isArray ifTrue: [
		^ node collect: [ :each | self truncateSanitizedNode: each limit: limit ] ].
	^ node
]

{ #category : 'testing' }
AIToolResult >> wasCancelled [

	^ wasCancelled == true
]

{ #category : 'accessing' }
AIToolResult >> wasCancelled: aBoolean [

	wasCancelled := aBoolean == true
]

{ #category : 'testing' }
AIToolResult >> wasDenied [

	^ wasDenied == true
]

{ #category : 'accessing' }
AIToolResult >> wasDenied: aBoolean [

	wasDenied := aBoolean == true
]

{ #category : 'testing' }
AIToolResult >> wasInFlightWhenCancelled [

	^ wasInFlightWhenCancelled == true
]

{ #category : 'accessing' }
AIToolResult >> wasInFlightWhenCancelled: aBoolean [

	wasInFlightWhenCancelled := aBoolean == true
]
