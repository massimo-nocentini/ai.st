"
I am an `AIJsonCodec` backed by `simdjson.st` (`SimdJSONReader` / `SimdJSONWriter`), which is preloaded in Pharo Batteries images.
I look up `SimdJSONReader` and `SimdJSONWriter` dynamically in `Smalltalk globals` so `AI-Core` loads with zero undeclared variables even on stock Pharo images without `SimdJSON`.
"
Class {
	#name : 'AISimdJsonCodec',
	#superclass : 'AIJsonCodec',
	#category : 'AI-Core-Codec',
	#package : 'AI-Core',
	#tag : 'Codec'
}

{ #category : 'testing' }
AISimdJsonCodec class >> isAvailable [

	| readerClass writerClass |
	readerClass := Smalltalk globals at: #SimdJSONReader ifAbsent: [ nil ].
	writerClass := Smalltalk globals at: #SimdJSONWriter ifAbsent: [ nil ].
	(readerClass isNil or: [ writerClass isNil ]) ifTrue: [ ^ false ].
	^ [ readerClass backend notNil ]
		  on: Error
		  do: [ false ]
]

{ #category : 'decoding' }
AISimdJsonCodec >> decode: aJsonString [

	| trimmed readerClass reader value |
	(aJsonString isNil or: [ aJsonString isString not ]) ifTrue: [
		AIResponseFormatError signal: 'JSON payload must be a String.' ].
	trimmed := aJsonString trimBoth.
	trimmed isEmpty ifTrue: [
		AIResponseFormatError signal: 'Cannot decode empty JSON payload.' ].
	readerClass := Smalltalk globals at: #SimdJSONReader ifAbsent: [
		               AIConfigurationError signal: 'SimdJSONReader is not loaded in this image.' ].
	^ [
		  reader := readerClass on: trimmed readStream.
		  value := reader next.
		  reader failIfNotAtEnd.
		  value ]
		  on: Error
		  do: [ :ex |
			  (ex isKindOf: AIResponseFormatError) ifTrue: [ ex pass ].
			  AIResponseFormatError signal: 'Invalid JSON payload: ' , ex messageText ]
]

{ #category : 'encoding' }
AISimdJsonCodec >> encode: anObject [

	| writerClass |
	writerClass := Smalltalk globals at: #SimdJSONWriter ifAbsent: [
		               AIConfigurationError signal: 'SimdJSONWriter is not loaded in this image.' ].
	^ [ writerClass toString: anObject ]
		  on: Error
		  do: [ :ex |
			  AIValidationError signal: 'Failed to encode JSON payload: ' , ex messageText ]
]
