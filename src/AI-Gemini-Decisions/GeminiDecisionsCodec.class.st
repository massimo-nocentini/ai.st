"
I isolate the `v1beta/decisions` JSON wire schema in one single place.
If Google evolves field names (such as `noul`, `criteria`, `legend`, `prompt_feedback`, or `usage` keys) or input block formats, I am the only class that needs updating.
"
Class {
	#name : 'GeminiDecisionsCodec',
	#superclass : 'Object',
	#category : 'AI-Gemini-Decisions-Client',
	#package : 'AI-Gemini-Decisions',
	#tag : 'Client'
}

{ #category : 'constants' }
GeminiDecisionsCodec class >> supportedTextFileExtensions [

	^ #( 'txt' 'md' 'markdown' 'json' 'csv' 'tsv' 'xml' 'html' 'htm' 'st' 'log' 'yaml' 'yml' 'toml' 'ini' 'py' 'js' 'ts' 'c' 'h' 'cpp' 'rs' 'sh' )
]

{ #category : 'error handling' }
GeminiDecisionsCodec >> checkPromptFeedback: aParsedDictionary httpResponse: anAIHttpResponse [

	| feedback blockReason message |
	feedback := aParsedDictionary at: 'prompt_feedback' ifAbsent: [ nil ].
	(feedback isNil or: [ feedback isDictionary not ]) ifTrue: [ ^ self ].
	blockReason := feedback at: 'block_reason' ifAbsent: [
		               feedback at: 'blockReason' ifAbsent: [ nil ] ].
	(blockReason isNil or: [ blockReason asString isEmpty ]) ifTrue: [ ^ self ].
	message := feedback at: 'block_reason_message' ifAbsent: [
		           feedback at: 'message' ifAbsent: [
			           'Request blocked by prompt_feedback: ' , blockReason asString ] ].
	(AISafetyError
		 statusCode: anAIHttpResponse statusCode
		 apiErrorCode: blockReason asString
		 apiErrorMessage: message
		 responseBody: anAIHttpResponse body
		 headers: anAIHttpResponse headers) signal
]

{ #category : 'coercing' }
GeminiDecisionsCodec >> coerceFileReference: aFileReference [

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
		, '. Construct an explicit AIContentBlock (AITextContent, AIImageContent, AIAudioContent, AIVideoContent, or AIDocumentContent) instead.'
]

{ #category : 'decoding' }
GeminiDecisionsCodec >> decodeAnswer: aDictionary forKey: aKeyString [

	| typeName |
	(aDictionary isNil or: [ aDictionary isDictionary not ]) ifTrue: [
		AIResponseFormatError signal:
			'Expected JSON object for answer ''' , aKeyString , '''.' ].
	typeName := aDictionary at: 'type' ifAbsent: [
		            AIResponseFormatError signal:
			            'Missing ''type'' in answer ''' , aKeyString , '''.' ].
	typeName = 'noul' ifTrue: [ ^ self decodeYesNoAnswer: aDictionary forKey: aKeyString ].
	typeName = 'choice' ifTrue: [ ^ self decodeChoiceAnswer: aDictionary forKey: aKeyString ].
	typeName = 'score' ifTrue: [ ^ self decodeScoreAnswer: aDictionary forKey: aKeyString ].
	AIResponseFormatError signal:
		'Unsupported answer type ''' , typeName asString , ''' for key ''' , aKeyString , '''.'
]

{ #category : 'decoding' }
GeminiDecisionsCodec >> decodeChoiceAnswer: aDictionary forKey: aKeyString [

	| chosen probs conf |
	chosen := aDictionary at: 'choice' ifAbsent: [
		          AIResponseFormatError signal:
			          'Missing ''choice'' value in answer ''' , aKeyString , '''.' ].
	chosen isString ifFalse: [
		AIResponseFormatError signal:
			'Expected String ''choice'' value in answer ''' , aKeyString , '''.' ].
	probs := aDictionary at: 'probabilities' ifAbsent: [ OrderedDictionary new ].
	probs isDictionary ifFalse: [
		AIResponseFormatError signal:
			'Expected JSON object ''probabilities'' in choice answer ''' , aKeyString , '''.' ].
	probs keysAndValuesDo: [ :opt :prob |
		prob isNumber ifFalse: [
			AIResponseFormatError signal:
				'Expected numeric probability for option ''' , opt asString , ''' in answer '''
				, aKeyString , '''.' ] ].
	conf := aDictionary
		        at: 'confidence'
		        ifAbsent: [ probs at: chosen ifAbsent: [ 0.0 ] ].
	conf isNumber ifFalse: [
		AIResponseFormatError signal:
			'Expected numeric ''confidence'' in choice answer ''' , aKeyString , '''.' ].
	^ GeminiChoiceAnswer
		  questionKey: aKeyString
		  choice: chosen
		  probabilities: probs
		  confidence: conf
]

{ #category : 'decoding' }
GeminiDecisionsCodec >> decodeHttpResponse: anAIHttpResponse model: aModelString jsonCodec: anAIJsonCodec [

	^ self
		  decodeHttpResponse: anAIHttpResponse
		  model: aModelString
		  rubric: nil
		  jsonCodec: anAIJsonCodec
]

{ #category : 'decoding' }
GeminiDecisionsCodec >> decodeHttpResponse: anAIHttpResponse model: aModelString rubric: aGeminiDecisionRubricOrNil jsonCodec: anAIJsonCodec [

	| parsed rawAnswers parsedAnswers usage |
	anAIHttpResponse isSuccess ifFalse: [
		self signalHttpErrorFor: anAIHttpResponse jsonCodec: anAIJsonCodec ].
	parsed := anAIJsonCodec decode: anAIHttpResponse body.
	(parsed isNil or: [ parsed isDictionary not ]) ifTrue: [
		AIResponseFormatError signal: 'Decisions API response must be a JSON object.' ].
	self checkPromptFeedback: parsed httpResponse: anAIHttpResponse.
	rawAnswers := parsed at: 'answers' ifAbsent: [
		              AIResponseFormatError signal:
			              'Decisions API response is missing ''answers'' map.' ].
	(rawAnswers isNil or: [ rawAnswers isDictionary not ]) ifTrue: [
		AIResponseFormatError signal: 'Decisions API ''answers'' must be a JSON object.' ].
	parsedAnswers := OrderedDictionary new.
	aGeminiDecisionRubricOrNil
		ifNotNil: [ :rubric |
			rubric keys do: [ :expectedKey |
				| answerDict |
				answerDict := rawAnswers at: expectedKey ifAbsent: [
					              AIResponseFormatError signal:
						              'Decisions API response is missing answer for question '''
						              , expectedKey , '''.' ].
				parsedAnswers
					at: expectedKey
					put: (self decodeAnswer: answerDict forKey: expectedKey) ].
			rawAnswers keysDo: [ :returnedKey |
				(rubric includesKey: returnedKey) ifFalse: [
					AIResponseFormatError signal:
						'Decisions API response returned unexpected answer key '''
						, returnedKey asString , '''.' ] ] ]
		ifNil: [
			rawAnswers keysAndValuesDo: [ :key :answerDict |
				parsedAnswers
					at: key asString
					put: (self decodeAnswer: answerDict forKey: key asString) ] ].
	usage := AIUsage fromJsonDictionary: (parsed at: 'usage' ifAbsent: [ nil ]).
	^ GeminiDecisionResponse
		  answers: parsedAnswers
		  usage: usage
		  model: aModelString
		  rawDictionary: parsed
]

{ #category : 'decoding' }
GeminiDecisionsCodec >> decodeScoreAnswer: aDictionary forKey: aKeyString [

	| scoreVal probs legend conf |
	scoreVal := aDictionary at: 'score' ifAbsent: [
		            AIResponseFormatError signal:
			            'Missing ''score'' value in answer ''' , aKeyString , '''.' ].
	scoreVal isNumber ifFalse: [
		AIResponseFormatError signal:
			'Expected numeric ''score'' value in answer ''' , aKeyString , '''.' ].
	probs := aDictionary at: 'probabilities' ifAbsent: [ OrderedDictionary new ].
	probs isDictionary ifFalse: [
		AIResponseFormatError signal:
			'Expected JSON object ''probabilities'' in score answer ''' , aKeyString , '''.' ].
	probs keysAndValuesDo: [ :lvl :prob |
		prob isNumber ifFalse: [
			AIResponseFormatError signal:
				'Expected numeric probability for level ''' , lvl asString , ''' in answer '''
				, aKeyString , '''.' ] ].
	legend := aDictionary at: 'legend' ifAbsent: [ OrderedDictionary new ].
	legend isDictionary ifFalse: [
		AIResponseFormatError signal:
			'Expected JSON object ''legend'' in score answer ''' , aKeyString , '''.' ].
	conf := aDictionary
		        at: 'confidence'
		        ifAbsent: [ probs isEmpty ifTrue: [ 0.0 ] ifFalse: [ probs values max ] ].
	conf isNumber ifFalse: [
		AIResponseFormatError signal:
			'Expected numeric ''confidence'' in score answer ''' , aKeyString , '''.' ].
	^ GeminiScoreAnswer
		  questionKey: aKeyString
		  score: scoreVal
		  probabilities: probs
		  legend: legend
		  confidence: conf
]

{ #category : 'decoding' }
GeminiDecisionsCodec >> decodeYesNoAnswer: aDictionary forKey: aKeyString [

	| noulVal conf |
	noulVal := aDictionary at: 'noul' ifAbsent: [
		           AIResponseFormatError signal:
			           'Missing ''noul'' probability in answer ''' , aKeyString , '''.' ].
	noulVal isNumber ifFalse: [
		AIResponseFormatError signal:
			'Expected numeric ''noul'' probability in answer ''' , aKeyString , '''.' ].
	conf := aDictionary
		        at: 'confidence'
		        ifAbsent: [ noulVal max: 1.0 - noulVal ].
	conf isNumber ifFalse: [
		AIResponseFormatError signal:
			'Expected numeric ''confidence'' in noul answer ''' , aKeyString , '''.' ].
	^ GeminiYesNoAnswer
		  questionKey: aKeyString
		  probability: noulVal
		  confidence: conf
]

{ #category : 'encoding' }
GeminiDecisionsCodec >> encodeInput: anInput [

	| blocks |
	anInput ifNil: [
		AIValidationError signal: 'Decisions API input must not be nil or empty.' ].
	anInput isString ifTrue: [
		anInput isEmpty ifTrue: [
			AIValidationError signal: 'Decisions API text input must not be empty.' ].
		^ anInput ].
	(anInput isKindOf: FileReference) ifTrue: [
		blocks := self coerceFileReference: anInput.
		^ (blocks collect: #asJsonDictionary) asArray ].
	(anInput respondsTo: #asAIContentBlocks) ifTrue: [
		blocks := anInput asAIContentBlocks.
		blocks isEmpty ifTrue: [
			AIValidationError signal: 'Decisions API content block input must not be empty.' ].
		^ (blocks collect: #asJsonDictionary) asArray ].
	(anInput isCollection and: [ anInput isDictionary not ]) ifTrue: [
		blocks := OrderedCollection new.
		anInput do: [ :item |
			item isString
				ifTrue: [ blocks add: (AITextContent text: item) ]
				ifFalse: [
					(item isKindOf: FileReference)
						ifTrue: [ blocks addAll: (self coerceFileReference: item) ]
						ifFalse: [
							(item respondsTo: #asAIContentBlocks)
								ifTrue: [ blocks addAll: item asAIContentBlocks ]
								ifFalse: [
									AIValidationError signal:
										'Unsupported input element of class ' , item class name ] ] ] ].
		blocks isEmpty ifTrue: [
			AIValidationError signal: 'Decisions API content block list must not be empty.' ].
		^ (blocks collect: #asJsonDictionary) asArray ].
	AIValidationError signal:
		'Unsupported Decisions API input of class ' , anInput class name
		, '. Pass a String, AIContentBlock, AIInputBuilder, FileReference, Form/Morph, or collection of blocks (serialize Dictionaries via AITextContent json:).'
]

{ #category : 'encoding' }
GeminiDecisionsCodec >> encodeRequestForModel: aModelString input: anInput rubric: aGeminiDecisionRubric [

	| payload |
	(aModelString isNil or: [ aModelString isString not or: [ aModelString isEmpty ] ])
		ifTrue: [ AIConfigurationError signal: 'Decisions API model must be a non-empty String.' ].
	aGeminiDecisionRubric ifNil: [
		AIValidationError signal: 'Decisions API rubric must not be nil.' ].
	payload := OrderedDictionary new.
	payload at: 'model' put: aModelString.
	payload at: 'input' put: (self encodeInput: anInput).
	payload at: 'questions' put: aGeminiDecisionRubric asJsonDictionary.
	^ payload
]

{ #category : 'error handling' }
GeminiDecisionsCodec >> extractSafetyReasonFromErrorObject: anErrorDict [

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
GeminiDecisionsCodec >> signalHttpErrorFor: anAIHttpResponse jsonCodec: anAIJsonCodec [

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
