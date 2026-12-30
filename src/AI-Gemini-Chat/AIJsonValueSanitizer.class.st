"
I sanitize Smalltalk values before JSON encoding and normalize decoded JSON tool arguments so `AIStonJsonCodec` (`STONJSON`) and `AISimdJsonCodec` (`SimdJSON`) exhibit 100% identical behavior:

- Deep-copies every `Dictionary` into a fresh `OrderedDictionary` and every non-string/non-byte `Collection` (`Array`, `OrderedCollection`, `Set`, etc.) into a distinct fresh `Array` instance so shared DAG sub-structures never trigger `STONJSON`'s `""shared reference detected""` error, while true ancestor cycles on the recursion stack become `'<cyclic reference>'`.
- Converts `Symbol` keys and values into genuine `String` instances (`isSymbol = false`), `Fraction` and `ScaledDecimal` into `Float`, non-finite `Float` (`NaN`, `Infinity`, `-Infinity`) into safe strings, `ByteArray` into single-line base64, and arbitrary Smalltalk objects (`Date`, `Point`, `Character`, `Class`, etc.) into their `printString` (`'<unprintable>'` on error).
- `normalizeDecodedArguments:` normalizes `SimdJSON`-decoded `Fraction` numbers (such as `1e-7` decoded as `1/10000000`) into `Float` and missing/`nil` `functionCall.args` into `OrderedDictionary new`.
"
Class {
	#name : 'AIJsonValueSanitizer',
	#superclass : 'Object',
	#instVars : [
		'maxDepth'
	],
	#category : 'AI-Gemini-Chat-Codec',
	#package : 'AI-Gemini-Chat',
	#tag : 'Codec'
}

{ #category : 'utilities' }
AIJsonValueSanitizer class >> decodeBase64Bytes: aBase64String [

	| cleaned |
	(aBase64String isNil or: [ aBase64String isString not ]) ifTrue: [ ^ #[  ] ].
	cleaned := aBase64String reject: [ :ch | ch isSeparator ].
	cleaned isEmpty ifTrue: [ ^ #[  ] ].
	^ ZnBase64Encoder new decode: cleaned
]

{ #category : 'testing' }
AIJsonValueSanitizer class >> isTextLike: anObject [

	^ (anObject respondsTo: #isText) and: [ anObject isText ]
]

{ #category : 'sanitizing' }
AIJsonValueSanitizer class >> normalizeDecodedArguments: aDictionaryOrNil [

	^ self new normalizeDecodedArguments: aDictionaryOrNil
]

{ #category : 'sanitizing' }
AIJsonValueSanitizer class >> plainStringFrom: aStringOrSymbol [

	| str |
	str := aStringOrSymbol asString.
	str := str isSymbol
		       ifTrue: [ String withAll: str ]
		       ifFalse: [ str copy ].
	str isByteString ifTrue: [ ^ str ].
	(str anySatisfy: [ :ch |
		 | cp |
		 cp := ch codePoint.
		 cp > 16r10FFFF or: [ cp between: 16rD800 and: 16rDFFF ] ]) ifFalse: [
		^ str ].
	^ String streamContents: [ :stream |
		  str do: [ :ch |
			  | cp |
			  cp := ch codePoint.
			  (cp > 16r10FFFF or: [ cp between: 16rD800 and: 16rDFFF ])
				  ifTrue: [ stream nextPut: (Character value: 16rFFFD) ]
				  ifFalse: [ stream nextPut: ch ] ] ]
]

{ #category : 'sanitizing' }
AIJsonValueSanitizer class >> sanitizeForJsonEncoding: anObject [

	^ self new sanitizeForJsonEncoding: anObject
]

{ #category : 'utilities' }
AIJsonValueSanitizer class >> singleLineBase64For: aByteArray [

	^ aByteArray asByteArray base64Encoded reject: [ :ch |
		  ch = Character cr or: [ ch = Character lf ] ]
]

{ #category : 'initialization' }
AIJsonValueSanitizer >> initialize [

	super initialize.
	maxDepth := 64
]

{ #category : 'accessing' }
AIJsonValueSanitizer >> maxDepth [

	^ maxDepth
]

{ #category : 'accessing' }
AIJsonValueSanitizer >> maxDepth: anInteger [

	maxDepth := anInteger
]

{ #category : 'sanitizing' }
AIJsonValueSanitizer >> normalizeDecodedArguments: aDictionaryOrNil [

	aDictionaryOrNil ifNil: [ ^ OrderedDictionary new ].
	aDictionaryOrNil isDictionary ifFalse: [
		AIResponseFormatError signal:
			'Gemini functionCall.args must be a JSON object (Dictionary), got '
			, aDictionaryOrNil class name , '.' ].
	^ self normalizeDecodedValue: aDictionaryOrNil
]

{ #category : 'private' }
AIJsonValueSanitizer >> normalizeDecodedValue: aValue [

	aValue ifNil: [ ^ nil ].
	(aValue == true or: [ aValue == false ]) ifTrue: [ ^ aValue ].
	aValue isInteger ifTrue: [ ^ aValue ].
	aValue isFloat ifTrue: [ ^ aValue ].
	aValue isNumber ifTrue: [ ^ aValue asFloat ].
	(aValue isString or: [ self class isTextLike: aValue ]) ifTrue: [
		^ self class plainStringFrom: aValue asString ].
	aValue isDictionary ifTrue: [
		| out |
		out := OrderedDictionary new: aValue size.
		aValue keysAndValuesDo: [ :k :v |
			out
				at: (self class plainStringFrom: k)
				put: (self normalizeDecodedValue: v) ].
		^ out ].
	(aValue isCollection and: [ (aValue isKindOf: ByteArray) not ]) ifTrue: [
		| list arr |
		list := OrderedCollection new: aValue size.
		aValue do: [ :each | list add: (self normalizeDecodedValue: each) ].
		arr := Array basicNew: list size.
		1 to: list size do: [ :i | arr at: i put: (list at: i) ].
		^ arr ].
	^ aValue
]

{ #category : 'private' }
AIJsonValueSanitizer >> sanitizeFloatValue: aFloat [

	aFloat isNaN ifTrue: [ ^ 'NaN' ].
	aFloat isInfinite ifTrue: [
		^ aFloat > 0.0
			  ifTrue: [ 'Infinity' ]
			  ifFalse: [ '-Infinity' ] ].
	^ aFloat
]

{ #category : 'sanitizing' }
AIJsonValueSanitizer >> sanitizeForJsonEncoding: anObject [

	^ self sanitizeValue: anObject stack: #(  ) depth: 0
]

{ #category : 'private' }
AIJsonValueSanitizer >> sanitizeKey: aKey [

	(aKey isString or: [ aKey isSymbol or: [ self class isTextLike: aKey ] ]) ifTrue: [
		^ self class plainStringFrom: aKey asString ].
	^ self class plainStringFrom:
		  ([ aKey printString ] on: Error do: [ '<unprintable-key>' ])
]

{ #category : 'private' }
AIJsonValueSanitizer >> sanitizeValue: val stack: identityStack depth: depth [

	| nextStack |
	val ifNil: [ ^ nil ].
	(val == true or: [ val == false ]) ifTrue: [ ^ val ].
	val isInteger ifTrue: [ ^ val ].
	val isFloat ifTrue: [ ^ self sanitizeFloatValue: val ].
	val isNumber ifTrue: [
		| flt |
		flt := [ val asFloat ] on: Error do: [ nil ].
		^ flt
			  ifNil: [ self class plainStringFrom: ([ val printString ] on: Error do: [ '0.0' ]) ]
			  ifNotNil: [ self sanitizeFloatValue: flt ] ].
	(val isString or: [ val isSymbol or: [ self class isTextLike: val ] ]) ifTrue: [
		^ self class plainStringFrom: val asString ].
	(val isKindOf: ByteArray) ifTrue: [
		^ self class singleLineBase64For: val ].
	(val isDictionary or: [ val isCollection ]) ifTrue: [
		(identityStack anySatisfy: [ :ancestor | ancestor == val ]) ifTrue: [
			^ '<cyclic reference>' ].
		depth >= maxDepth ifTrue: [ ^ '<max depth exceeded>' ].
		nextStack := identityStack copyWith: val.
		val isDictionary ifTrue: [
			| freshDict |
			freshDict := OrderedDictionary new: val size.
			val keysAndValuesDo: [ :k :v |
				freshDict
					at: (self sanitizeKey: k)
					put: (self sanitizeValue: v stack: nextStack depth: depth + 1) ].
			^ freshDict ].
		val isCollection ifTrue: [
			| list freshArray |
			list := OrderedCollection new: val size.
			val do: [ :each |
				list add: (self sanitizeValue: each stack: nextStack depth: depth + 1) ].
			freshArray := Array basicNew: list size.
			1 to: list size do: [ :i | freshArray at: i put: (list at: i) ].
			^ freshArray ] ].
	^ self class plainStringFrom:
		  ([ val printString ] on: Error do: [ '<unprintable>' ])
]
