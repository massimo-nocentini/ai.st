"
I hold a validated structured response from `GeminiStructuredClient`, pairing the schema-ordered `data` (`OrderedDictionary` or `Array`, or materialized Smalltalk domain `value`), raw JSON text, `finishReason`, `AIUsage` token metadata, and `model`.
"
Class {
	#name : 'GeminiStructuredResponse',
	#superclass : 'Object',
	#instVars : [
		'data',
		'value',
		'rawJson',
		'schema',
		'finishReason',
		'usage',
		'model',
		'rawDictionary'
	],
	#category : 'AI-Structured-Model',
	#package : 'AI-Structured',
	#tag : 'Model'
}

{ #category : 'accessing' }
GeminiStructuredResponse >> at: aKey [

	^ data at: aKey asString
]

{ #category : 'accessing' }
GeminiStructuredResponse >> at: aKey ifAbsent: aBlock [

	^ data at: aKey asString ifAbsent: aBlock
]

{ #category : 'accessing' }
GeminiStructuredResponse >> data [

	^ data
]

{ #category : 'accessing' }
GeminiStructuredResponse >> data: anObject [

	data := anObject
]

{ #category : 'accessing' }
GeminiStructuredResponse >> finishReason [

	^ finishReason
]

{ #category : 'accessing' }
GeminiStructuredResponse >> finishReason: aString [

	finishReason := aString
]

{ #category : 'accessing' }
GeminiStructuredResponse >> model [

	^ model
]

{ #category : 'accessing' }
GeminiStructuredResponse >> model: aString [

	model := aString
]

{ #category : 'printing' }
GeminiStructuredResponse >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: (model ifNil: [ '?' ]);
		nextPutAll: ' value=';
		print: self value;
		nextPut: $)
]

{ #category : 'accessing' }
GeminiStructuredResponse >> rawDictionary [

	^ rawDictionary
]

{ #category : 'accessing' }
GeminiStructuredResponse >> rawDictionary: aDictionary [

	rawDictionary := aDictionary
]

{ #category : 'accessing' }
GeminiStructuredResponse >> rawJson [

	^ rawJson
]

{ #category : 'accessing' }
GeminiStructuredResponse >> rawJson: aJsonString [

	rawJson := aJsonString
]

{ #category : 'accessing' }
GeminiStructuredResponse >> schema [

	^ schema
]

{ #category : 'accessing' }
GeminiStructuredResponse >> schema: anAISchema [

	schema := anAISchema
]

{ #category : 'accessing' }
GeminiStructuredResponse >> usage [

	^ usage
]

{ #category : 'accessing' }
GeminiStructuredResponse >> usage: anAIUsage [

	usage := anAIUsage
]

{ #category : 'accessing' }
GeminiStructuredResponse >> value [

	^ value ifNil: [ data ]
]

{ #category : 'accessing' }
GeminiStructuredResponse >> value: anObject [

	value := anObject
]
