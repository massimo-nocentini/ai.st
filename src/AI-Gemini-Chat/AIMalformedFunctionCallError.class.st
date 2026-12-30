"
I am signaled when a Gemini `:generateContent` candidate terminates with a malformed function-call or malformed response finishReason (`MALFORMED_FUNCTION_CALL`, `UNEXPECTED_TOOL_CALL`, or `MALFORMED_RESPONSE`).
`GeminiChatSession` retries me up to `maxMalformedRetries` before propagating me to the caller.
"
Class {
	#name : 'AIMalformedFunctionCallError',
	#superclass : 'AIResponseFormatError',
	#instVars : [
		'finishReason',
		'finishMessage'
	],
	#category : 'AI-Gemini-Chat-Errors',
	#package : 'AI-Gemini-Chat',
	#tag : 'Errors'
}

{ #category : 'instance creation' }
AIMalformedFunctionCallError class >> finishReason: aReasonString finishMessage: aMessageStringOrNil [

	| msg |
	msg := 'Gemini candidate failed with finishReason=' , aReasonString asString.
	(aMessageStringOrNil notNil and: [ aMessageStringOrNil asString notEmpty ]) ifTrue: [
		msg := msg , ': ' , aMessageStringOrNil asString ].
	^ self new
		  finishReason: aReasonString asString;
		  finishMessage: (aMessageStringOrNil ifNotNil: [ :m | m asString ]);
		  messageText: msg;
		  yourself
]

{ #category : 'accessing' }
AIMalformedFunctionCallError >> finishMessage [

	^ finishMessage
]

{ #category : 'accessing' }
AIMalformedFunctionCallError >> finishMessage: aStringOrNil [

	finishMessage := aStringOrNil
]

{ #category : 'accessing' }
AIMalformedFunctionCallError >> finishReason [

	^ finishReason
]

{ #category : 'accessing' }
AIMalformedFunctionCallError >> finishReason: aString [

	finishReason := aString
]
