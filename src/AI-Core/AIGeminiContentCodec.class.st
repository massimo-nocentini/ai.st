"
I encode Smalltalk multimodal inputs (`String`, `AIContentBlock`, `AIInputBuilder`, `FileReference`, `Form`/`Morph`, or collections of blocks) into standard Gemini `v1beta` `Content` (`{ ""parts"": [ ... ] }`) payloads, and decode standard Gemini REST error and `promptFeedback` safety blocks.
"
Class {
	#name : 'AIGeminiContentCodec',
	#superclass : 'Object',
	#category : 'AI-Core-Codec',
	#package : 'AI-Core',
	#tag : 'Codec'
}

{ #category : 'constants' }
AIGeminiContentCodec class >> supportedTextFileExtensions [

	^ #( 'txt' 'md' 'markdown' 'json' 'csv' 'tsv' 'xml' 'html' 'htm' 'st' 'log' 'yaml' 'yml' 'toml' 'ini' 'py' 'js' 'ts' 'c' 'h' 'cpp' 'rs' 'sh' )
]

{ #category : 'error handling' }
AIGeminiContentCodec >> checkPromptFeedback: aParsedDictionary httpResponse: anAIHttpResponse [

	| feedback blockReason message |
	feedback := aParsedDictionary at: 'promptFeedback' ifAbsent: [
		            aParsedDictionary at: 'prompt_feedback' ifAbsent: [ nil ] ].
	(feedback isNil or: [ feedback isDictionary not ]) ifTrue: [ ^ self ].
	blockReason := feedback at: 'blockReason' ifAbsent: [
		               feedback at: 'block_reason' ifAbsent: [ nil ] ].
	(blockReason isNil or: [ blockReason asString isEmpty ]) ifTrue: [ ^ self ].
	message := feedback at: 'blockReasonMessage' ifAbsent: [
		           feedback at: 'block_reason_message' ifAbsent: [
			           feedback at: 'message' ifAbsent: [
				           'Request blocked by promptFeedback: ' , blockReason asString ] ] ].
	(AISafetyError
		 statusCode: anAIHttpResponse statusCode
		 apiErrorCode: blockReason asString
		 apiErrorMessage: message
		 responseBody: anAIHttpResponse body
		 headers: anAIHttpResponse headers) signal
]

{ #category : 'coercing' }
AIGeminiContentCodec >> coerceBlocksFrom: anInput [

	| blocks |
	anInput ifNil: [
		AIValidationError signal: 'Gemini input must not be nil or empty.' ].
	anInput isString ifTrue: [
		anInput isEmpty ifTrue: [
			AIValidationError signal: 'Gemini text input must not be empty.' ].
		^ { AITextContent text: anInput } ].
	(anInput isKindOf: FileReference) ifTrue: [
		^ self coerceFileReference: anInput ].
	(anInput respondsTo: #asAIContentBlocks) ifTrue: [
		blocks := anInput asAIContentBlocks.
		blocks isEmpty ifTrue: [
			AIValidationError signal: 'Gemini content block input must not be empty.' ].
		^ blocks ].
	(anInput respondsTo: #asAIImageContent) ifTrue: [
		^ { anInput asAIImageContent } ].
	(anInput isCollection and: [ anInput isDictionary not ]) ifTrue: [
		blocks := OrderedCollection new.
		anInput do: [ :item | blocks addAll: (self coerceBlocksFrom: item) ].
		blocks isEmpty ifTrue: [
			AIValidationError signal: 'Gemini content block list must not be empty.' ].
		^ blocks asArray ].
	AIValidationError signal:
		'Unsupported Gemini input of class ' , anInput class name
		, '. Pass a String, AIContentBlock, AIInputBuilder, FileReference, Form/Morph, or collection of blocks.'
]

{ #category : 'coercing' }
AIGeminiContentCodec >> coerceFileReference: aFileReference [

	| ext |
	aFileReference exists ifFalse: [
		AIValidationError signal: 'Input file does not exist: ' , aFileReference fullName ].
	ext := aFileReference extension asLowercase.
	ext = 'pdf' ifTrue: [ ^ { AIDocumentContent fromFileReference: aFileReference } ].
	(AIImageContent mimeTypeForExtension: ext) ifNotNil: [
		^ { AIImageContent fromFileReference: aFileReference } ].
	(AIAudioContent mimeTypeForExtension: ext) ifNotNil: [
		^ { AIAudioContent fromFileReference: aFileReference } ].
	(AIVideoContent mimeTypeForExtension: ext) ifNotNil: [
		^ { AIVideoContent fromFileReference: aFileReference } ].
	(self class supportedTextFileExtensions includes: ext) ifTrue: [
		^ { AITextContent text: aFileReference contents } ].
	AIValidationError signal:
		'Unsupported input file extension .' , ext
		, '. Construct an explicit AIContentBlock instead.'
]

{ #category : 'encoding' }
AIGeminiContentCodec >> encodeContent: anInput [

	| parts |
	parts := (self coerceBlocksFrom: anInput) collect: [ :block |
		         block asGeminiPartDictionary ].
	^ OrderedDictionary new
		  at: 'parts' put: parts asArray;
		  yourself
]

{ #category : 'encoding' }
AIGeminiContentCodec >> encodeUserContent: anInput [

	| content |
	content := self encodeContent: anInput.
	^ OrderedDictionary new
		  at: 'role' put: 'user';
		  at: 'parts' put: (content at: 'parts');
		  yourself
]

{ #category : 'error handling' }
AIGeminiContentCodec >> extractSafetyReasonFromErrorObject: anErrorDict [

	| code status details |
	code := anErrorDict at: 'code' ifAbsent: [ nil ].
	(AISafetyError isHttpSafetyCode: code) ifTrue: [ ^ code asString ].
	status := anErrorDict at: 'status' ifAbsent: [ nil ].
	(AISafetyError isHttpSafetyCode: status) ifTrue: [ ^ status asString ].
	details := anErrorDict at: 'details' ifAbsent: [ #(  ) ].
	details isCollection ifTrue: [
		details do: [ :detail |
			detail isDictionary ifTrue: [
				| reason |
				reason := detail at: 'reason' ifAbsent: [ nil ].
				(AISafetyError isHttpSafetyCode: reason) ifTrue: [ ^ reason asString ] ] ] ].
	^ nil
]

{ #category : 'error handling' }
AIGeminiContentCodec >> signalHttpErrorFor: anAIHttpResponse jsonCodec: anAIJsonCodec [

	| parsed errorObj code message safetyReason errorClass |
	code := nil.
	message := nil.
	safetyReason := nil.
	(anAIHttpResponse body notNil and: [ anAIHttpResponse body notEmpty ]) ifTrue: [
		parsed := [ anAIJsonCodec decode: anAIHttpResponse body ]
			          on: Error
			          do: [ nil ].
		(parsed notNil and: [ parsed isDictionary ]) ifTrue: [
			errorObj := parsed at: 'error' ifAbsent: [ nil ].
			(errorObj notNil and: [ errorObj isDictionary ]) ifTrue: [
				safetyReason := self extractSafetyReasonFromErrorObject: errorObj.
				code := safetyReason ifNil: [
					        errorObj at: 'code' ifAbsent: [ errorObj at: 'status' ifAbsent: [ nil ] ] ].
				message := errorObj at: 'message' ifAbsent: [ nil ] ] ] ].
	errorClass := safetyReason notNil
		              ifTrue: [ AISafetyError ]
		              ifFalse: [ AIHttpError ].
	(errorClass
		 statusCode: anAIHttpResponse statusCode
		 apiErrorCode: (code ifNotNil: [ :c | c asString ])
		 apiErrorMessage: message
		 responseBody: anAIHttpResponse body
		 headers: anAIHttpResponse headers) signal
]
