"
I represent a plain text content block (`{ ""type"": ""text"", ""text"": ""..."" }`).
Structured Smalltalk data (Dictionaries/Arrays) can be serialized into a text block via `AITextContent json: anObject` as recommended by the Gemini Decisions API.
"
Class {
	#name : 'AITextContent',
	#superclass : 'AIContentBlock',
	#instVars : [
		'text'
	],
	#category : 'AI-Core-Content',
	#package : 'AI-Core',
	#tag : 'Content'
}

{ #category : 'instance creation' }
AITextContent class >> json: anObject [

	^ self json: anObject codec: AIJsonCodec default
]

{ #category : 'instance creation' }
AITextContent class >> json: anObject codec: anAIJsonCodec [

	^ self text: (anAIJsonCodec encode: anObject)
]

{ #category : 'instance creation' }
AITextContent class >> text: aString [

	^ self new
		  text: aString;
		  yourself
]

{ #category : 'converting' }
AITextContent >> asGeminiPartDictionary [

	self validate.
	^ OrderedDictionary new
		  at: 'text' put: text;
		  yourself
]

{ #category : 'converting' }
AITextContent >> asJsonDictionary [

	self validate.
	^ OrderedDictionary new
		  at: 'type' put: self typeName;
		  at: 'text' put: text;
		  yourself
]

{ #category : 'testing' }
AITextContent >> isTextContent [

	^ true
]

{ #category : 'printing' }
AITextContent >> printOn: aStream [

	super printOn: aStream.
	aStream nextPut: $(.
	text ifNotNil: [
		aStream print: (text size > 40
				 ifTrue: [ (text first: 40) , '...' ]
				 ifFalse: [ text ]) ].
	aStream nextPut: $)
]

{ #category : 'accessing' }
AITextContent >> text [

	^ text
]

{ #category : 'accessing' }
AITextContent >> text: aString [

	text := aString
]

{ #category : 'accessing' }
AITextContent >> typeName [

	^ 'text'
]

{ #category : 'validating' }
AITextContent >> validate [

	(text isNil or: [ text isString not or: [ text isEmpty ] ]) ifTrue: [
		AIValidationError signal: 'AITextContent requires a non-empty String.' ]
]
