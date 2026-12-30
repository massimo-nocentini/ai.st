Class {
	#name : 'AIJsonValueSanitizerTest',
	#superclass : 'TestCase',
	#category : 'AI-Gemini-Chat-Tests',
	#package : 'AI-Gemini-Chat-Tests'
}

{ #category : 'helpers' }
AIJsonValueSanitizerTest >> availableJsonCodecs [

	| codecs |
	codecs := OrderedCollection with: AIStonJsonCodec new.
	AISimdJsonCodec isAvailable ifTrue: [ codecs add: AISimdJsonCodec new ].
	^ codecs asArray
]

{ #category : 'tests' }
AIJsonValueSanitizerTest >> testBreaksTrueSelfReferentialCyclesWithoutAffectingSiblingDags [

	| cyclic outer shared sanitized |
	cyclic := Dictionary new.
	cyclic at: 'name' put: 'loop'.
	cyclic at: 'self' put: cyclic.
	shared := #( 'x' 'y' ).
	outer := OrderedDictionary new
		         at: 'cycle' put: cyclic;
		         at: 'left' put: shared;
		         at: 'right' put: shared;
		         yourself.
	sanitized := AIJsonValueSanitizer sanitizeForJsonEncoding: outer.
	self
		assert: ((sanitized at: 'cycle') at: 'self')
		equals: '<cyclic reference>'.
	self assert: (sanitized at: 'left') equals: #( 'x' 'y' ).
	self assert: (sanitized at: 'right') equals: #( 'x' 'y' ).
	self deny: (sanitized at: 'left') == (sanitized at: 'right').
	self availableJsonCodecs do: [ :codec |
		| encoded decoded |
		encoded := codec encode: sanitized.
		decoded := codec decode: encoded.
		self
			assert: ((decoded at: 'cycle') at: 'self')
			equals: '<cyclic reference>' ]
]

{ #category : 'tests' }
AIJsonValueSanitizerTest >> testDeepCopiesSharedDagArraysAndDictionariesAcrossBothJsonCodecs [

	| sharedLeaf sharedEmpty sharedDict payload sanitized |
	sharedLeaf := #( 10 20 30 ).
	sharedEmpty := #(  ).
	sharedDict := OrderedDictionary new
		              at: #tag put: #spur64;
		              at: 'items' put: sharedLeaf;
		              yourself.
	payload := OrderedDictionary new
		           at: #firstRef put: sharedDict;
		           at: #secondRef put: sharedDict;
		           at: #leafA put: sharedLeaf;
		           at: #leafB put: sharedLeaf;
		           at: #emptyA put: sharedEmpty;
		           at: #emptyB put: sharedEmpty;
		           yourself.
	sanitized := AIJsonValueSanitizer sanitizeForJsonEncoding: payload.
	self deny: (sanitized at: 'firstRef') == (sanitized at: 'secondRef').
	self deny: (sanitized at: 'leafA') == (sanitized at: 'leafB').
	self deny: (sanitized at: 'emptyA') == (sanitized at: 'emptyB').
	self availableJsonCodecs do: [ :codec |
		| json roundTripped |
		json := codec encode: sanitized.
		roundTripped := codec decode: json.
		self
			assert: ((roundTripped at: 'firstRef') at: 'tag')
			equals: 'spur64'.
		self
			assert: ((roundTripped at: 'secondRef') at: 'items')
			equals: #( 10 20 30 ) ]
]

{ #category : 'tests' }
AIJsonValueSanitizerTest >> testNormalizesSimdJsonFractionsAndMissingToolCallArguments [

	| emptyNorm rawArgs normalized badCall |
	emptyNorm := AIJsonValueSanitizer normalizeDecodedArguments: nil.
	self assert: emptyNorm isDictionary.
	self assert: emptyNorm isEmpty.

	rawArgs := OrderedDictionary new
		           at: #learningRate put: 1 / 10000000;
		           at: 'thresholds' put: { (1 / 4). 2. 0.5 };
		           yourself.
	normalized := AIJsonValueSanitizer normalizeDecodedArguments: rawArgs.
	self deny: normalized keys first isSymbol.
	self assert: (normalized at: 'learningRate') isFloat.
	self assert: ((normalized at: 'learningRate') closeTo: 1.0e-7).
	self assert: (normalized at: 'thresholds') first isFloat.
	self assert: (normalized at: 'thresholds') second equals: 2.

	badCall := OrderedDictionary new
		           at: 'functionCall'
		           put: (OrderedDictionary new
				            at: 'name' put: 'broken';
				            at: 'args' put: #( 1 2 3 );
				            yourself);
		           yourself.
	self
		should: [ AIToolCall fromGeminiPartDictionary: badCall ]
		raise: AIResponseFormatError
]

{ #category : 'tests' }
AIJsonValueSanitizerTest >> testSanitizesCollectionsNumbersBytesAndArbitraryObjects [

	| oc set payload sanitized |
	oc := OrderedCollection with: #alpha with: (1 / 2).
	set := Set with: 42.
	payload := OrderedDictionary new
		           at: #ordered put: oc;
		           at: #setValues put: set;
		           at: #fraction put: 3 / 4;
		           at: #nanValue put: Float nan;
		           at: #posInf put: Float infinity;
		           at: #negInf put: Float infinity negated;
		           at: #bytes put: #[ 1 2 3 4 ];
		           at: #point put: 12 @ 34;
		           at: #date put: (Date year: 2026 month: 12 day: 29);
		           at: #classObj put: Array;
		           yourself.
	sanitized := AIJsonValueSanitizer sanitizeForJsonEncoding: payload.
	self assert: (sanitized at: 'ordered') isArray.
	self deny: (sanitized at: 'ordered') first isSymbol.
	self assert: (sanitized at: 'ordered') second equals: 0.5.
	self assert: (sanitized at: 'setValues') equals: #( 42 ).
	self assert: (sanitized at: 'fraction') equals: 0.75.
	self assert: (sanitized at: 'nanValue') equals: 'NaN'.
	self assert: (sanitized at: 'posInf') equals: 'Infinity'.
	self assert: (sanitized at: 'negInf') equals: '-Infinity'.
	self assert: (sanitized at: 'bytes') equals: 'AQIDBA=='.
	self assert: (sanitized at: 'point') equals: (12 @ 34) printString.
	self assert: (sanitized at: 'classObj') equals: 'Array'.
	self availableJsonCodecs do: [ :codec |
		| json decoded |
		json := codec encode: sanitized.
		decoded := codec decode: json.
		self assert: (decoded at: 'point') equals: (12 @ 34) printString.
		self assert: (decoded at: 'nanValue') equals: 'NaN' ]
]

{ #category : 'tests' }
AIJsonValueSanitizerTest >> testSanitizesInvalidWideStringSurrogatesAndOutOfRangeCodePointsAcrossBothCodecs [

	| badWide payload sanitized |
	badWide := WideString new: 4.
	badWide at: 1 put: $A.
	badWide at: 2 put: (Character value: 16rD800).
	badWide at: 3 put: (Character value: 16r110000).
	badWide at: 4 put: $Z.
	payload := OrderedDictionary new
		           at: 'badText' put: badWide;
		           yourself.
	sanitized := AIJsonValueSanitizer sanitizeForJsonEncoding: payload.
	self assert: ((sanitized at: 'badText') at: 1) equals: $A.
	self
		assert: ((sanitized at: 'badText') at: 2)
		equals: (Character value: 16rFFFD).
	self
		assert: ((sanitized at: 'badText') at: 3)
		equals: (Character value: 16rFFFD).
	self assert: ((sanitized at: 'badText') at: 4) equals: $Z.
	self availableJsonCodecs do: [ :codec |
		| json decoded |
		json := codec encode: sanitized.
		decoded := codec decode: json.
		self assert: (decoded at: 'badText') size equals: 4.
		self assert: ((decoded at: 'badText') at: 1) equals: $A.
		self assert: ((decoded at: 'badText') at: 4) equals: $Z ]
]

{ #category : 'tests' }
AIJsonValueSanitizerTest >> testConvertsPharoTextInstancesToPlainStringsInsteadOfCharacterArrays [

	| richText payload sanitized |
	richText := 'Hello Pharo!' asText.
	payload := OrderedDictionary new
		           at: 'greeting' put: richText;
		           at: ('keyText' asText) put: { richText };
		           yourself.
	sanitized := AIJsonValueSanitizer sanitizeForJsonEncoding: payload.
	self assert: (sanitized at: 'greeting') isString.
	self assert: (sanitized at: 'greeting') equals: 'Hello Pharo!'.
	self assert: (sanitized at: 'keyText') first equals: 'Hello Pharo!'.
	self availableJsonCodecs do: [ :codec |
		| json decoded |
		json := codec encode: sanitized.
		decoded := codec decode: json.
		self assert: (decoded at: 'greeting') equals: 'Hello Pharo!'.
		self assert: (decoded at: 'keyText') first equals: 'Hello Pharo!' ]
]
