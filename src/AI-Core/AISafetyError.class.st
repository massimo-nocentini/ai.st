"
I am signaled when an AI API blocks a request due to input safety filters (e.g. `safety`, `prohibited_content`, `blocklist`, `image_safety`, or `content_blocked`).
"
Class {
	#name : 'AISafetyError',
	#superclass : 'AIHttpError',
	#category : 'AI-Core-Errors',
	#package : 'AI-Core',
	#tag : 'Errors'
}

{ #category : 'testing' }
AISafetyError class >> isSafetyCode: aString [

	aString ifNil: [ ^ false ].
	^ #( 'safety' 'prohibited_content' 'blocklist' 'image_safety' 'content_blocked' 'other' )
		  includes: aString asString asLowercase
]

{ #category : 'testing' }
AISafetyError class >> isHttpSafetyCode: aString [
	"Strict set of HTTP error codes / detail reasons indicating a safety block (excluding generic 'other' on arbitrary HTTP errors)."

	aString ifNil: [ ^ false ].
	^ #( 'safety' 'prohibited_content' 'blocklist' 'image_safety' 'content_blocked' )
		  includes: aString asString asLowercase
]

{ #category : 'testing' }
AISafetyError >> isSafetyBlock [

	^ true
]
