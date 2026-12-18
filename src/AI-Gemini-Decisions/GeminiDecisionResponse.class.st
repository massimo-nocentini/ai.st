"
I represent the parsed response of a Gemini Decisions API call, holding typed `answers` indexed by question key (accessible by String or Symbol), token `usage` (`AIUsage`), `model`, and the raw JSON dictionary.
"
Class {
	#name : 'GeminiDecisionResponse',
	#superclass : 'Object',
	#instVars : [
		'answers',
		'usage',
		'model',
		'rawDictionary'
	],
	#category : 'AI-Gemini-Decisions-Answers',
	#package : 'AI-Gemini-Decisions',
	#tag : 'Answers'
}

{ #category : 'instance creation' }
GeminiDecisionResponse class >> answers: anOrderedDictionary usage: anAIUsage model: aModelString rawDictionary: aDictionary [

	^ self new
		  answers: anOrderedDictionary;
		  usage: anAIUsage;
		  model: aModelString;
		  rawDictionary: aDictionary;
		  yourself
]

{ #category : 'accessing' }
GeminiDecisionResponse >> answers [

	^ answers
]

{ #category : 'accessing' }
GeminiDecisionResponse >> answers: anOrderedDictionary [

	answers := anOrderedDictionary
]

{ #category : 'accessing' }
GeminiDecisionResponse >> at: aKey [

	^ answers at: aKey asString
]

{ #category : 'accessing' }
GeminiDecisionResponse >> at: aKey ifAbsent: aBlock [

	^ answers at: aKey asString ifAbsent: aBlock
]

{ #category : 'enumerating' }
GeminiDecisionResponse >> do: aBlock [

	answers valuesDo: aBlock
]

{ #category : 'testing' }
GeminiDecisionResponse >> includesKey: aKey [

	^ answers includesKey: aKey asString
]

{ #category : 'initialization' }
GeminiDecisionResponse >> initialize [

	super initialize.
	answers := OrderedDictionary new.
	usage := AIUsage new
]

{ #category : 'accessing' }
GeminiDecisionResponse >> keys [

	^ answers keys
]

{ #category : 'enumerating' }
GeminiDecisionResponse >> keysAndValuesDo: aBlock [

	answers keysAndValuesDo: aBlock
]

{ #category : 'accessing' }
GeminiDecisionResponse >> model [

	^ model
]

{ #category : 'accessing' }
GeminiDecisionResponse >> model: aModelString [

	model := aModelString
]

{ #category : 'printing' }
GeminiDecisionResponse >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		print: answers size;
		nextPutAll: ' answers';
		nextPutAll: ', in=';
		print: usage totalInputTokens;
		nextPutAll: ' tok)'
]

{ #category : 'accessing' }
GeminiDecisionResponse >> rawDictionary [

	^ rawDictionary
]

{ #category : 'accessing' }
GeminiDecisionResponse >> rawDictionary: aDictionary [

	rawDictionary := aDictionary
]

{ #category : 'accessing' }
GeminiDecisionResponse >> size [

	^ answers size
]

{ #category : 'accessing' }
GeminiDecisionResponse >> usage [

	^ usage
]

{ #category : 'accessing' }
GeminiDecisionResponse >> usage: anAIUsage [

	usage := anAIUsage
]
