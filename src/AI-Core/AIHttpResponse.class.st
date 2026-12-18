"
I represent an HTTP response returned by an `AIHttpTransport`.
"
Class {
	#name : 'AIHttpResponse',
	#superclass : 'Object',
	#instVars : [
		'statusCode',
		'headers',
		'body'
	],
	#category : 'AI-Core-Transport',
	#package : 'AI-Core',
	#tag : 'Transport'
}

{ #category : 'instance creation' }
AIHttpResponse class >> ok: aBodyString [

	^ self statusCode: 200 body: aBodyString
]

{ #category : 'instance creation' }
AIHttpResponse class >> statusCode: anInteger body: aBodyString [

	^ self statusCode: anInteger body: aBodyString headers: OrderedDictionary new
]

{ #category : 'instance creation' }
AIHttpResponse class >> statusCode: anInteger body: aBodyString headers: aHeadersDictionary [

	^ self new
		  statusCode: anInteger;
		  body: aBodyString;
		  headers: aHeadersDictionary;
		  yourself
]

{ #category : 'accessing' }
AIHttpResponse >> body [

	^ body
]

{ #category : 'accessing' }
AIHttpResponse >> body: aString [

	body := aString
]

{ #category : 'accessing' }
AIHttpResponse >> headers [

	^ headers ifNil: [ headers := OrderedDictionary new ]
]

{ #category : 'accessing' }
AIHttpResponse >> headers: aDictionary [

	headers := OrderedDictionary new.
	aDictionary ifNotNil: [
		aDictionary keysAndValuesDo: [ :k :v | headers at: k asString put: v asString ] ]
]

{ #category : 'testing' }
AIHttpResponse >> isSuccess [

	^ statusCode notNil and: [ statusCode between: 200 and: 299 ]
]

{ #category : 'printing' }
AIHttpResponse >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		print: statusCode;
		nextPut: $)
]

{ #category : 'accessing' }
AIHttpResponse >> statusCode [

	^ statusCode
]

{ #category : 'accessing' }
AIHttpResponse >> statusCode: anInteger [

	statusCode := anInteger
]
