Class {
	#name : 'AISchemaTest',
	#superclass : 'TestCase',
	#category : 'AI-Structured-Tests',
	#package : 'AI-Structured-Tests'
}

{ #category : 'tests' }
AISchemaTest >> testFluentSchemaValidationAndKeyOrderingFromUnorderedDictionary [

	| schema unordered normalized roundTripped |
	schema := AISchema object: [ :s |
		          s
			          description: 'Crash diagnosis';
			          string: #firstKey description: 'First';
			          enum: #severity values: #( 'low' 'high' );
			          integer: #line required: false;
			          array: #tags of: AISchema string ].

	unordered := Dictionary new
		             at: 'tags' put: #( 'jit' 'spur' );
		             at: 'severity' put: 'high';
		             at: 'firstKey' put: 'Cogit';
		             at: 'line' put: 12.0;
		             yourself.
	normalized := schema validateAndNormalize: unordered.
	self assert: (normalized isKindOf: OrderedDictionary).
	self assert: normalized keys asArray equals: #( 'firstKey' 'severity' 'line' 'tags' ).
	self assert: (normalized at: 'line') equals: 12.

	"Optional non-nullable field returned as null is omitted cleanly"
	unordered at: 'line' put: nil.
	normalized := schema validateAndNormalize: unordered.
	self deny: (normalized includesKey: 'line').

	roundTripped := AISchema fromJsonSchemaDictionary: schema asJsonSchemaDictionary.
	self assert: roundTripped asJsonSchemaDictionary equals: schema asJsonSchemaDictionary.

	self
		should: [
			schema validateAndNormalize: (Dictionary new
					 at: 'severity' put: 'high';
					 at: 'tags' put: #(  );
					 yourself) ]
		raise: AIResponseFormatError.
	self
		should: [
			schema validateAndNormalize: (Dictionary new
					 at: 'firstKey' put: 'Cogit';
					 at: 'severity' put: 'invalid';
					 at: 'tags' put: #(  );
					 yourself) ]
		raise: AIResponseFormatError.
	self
		should: [
			schema validateAndNormalize: (Dictionary new
					 at: 'firstKey' put: 'Cogit';
					 at: 'severity' put: 'high';
					 at: 'tags' put: #(  );
					 at: 'extra' put: 1;
					 yourself) ]
		raise: AIResponseFormatError
]

{ #category : 'tests' }
AISchemaTest >> testFromJsonSchemaDictionaryPreservesExactJsonAndSemantics [

	| openDict openSchema parsed intEnumDict intSchema nullableEnumDict nullSchema arrayNoItemsDict arrSchema closedWithTitle parsedClosed constSchema |
	openDict := OrderedDictionary new
		            at: 'type' put: 'object';
		            at: 'properties'
		            put: (OrderedDictionary new
				             at: 'x'
				             put: (OrderedDictionary new
						              at: 'type' put: 'integer';
						              at: 'minimum' put: 1;
						              at: 'maximum' put: 10;
						              yourself);
				             yourself);
		            at: 'required' put: #( 'x' );
		            yourself.
	openSchema := AISchema fromJsonSchemaDictionary: openDict.
	self assert: openSchema asJsonSchemaDictionary equals: openDict.

	"JSON Schema default allows extra properties when additionalProperties is absent"
	parsed := openSchema validateAndNormalize: (Dictionary new
			           at: 'x' put: 5;
			           at: 'extraAllowed' put: 'yes';
			           yourself).
	self assert: (parsed at: 'extraAllowed') equals: 'yes'.
	self
		should: [ openSchema validateAndNormalize: (Dictionary new at: 'x' put: 0; yourself) ]
		raise: AIResponseFormatError.

	"Typed integer enum [1, 2, 3] stays integer and rejects 99"
	intEnumDict := OrderedDictionary new
		               at: 'type' put: 'integer';
		               at: 'enum' put: #( 1 2 3 );
		               yourself.
	intSchema := AISchema fromJsonSchemaDictionary: intEnumDict.
	self assert: intSchema asJsonSchemaDictionary equals: intEnumDict.
	self assert: (intSchema validateAndNormalize: 2) equals: 2.
	self should: [ intSchema validateAndNormalize: 99 ] raise: AIResponseFormatError.

	"Enum with null ['a', nil] preserves nil instead of 'nil'"
	nullableEnumDict := OrderedDictionary new
		                    at: 'type' put: #( 'string' 'null' );
		                    at: 'enum' put: { 'a'. nil };
		                    yourself.
	nullSchema := AISchema fromJsonSchemaDictionary: nullableEnumDict.
	self assert: nullSchema asJsonSchemaDictionary equals: nullableEnumDict.
	self assert: (nullSchema validateAndNormalize: nil) isNil.
	self should: [ nullSchema validateAndNormalize: 'nil' ] raise: AIResponseFormatError.

	"Array without items encodes and validates without error"
	arrayNoItemsDict := OrderedDictionary new
		                    at: 'type' put: 'array';
		                    yourself.
	arrSchema := AISchema fromJsonSchemaDictionary: arrayNoItemsDict.
	self assert: arrSchema asJsonSchemaDictionary equals: arrayNoItemsDict.
	self assert: (arrSchema validateAndNormalize: #( 1 'two' true )) equals: #( 1 'two' true ).

	"Unsupported keywords (anyOf, $ref, pattern) signal AIValidationError instead of silently ignoring constraints"
	#( 'anyOf' '$ref' 'pattern' ) do: [ :kw |
		self
			should: [
				AISchema fromJsonSchemaDictionary: (OrderedDictionary new
						 at: kw put: 'x';
						 yourself) ]
			raise: AIValidationError ].

	"Closed schema with title keeps title unchanged, and subsequent mutation updates wire JSON"
	closedWithTitle := OrderedDictionary new
		                   at: 'title' put: 'MCPArgs';
		                   at: 'type' put: 'object';
		                   at: 'additionalProperties' put: false;
		                   at: 'properties'
		                   put: (OrderedDictionary new
				                    at: 'tag'
				                    put: (OrderedDictionary new
						                     at: 'type' put: 'string';
						                     at: 'minLength' put: 2;
						                     yourself);
				                    yourself);
		                   yourself.
	parsedClosed := AISchema fromJsonSchemaDictionary: closedWithTitle.
	self assert: parsedClosed asJsonSchemaDictionary equals: closedWithTitle.
	self
		should: [ parsedClosed validateAndNormalize: (Dictionary new at: 'tag' put: 'a'; yourself) ]
		raise: AIResponseFormatError.
	parsedClosed string: #added.
	self assert: ((parsedClosed asJsonSchemaDictionary at: 'properties') includesKey: 'added').

	constSchema := AISchema fromJsonSchemaDictionary: (OrderedDictionary new
			               at: 'type' put: 'string';
			               at: 'const' put: 'exact';
			               at: 'format' put: 'date-time';
			               yourself).
	self assert: constSchema format equals: 'date-time'.
	self assert: ((constSchema asJsonSchemaDictionary) at: 'format') equals: 'date-time'.
	self assert: (constSchema validateAndNormalize: 'exact') equals: 'exact'.
	self should: [ constSchema validateAndNormalize: 'zzz' ] raise: AIResponseFormatError
]

{ #category : 'tests' }
AISchemaTest >> testInheritedPragmasDeterministicSlotOrderAndSafeObjectMapper [

	| schema normalized obj |
	schema := AISchema forClass: AISampleSubBugDiagnosis.
	"Deterministic slot order: subsystem, severity, frameCount, error, commitSha"
	self
		assert: schema properties keys asArray
		equals: #( 'subsystem' 'severity' 'frameCount' 'error' 'commitSha' ).
	self assert: ((schema properties at: 'frameCount') schemaType) equals: 'integer'.
	self deny: (schema requiredKeys includes: 'frameCount').
	self deny: (schema requiredKeys includes: 'error').
	self assert: (schema requiredKeys includes: 'commitSha').

	"Mapper writes slot `error` safely WITHOUT calling Object>>#error: and ignores undeclared `become` gadget"
	schema additionalProperties: true.
	normalized := schema validateAndNormalize: (Dictionary new
			               at: 'subsystem' put: 'Spur64';
			               at: 'severity' put: 'high';
			               at: 'frameCount' put: 9;
			               at: 'error' put: 'segfault text';
			               at: 'commitSha' put: 'abc1234';
			               at: 'become' put: 'ignored';
			               yourself).
	obj := AIStructuredObjectMapper
		       materialize: normalized
		       as: AISampleSubBugDiagnosis
		       schema: schema.
	self assert: (obj isKindOf: AISampleSubBugDiagnosis).
	self assert: obj frameCount equals: 9.
	self assert: obj errorSlotValue equals: 'segfault text'.
	self assert: obj commitSha equals: 'abc1234'
]
