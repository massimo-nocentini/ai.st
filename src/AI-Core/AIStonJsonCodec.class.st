"
I am an `AIJsonCodec` backed by Pharo's built-in `STONJSON`, requiring zero external dependencies across Pharo 12 to 15.
"
Class {
	#name : 'AIStonJsonCodec',
	#superclass : 'AIJsonCodec',
	#category : 'AI-Core-Codec',
	#package : 'AI-Core',
	#tag : 'Codec'
}

{ #category : 'decoding' }
AIStonJsonCodec >> decode: aJsonString [

	(aJsonString isNil or: [ aJsonString isEmpty ]) ifTrue: [
		AIResponseFormatError signal: 'Cannot decode empty JSON payload.' ].
	^ [ STONJSON fromString: aJsonString ]
		  on: Error
		  do: [ :ex |
			  AIResponseFormatError signal: 'Invalid JSON payload: ' , ex messageText ]
]

{ #category : 'encoding' }
AIStonJsonCodec >> encode: anObject [

	^ [ STONJSON toString: anObject ]
		  on: Error
		  do: [ :ex |
			  AIValidationError signal: 'Failed to encode JSON payload: ' , ex messageText ]
]
