"
I represent an ordered-rubric (`score`) question evaluated by the Gemini Decisions API.
Criteria is an ordered Array of 2 to 255 non-empty level descriptions ordered from lowest (index 0) to highest (index K-1).
"
Class {
	#name : 'GeminiScoreQuestion',
	#superclass : 'GeminiDecisionQuestion',
	#instVars : [
		'criteria'
	],
	#category : 'AI-Gemini-Decisions-Questions',
	#package : 'AI-Gemini-Decisions',
	#tag : 'Questions'
}

{ #category : 'instance creation' }
GeminiScoreQuestion class >> key: aKey instructions: aString criteria: aLevelCollection [

	^ self new
		  key: aKey;
		  instructions: aString;
		  criteria: aLevelCollection;
		  yourself
]

{ #category : 'instance creation' }
GeminiScoreQuestion class >> key: aKey instructions: aString rubric: aLevelCollection [

	^ self key: aKey instructions: aString criteria: aLevelCollection
]

{ #category : 'converting' }
GeminiScoreQuestion >> addCriteriaToJsonDictionary: aDictionary [

	aDictionary at: 'criteria' put: criteria asArray
]

{ #category : 'accessing' }
GeminiScoreQuestion >> criteria [

	^ criteria
]

{ #category : 'accessing' }
GeminiScoreQuestion >> criteria: aLevelCollection [

	aLevelCollection ifNil: [
		AIValidationError signal: 'Score question requires an ordered collection of rubric levels.' ].
	criteria := (aLevelCollection collect: [ :each |
		             each ifNil: [ '' ] ifNotNil: [ :s | s asString ] ]) asArray
]

{ #category : 'accessing' }
GeminiScoreQuestion >> levelCount [

	^ criteria ifNil: [ 0 ] ifNotNil: [ criteria size ]
]

{ #category : 'accessing' }
GeminiScoreQuestion >> rubric [

	^ criteria
]

{ #category : 'accessing' }
GeminiScoreQuestion >> rubric: aLevelCollection [

	self criteria: aLevelCollection
]

{ #category : 'accessing' }
GeminiScoreQuestion >> typeName [

	^ 'score'
]

{ #category : 'validating' }
GeminiScoreQuestion >> validate [

	super validate.
	(criteria isNil or: [ (criteria size between: 2 and: 255) not ]) ifTrue: [
		AIValidationError signal:
			'Score question requires between 2 and 255 rubric levels (got '
			, (criteria ifNil: [ 0 ] ifNotNil: [ criteria size ]) printString , ').' ].
	criteria withIndexDo: [ :level :index |
		(level isString and: [ level notEmpty ]) ifFalse: [
			AIValidationError signal:
				'Score rubric level at index ' , (index - 1) printString
				, ' must be a non-empty String.' ] ]
]
