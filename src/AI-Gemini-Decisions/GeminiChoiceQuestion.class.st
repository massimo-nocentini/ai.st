"
I represent a closed-set single-select (`choice`) question evaluated by the Gemini Decisions API.
Criteria maps 2 to 255 option keys to option descriptions (empty string `''` is allowed when an option key is self-explanatory).
"
Class {
	#name : 'GeminiChoiceQuestion',
	#superclass : 'GeminiDecisionQuestion',
	#instVars : [
		'criteria'
	],
	#category : 'AI-Gemini-Decisions-Questions',
	#package : 'AI-Gemini-Decisions',
	#tag : 'Questions'
}

{ #category : 'instance creation' }
GeminiChoiceQuestion class >> key: aKey instructions: aString criteria: aCriteria [

	^ self new
		  key: aKey;
		  instructions: aString;
		  criteria: aCriteria;
		  yourself
]

{ #category : 'converting' }
GeminiChoiceQuestion class >> normalizeCriteria: aCriteria [

	| normalized |
	aCriteria ifNil: [
		AIValidationError signal: 'Choice question requires criteria.' ].
	normalized := OrderedDictionary new.
	aCriteria isDictionary
		ifTrue: [
			aCriteria keysAndValuesDo: [ :k :v |
				normalized at: k asString put: (v ifNil: [ '' ] ifNotNil: [ :s | s asString ]) ] ]
		ifFalse: [
			aCriteria isCollection ifFalse: [
				AIValidationError signal:
					'Choice criteria must be a Dictionary or collection of Associations/keys.' ].
			aCriteria do: [ :each |
				(each isKindOf: Association)
					ifTrue: [
						normalized
							at: each key asString
							put: (each value ifNil: [ '' ] ifNotNil: [ :s | s asString ]) ]
					ifFalse: [ normalized at: each asString put: '' ] ] ].
	^ normalized
]

{ #category : 'validating' }
GeminiChoiceQuestion class >> validateOptionKey: aKeyString [

	| utf8Size |
	(aKeyString isNil or: [ aKeyString isString not or: [ aKeyString isEmpty ] ]) ifTrue: [
		AIValidationError signal: 'Choice option key must be a non-empty String.' ].
	aKeyString size > 128 ifTrue: [
		AIValidationError signal:
			'Choice option key exceeds 128 characters: ' , aKeyString printString ].
	utf8Size := aKeyString utf8Encoded size.
	utf8Size > 512 ifTrue: [
		AIValidationError signal:
			'Choice option key exceeds 512 UTF-8 bytes: ' , aKeyString printString ].
	(aKeyString first = Character space or: [ aKeyString last = Character space ]) ifTrue: [
		AIValidationError signal:
			'Choice option key must not have leading or trailing spaces: ' , aKeyString printString ].
	aKeyString do: [ :ch |
		| cp |
		cp := ch codePoint.
		(cp < 32 or: [ (cp between: 127 and: 159) ]) ifTrue: [
			AIValidationError signal:
				'Choice option key must not contain control characters: ' , aKeyString printString ].
		(ch isSeparator and: [ cp ~= 32 ]) ifTrue: [
			AIValidationError signal:
				'Choice option key must not contain non-ASCII whitespace: ' , aKeyString printString ] ]
]

{ #category : 'converting' }
GeminiChoiceQuestion >> addCriteriaToJsonDictionary: aDictionary [

	aDictionary at: 'criteria' put: criteria copy
]

{ #category : 'accessing' }
GeminiChoiceQuestion >> criteria [

	^ criteria
]

{ #category : 'accessing' }
GeminiChoiceQuestion >> criteria: aCriteria [

	criteria := self class normalizeCriteria: aCriteria
]

{ #category : 'accessing' }
GeminiChoiceQuestion >> optionKeys [

	^ criteria keys
]

{ #category : 'accessing' }
GeminiChoiceQuestion >> typeName [

	^ 'choice'
]

{ #category : 'validating' }
GeminiChoiceQuestion >> validate [

	super validate.
	(criteria isNil or: [ (criteria size between: 2 and: 255) not ]) ifTrue: [
		AIValidationError signal:
			'Choice question requires between 2 and 255 options (got '
			, (criteria ifNil: [ 0 ] ifNotNil: [ criteria size ]) printString , ').' ].
	criteria keysAndValuesDo: [ :optionKey :description |
		self class validateOptionKey: optionKey.
		description isString ifFalse: [
			AIValidationError signal:
				'Choice option description for ''' , optionKey , ''' must be a String.' ] ]
]
