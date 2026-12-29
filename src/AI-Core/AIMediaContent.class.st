"
I am the abstract base class for non-text media content blocks (`image`, `audio`, `video`, `document`) carrying either inline base64 `data` or a `uri`, a validated `mimeType`, and an optional media `resolution`.
"
Class {
	#name : 'AIMediaContent',
	#superclass : 'AIContentBlock',
	#instVars : [
		'data',
		'uri',
		'mimeType',
		'resolution'
	],
	#category : 'AI-Core-Content',
	#package : 'AI-Core',
	#tag : 'Content'
}

{ #category : 'instance creation' }
AIMediaContent class >> base64: aBase64String mimeType: aMimeType [

	^ self new
		  base64Data: aBase64String;
		  mimeType: aMimeType;
		  yourself
]

{ #category : 'instance creation' }
AIMediaContent class >> bytes: aByteArray mimeType: aMimeType [

	^ self new
		  bytes: aByteArray;
		  mimeType: aMimeType;
		  yourself
]

{ #category : 'constants' }
AIMediaContent class >> maxInlineBytes [
	"Default Decisions API inline media limit: 100 MB."

	^ 100 * 1024 * 1024
]

{ #category : 'accessing' }
AIMediaContent class >> supportedMimeTypes [

	self subclassResponsibility
]

{ #category : 'accessing' }
AIMediaContent class >> supportedResolutions [

	^ #( 'low' 'medium' 'high' )
]

{ #category : 'instance creation' }
AIMediaContent class >> uri: aUriString mimeType: aMimeType [

	^ self new
		  uri: aUriString;
		  mimeType: aMimeType;
		  yourself
]

{ #category : 'converting' }
AIMediaContent >> asGeminiPartDictionary [

	| inner part |
	self validate.
	part := OrderedDictionary new.
	data
		ifNotNil: [
			inner := OrderedDictionary new
				         at: 'mimeType' put: mimeType asString asLowercase;
				         at: 'data' put: data;
				         yourself.
			part at: 'inlineData' put: inner ]
		ifNil: [
			inner := OrderedDictionary new
				         at: 'mimeType' put: mimeType asString asLowercase;
				         at: 'fileUri' put: uri;
				         yourself.
			part at: 'fileData' put: inner ].
	resolution ifNotNil: [
		part
			at: 'mediaResolution'
			put: (OrderedDictionary new
					 at: 'level' put: 'MEDIA_RESOLUTION_' , resolution asString asUppercase;
					 yourself) ].
	^ part
]

{ #category : 'converting' }
AIMediaContent >> asJsonDictionary [

	| dict |
	self validate.
	dict := OrderedDictionary new.
	dict at: 'type' put: self typeName.
	data ifNotNil: [ dict at: 'data' put: data ].
	uri ifNotNil: [ dict at: 'uri' put: uri ].
	dict at: 'mime_type' put: mimeType asString asLowercase.
	resolution ifNotNil: [ dict at: 'resolution' put: resolution asString asLowercase ].
	^ dict
]

{ #category : 'accessing' }
AIMediaContent >> base64Data: aBase64String [

	data := aBase64String.
	uri := nil
]

{ #category : 'accessing' }
AIMediaContent >> bytes: aByteArray [

	| raw |
	(aByteArray isNil or: [ aByteArray isEmpty ]) ifTrue: [
		AIValidationError signal: self class name , ' bytes must not be empty.' ].
	raw := aByteArray asByteArray.
	raw size > self class maxInlineBytes ifTrue: [
		AIValidationError signal:
			self class name , ' inline payload exceeds maximum size of '
			, self class maxInlineBytes printString , ' bytes (got '
			, raw size printString , '). Upload via the Files API and pass a uri instead.' ].
	data := raw base64Encoded.
	uri := nil
]

{ #category : 'accessing' }
AIMediaContent >> data [

	^ data
]

{ #category : 'accessing' }
AIMediaContent >> mimeType [

	^ mimeType
]

{ #category : 'accessing' }
AIMediaContent >> mimeType: aMimeString [

	mimeType := aMimeString
]

{ #category : 'printing' }
AIMediaContent >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: (mimeType ifNil: [ '?' ]).
	uri ifNotNil: [
		aStream
			nextPutAll: ' uri=';
			print: uri ].
	data ifNotNil: [
		aStream
			nextPutAll: ' base64Size=';
			print: data size ].
	resolution ifNotNil: [
		aStream
			nextPutAll: ' resolution=';
			nextPutAll: resolution asString ].
	aStream nextPut: $)
]

{ #category : 'accessing' }
AIMediaContent >> resolution [

	^ resolution
]

{ #category : 'accessing' }
AIMediaContent >> resolution: aResolutionStringOrSymbol [

	resolution := aResolutionStringOrSymbol ifNotNil: [ :r | r asString asLowercase ]
]

{ #category : 'accessing' }
AIMediaContent >> uri [

	^ uri
]

{ #category : 'accessing' }
AIMediaContent >> uri: aUriString [

	uri := aUriString.
	data := nil
]

{ #category : 'validating' }
AIMediaContent >> validate [

	| hasData hasUri normalizedMime allowedResolutions |
	hasData := data notNil and: [ data isString and: [ data notEmpty ] ].
	hasUri := uri notNil and: [ uri isString and: [ uri notEmpty ] ].
	hasData = hasUri ifTrue: [
		AIValidationError signal:
			self class name , ' must specify exactly one of inline data or uri.' ].
	hasData ifTrue: [
		| approxBytes |
		approxBytes := (data size * 3) // 4.
		approxBytes > self class maxInlineBytes ifTrue: [
			AIValidationError signal:
				self class name , ' inline base64 payload exceeds maximum size of '
				, self class maxInlineBytes printString , ' bytes.' ] ].
	hasUri ifTrue: [
		(uri asLowercase beginsWith: 'gs://') ifTrue: [
			AIValidationError signal:
				'Cloud Storage gs:// URIs are not supported by the Decisions API; use a Files API URI, HTTPS URL, or inline bytes.' ] ].
	(mimeType isNil or: [ mimeType isString not or: [ mimeType isEmpty ] ]) ifTrue: [
		AIValidationError signal: self class name , ' requires a non-empty mimeType.' ].
	normalizedMime := mimeType asString asLowercase.
	normalizedMime = 'application/octet-stream' ifTrue: [
		AIValidationError signal:
			'Generic application/octet-stream MIME type is rejected; specify the real media format.' ].
	(self class supportedMimeTypes includes: normalizedMime) ifFalse: [
		AIValidationError signal:
			'Unsupported MIME type ''' , normalizedMime , ''' for ' , self typeName , ' content.' ].
	resolution ifNotNil: [
		allowedResolutions := self class supportedResolutions.
		allowedResolutions isEmpty ifTrue: [
			AIValidationError signal:
				'Media resolution is not supported for ' , self typeName , ' content.' ].
		(allowedResolutions includes: resolution asString asLowercase) ifFalse: [
			AIValidationError signal:
				'Unsupported resolution ''' , resolution asString , ''' for ' , self typeName
				, ' content. Allowed: ' , (', ' join: allowedResolutions) ] ]
]
