"
I am signaled when an AI HTTP endpoint returns a non-2xx response.
I carry the HTTP `statusCode`, raw `responseBody`, response `headers`, and any structured `apiErrorCode` / `apiErrorMessage` parsed from the response payload.
"
Class {
	#name : 'AIHttpError',
	#superclass : 'AIError',
	#instVars : [
		'statusCode',
		'responseBody',
		'headers',
		'apiErrorCode',
		'apiErrorMessage'
	],
	#category : 'AI-Core-Errors',
	#package : 'AI-Core',
	#tag : 'Errors'
}

{ #category : 'instance creation' }
AIHttpError class >> statusCode: anInteger apiErrorCode: aCodeString apiErrorMessage: aMessageString responseBody: aBody headers: aHeaders [

	^ self new
		  statusCode: anInteger;
		  apiErrorCode: aCodeString;
		  apiErrorMessage: aMessageString;
		  responseBody: aBody;
		  headers: aHeaders;
		  messageText: (self
				   formatMessageForStatus: anInteger
				   code: aCodeString
				   message: aMessageString
				   body: aBody);
		  yourself
]

{ #category : 'formatting' }
AIHttpError class >> formatMessageForStatus: anInteger code: aCodeString message: aMessageString body: aBody [

	^ String streamContents: [ :stream |
		  stream
			  nextPutAll: 'AI API HTTP ';
			  print: anInteger.
		  aCodeString ifNotNil: [
			  aCodeString asString ifNotEmpty: [ :code |
				  stream
					  nextPutAll: ' [';
					  nextPutAll: code;
					  nextPut: $] ] ].
		  (aMessageString notNil and: [ aMessageString asString notEmpty ])
			  ifTrue: [
				  stream
					  nextPutAll: ': ';
					  nextPutAll: aMessageString asString ]
			  ifFalse: [
				  (aBody notNil and: [ aBody asString notEmpty ]) ifTrue: [
					  | snippet |
					  snippet := aBody asString.
					  snippet size > 240 ifTrue: [ snippet := (snippet first: 240) , '...' ].
					  stream
						  nextPutAll: ': ';
						  nextPutAll: snippet ] ] ]
]

{ #category : 'accessing' }
AIHttpError >> apiErrorCode [

	^ apiErrorCode
]

{ #category : 'accessing' }
AIHttpError >> apiErrorCode: anObject [

	apiErrorCode := anObject
]

{ #category : 'accessing' }
AIHttpError >> apiErrorMessage [

	^ apiErrorMessage
]

{ #category : 'accessing' }
AIHttpError >> apiErrorMessage: anObject [

	apiErrorMessage := anObject
]

{ #category : 'accessing' }
AIHttpError >> headers [

	^ headers
]

{ #category : 'accessing' }
AIHttpError >> headers: anObject [

	headers := anObject
]

{ #category : 'testing' }
AIHttpError >> isRateLimited [

	^ statusCode = 429
]

{ #category : 'testing' }
AIHttpError >> isSafetyBlock [

	^ false
]

{ #category : 'accessing' }
AIHttpError >> responseBody [

	^ responseBody
]

{ #category : 'accessing' }
AIHttpError >> responseBody: anObject [

	responseBody := anObject
]

{ #category : 'accessing' }
AIHttpError >> statusCode [

	^ statusCode
]

{ #category : 'accessing' }
AIHttpError >> statusCode: anInteger [

	statusCode := anInteger
]
