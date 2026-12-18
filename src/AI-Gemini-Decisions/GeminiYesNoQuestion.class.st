"
I represent a yes/no (`noul`) question evaluated by the Gemini Decisions API.
Optional `trueDescription` and `falseDescription` refine what yes and no mean when the question alone could be ambiguous.
"
Class {
	#name : 'GeminiYesNoQuestion',
	#superclass : 'GeminiDecisionQuestion',
	#instVars : [
		'trueDescription',
		'falseDescription'
	],
	#category : 'AI-Gemini-Decisions-Questions',
	#package : 'AI-Gemini-Decisions',
	#tag : 'Questions'
}

{ #category : 'instance creation' }
GeminiYesNoQuestion class >> key: aKey instructions: aString [

	^ self new
		  key: aKey;
		  instructions: aString;
		  yourself
]

{ #category : 'instance creation' }
GeminiYesNoQuestion class >> key: aKey instructions: aString trueDescription: trueDesc falseDescription: falseDesc [

	^ (self key: aKey instructions: aString)
		  trueDescription: trueDesc;
		  falseDescription: falseDesc;
		  yourself
]

{ #category : 'converting' }
GeminiYesNoQuestion >> addCriteriaToJsonDictionary: aDictionary [

	| criteria |
	(trueDescription isNil and: [ falseDescription isNil ]) ifTrue: [ ^ self ].
	criteria := OrderedDictionary new.
	trueDescription ifNotNil: [ criteria at: 'true_description' put: trueDescription ].
	falseDescription ifNotNil: [ criteria at: 'false_description' put: falseDescription ].
	aDictionary at: 'criteria' put: criteria
]

{ #category : 'accessing' }
GeminiYesNoQuestion >> falseDescription [

	^ falseDescription
]

{ #category : 'accessing' }
GeminiYesNoQuestion >> falseDescription: aString [

	falseDescription := aString
]

{ #category : 'accessing' }
GeminiYesNoQuestion >> trueDescription [

	^ trueDescription
]

{ #category : 'accessing' }
GeminiYesNoQuestion >> trueDescription: aString [

	trueDescription := aString
]

{ #category : 'accessing' }
GeminiYesNoQuestion >> typeName [

	^ 'noul'
]

{ #category : 'validating' }
GeminiYesNoQuestion >> validate [

	super validate.
	(trueDescription notNil and: [ trueDescription isString not or: [ trueDescription isEmpty ] ])
		ifTrue: [
			AIValidationError signal: 'noul trueDescription must be a non-empty String when provided.' ].
	(falseDescription notNil and: [ falseDescription isString not or: [ falseDescription isEmpty ] ])
		ifTrue: [
			AIValidationError signal: 'noul falseDescription must be a non-empty String when provided.' ]
]
