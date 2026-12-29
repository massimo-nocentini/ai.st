"
I materialize schema-validated `OrderedDictionary` or `Array` payloads into Smalltalk domain objects.

Security invariant:
- I map ONLY properties declared in the `AISchema` (when provided), and I invoke a 1-arg mutator (`key:`) ONLY when that method is defined on a subclass below `Object` (`Object>>#error:`, `ProtoObject>>#become:`, `Object>>#halt:`, `Object>>#instVarAt:`, etc. are strictly excluded).
"
Class {
	#name : 'AIStructuredObjectMapper',
	#superclass : 'Object',
	#category : 'AI-Structured-Schema',
	#package : 'AI-Structured',
	#tag : 'Schema'
}

{ #category : 'mapping' }
AIStructuredObjectMapper class >> isSafeDomainSetter: aSelector onClass: aClass [

	| method owner |
	method := aClass lookupSelector: aSelector.
	method ifNil: [ ^ false ].
	owner := method methodClass.
	^ owner ~~ Object and: [ owner ~~ ProtoObject ]
]

{ #category : 'mapping' }
AIStructuredObjectMapper class >> materialize: normalizedValue as: aClassOrBlock [

	^ self materialize: normalizedValue as: aClassOrBlock schema: nil
]

{ #category : 'mapping' }
AIStructuredObjectMapper class >> materialize: normalizedValue as: aClassOrBlock schema: anAISchemaOrNil [

	| allowedKeys |
	aClassOrBlock ifNil: [ ^ normalizedValue ].
	normalizedValue isNil ifTrue: [ ^ nil ].
	aClassOrBlock isBlock ifTrue: [ ^ aClassOrBlock value: normalizedValue ].
	(normalizedValue isCollection and: [
		 normalizedValue isDictionary not and: [ normalizedValue isString not ] ]) ifTrue: [
		| elemSchema |
		elemSchema := (anAISchemaOrNil notNil and: [ anAISchemaOrNil schemaType = 'array' ])
			              ifTrue: [ anAISchemaOrNil itemsSchema ]
			              ifFalse: [ nil ].
		^ normalizedValue collect: [ :each |
			  self materialize: each as: aClassOrBlock schema: elemSchema ] ].
	normalizedValue isDictionary ifFalse: [ ^ normalizedValue ].
	allowedKeys := (anAISchemaOrNil notNil and: [
		                anAISchemaOrNil schemaType = 'object' and: [
			                anAISchemaOrNil properties notEmpty ] ])
		               ifTrue: [ anAISchemaOrNil properties keys asSet ]
		               ifFalse: [ nil ].
	^ self
		  populateInstance: aClassOrBlock new
		  fromDictionary: normalizedValue
		  allowedKeys: allowedKeys
]

{ #category : 'mapping' }
AIStructuredObjectMapper class >> populateInstance: anInstance fromDictionary: aDictionary [

	^ self
		  populateInstance: anInstance
		  fromDictionary: aDictionary
		  allowedKeys: nil
]

{ #category : 'mapping' }
AIStructuredObjectMapper class >> populateInstance: anInstance fromDictionary: aDictionary allowedKeys: allowedKeysSetOrNil [

	| cls ivNames |
	cls := anInstance class.
	ivNames := cls allInstVarNames.
	aDictionary keysAndValuesDo: [ :key :val |
		| keyStr |
		keyStr := key asString.
		(allowedKeysSetOrNil isNil or: [ allowedKeysSetOrNil includes: keyStr ]) ifTrue: [
			| setter |
			setter := (keyStr , ':') asSymbol.
			(self isSafeDomainSetter: setter onClass: cls)
				ifTrue: [ anInstance perform: setter with: val ]
				ifFalse: [
					(ivNames includes: keyStr) ifTrue: [
						anInstance instVarNamed: keyStr put: val ] ] ] ].
	^ anInstance
]
