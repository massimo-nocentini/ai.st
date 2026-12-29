"
I am an `AIJsonCodec` backed by `AIStrictJsonReader` (strict RFC 8259 decoding — rejecting STON class instantiations, symbols, single-quoted strings, cyclic `@` references, and trailing tokens) and Pharo's built-in `STONJSON` writer, requiring zero external dependencies across Pharo 12 to 15.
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

	^ AIStrictJsonReader fromString: aJsonString
]

{ #category : 'encoding' }
AIStonJsonCodec >> encode: anObject [

	^ [ STONJSON toString: anObject ]
		  on: Error
		  do: [ :ex |
			  AIValidationError signal: 'Failed to encode JSON payload: ' , ex messageText ]
]
