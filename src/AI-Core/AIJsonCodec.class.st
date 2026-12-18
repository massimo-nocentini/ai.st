"
I am the abstract JSON codec used by `ai.st` to serialize requests and parse responses.
My `default` class method prefers `AISimdJsonCodec` when `SimdJSON` is loaded with an active backend (as in Batteries images) and falls back cleanly to `AIStonJsonCodec` on stock Pharo images.
"
Class {
	#name : 'AIJsonCodec',
	#superclass : 'Object',
	#category : 'AI-Core-Codec',
	#package : 'AI-Core',
	#tag : 'Codec'
}

{ #category : 'instance creation' }
AIJsonCodec class >> default [

	AISimdJsonCodec isAvailable ifTrue: [ ^ AISimdJsonCodec new ].
	^ AIStonJsonCodec new
]

{ #category : 'decoding' }
AIJsonCodec >> decode: aJsonString [

	self subclassResponsibility
]

{ #category : 'encoding' }
AIJsonCodec >> encode: anObject [

	self subclassResponsibility
]
