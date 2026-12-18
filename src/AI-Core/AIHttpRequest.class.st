"
I represent an immutable-style HTTP request value object passed to an `AIHttpTransport`.
"
Class {
	#name : 'AIHttpRequest',
	#superclass : 'Object',
	#instVars : [
		'method',
		'url',
		'headers',
		'body',
		'contentType',
		'timeoutSeconds'
	],
	#category : 'AI-Core-Transport',
	#package : 'AI-Core',
	#tag : 'Transport'
}

{ #category : 'instance creation' }
AIHttpRequest class >> postJsonTo: aUrlString body: aJsonString headers: aHeadersDictionary [

	^ self new
		  method: #POST;
		  url: aUrlString;
		  contentType: 'application/json';
		  body: aJsonString;
		  headers: aHeadersDictionary;
		  yourself
]

{ #category : 'accessing' }
AIHttpRequest >> body [

	^ body
]

{ #category : 'accessing' }
AIHttpRequest >> body: aStringOrByteArray [

	body := aStringOrByteArray
]

{ #category : 'accessing' }
AIHttpRequest >> contentType [

	^ contentType
]

{ #category : 'accessing' }
AIHttpRequest >> contentType: aMimeString [

	contentType := aMimeString
]

{ #category : 'accessing' }
AIHttpRequest >> headerAt: aKey [

	^ self headerAt: aKey ifAbsent: [ nil ]
]

{ #category : 'accessing' }
AIHttpRequest >> headerAt: aKey ifAbsent: aBlock [

	^ self headers at: aKey ifAbsent: [
		  | lowered |
		  lowered := aKey asString asLowercase.
		  self headers associations
			  detect: [ :assoc | assoc key asString asLowercase = lowered ]
			  ifFound: [ :assoc | assoc value ]
			  ifNone: aBlock ]
]

{ #category : 'accessing' }
AIHttpRequest >> headerAt: aKey put: aValue [

	self headers at: aKey asString put: aValue asString
]

{ #category : 'accessing' }
AIHttpRequest >> headers [

	^ headers ifNil: [ headers := OrderedDictionary new ]
]

{ #category : 'accessing' }
AIHttpRequest >> headers: aDictionary [

	headers := OrderedDictionary new.
	aDictionary ifNotNil: [
		aDictionary keysAndValuesDo: [ :k :v | headers at: k asString put: v asString ] ]
]

{ #category : 'initialization' }
AIHttpRequest >> initialize [

	super initialize.
	method := #POST.
	headers := OrderedDictionary new.
	contentType := 'application/json'.
	timeoutSeconds := 30
]

{ #category : 'accessing' }
AIHttpRequest >> method [

	^ method
]

{ #category : 'accessing' }
AIHttpRequest >> method: aSymbol [

	method := aSymbol asUppercase asSymbol
]

{ #category : 'printing' }
AIHttpRequest >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: method asString;
		space;
		nextPutAll: (url ifNil: [ '<no url>' ]);
		nextPut: $)
]

{ #category : 'accessing' }
AIHttpRequest >> timeoutSeconds [

	^ timeoutSeconds
]

{ #category : 'accessing' }
AIHttpRequest >> timeoutSeconds: aNumber [

	timeoutSeconds := aNumber
]

{ #category : 'accessing' }
AIHttpRequest >> url [

	^ url
]

{ #category : 'accessing' }
AIHttpRequest >> url: aUrlString [

	url := aUrlString
]
