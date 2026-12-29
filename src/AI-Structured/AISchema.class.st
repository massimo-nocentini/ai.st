"
I am a fluent JSON Schema builder and validator used for Gemini Structured Outputs (`responseJsonSchema`) and MCP tool `inputSchema` / `outputSchema` definitions.

Key invariants:
- Schemas parsed via `fromJsonSchemaDictionary:` save a deep copy of the original dictionary as their FINAL parsing step (`asJsonSchemaDictionary` returns a copy of it unchanged, preserving `title`, `$schema`, `default`, etc.), while ANY subsequent mutation on the `AISchema` instance clears `rawSchemaDictionary` so wire serialization reflects the mutation.
- Enforces `type`, `nullable`, `enum`, `const`, `minimum`, `maximum`, `exclusiveMinimum`, `exclusiveMaximum`, `multipleOf`, `minLength`, `maxLength`, `minItems`, `maxItems`, `uniqueItems`, `minProperties`, `maxProperties`, `properties`, `required`, `items`, and `additionalProperties` (boolean or sub-schema), and signals `AIValidationError` on any unsupported validation keyword (`pattern`, `anyOf`, `oneOf`, `allOf`, `not`, `$ref`, etc.) so constraints are never silently ignored.
"
Class {
	#name : 'AISchema',
	#superclass : 'Object',
	#instVars : [
		'schemaType',
		'descriptionText',
		'formatName',
		'nullable',
		'enumValues',
		'hasConst',
		'constValue',
		'minimumValue',
		'maximumValue',
		'exclusiveMinimumValue',
		'exclusiveMaximumValue',
		'multipleOfValue',
		'minLengthValue',
		'maxLengthValue',
		'minItemsValue',
		'maxItemsValue',
		'uniqueItems',
		'minPropertiesValue',
		'maxPropertiesValue',
		'properties',
		'requiredKeys',
		'itemsSchema',
		'additionalProperties',
		'additionalPropertiesSchema',
		'rawSchemaDictionary'
	],
	#category : 'AI-Structured-Schema',
	#package : 'AI-Structured',
	#tag : 'Schema'
}

{ #category : 'instance creation' }
AISchema class >> arrayOf: anItemSchema [

	^ self new
		  schemaType: 'array';
		  itemsSchema: anItemSchema;
		  yourself
]

{ #category : 'instance creation' }
AISchema class >> boolean [

	^ self new
		  schemaType: 'boolean';
		  yourself
]

{ #category : 'instance creation' }
AISchema class >> boolean: aDescriptionString [

	^ self boolean
		  description: aDescriptionString;
		  yourself
]

{ #category : 'instance creation' }
AISchema class >> deepCopyJsonValue: anObject [

	anObject isDictionary ifTrue: [
		| copy |
		copy := anObject species new.
		anObject keysAndValuesDo: [ :k :v |
			copy at: k put: (self deepCopyJsonValue: v) ].
		^ copy ].
	(anObject isCollection and: [ anObject isString not ]) ifTrue: [
		^ anObject collect: [ :each | self deepCopyJsonValue: each ] ].
	^ anObject
]

{ #category : 'instance creation' }
AISchema class >> enum: aValueCollection [

	| vals |
	vals := aValueCollection asArray.
	vals isEmpty ifTrue: [
		AIValidationError signal: 'AISchema enum requires at least one allowed value.' ].
	^ self string
		  enumValues: vals;
		  yourself
]

{ #category : 'instance creation' }
AISchema class >> forClass: aClass [

	^ self object: [ :builder |
		  | hierarchy specsByField slotNames orderedFieldNames |
		  hierarchy := (aClass withAllSuperclasses reject: [ :cls |
			                cls == Object or: [ cls == ProtoObject ] ]) reversed.
		  specsByField := Dictionary new.
		  hierarchy do: [ :cls |
			  (cls selectors asArray sorted) do: [ :sel |
				  | method |
				  method := cls >> sel.
				  method pragmas do: [ :pragma |
					  pragma selector = #aiField:type:description: ifTrue: [
						  | fName |
						  fName := (pragma argumentAt: 1) asString.
						  specsByField at: fName put: {
								  fName.
								  ((self schemaForTypeName: (pragma argumentAt: 2))
									   description: (pragma argumentAt: 3);
									   yourself).
								  true } ].
					  pragma selector = #aiField:type:description:required: ifTrue: [
						  | fName |
						  fName := (pragma argumentAt: 1) asString.
						  specsByField at: fName put: {
								  fName.
								  ((self schemaForTypeName: (pragma argumentAt: 2))
									   description: (pragma argumentAt: 3);
									   yourself).
								  (pragma argumentAt: 4) == true } ] ] ] ].
		  slotNames := aClass allInstVarNames collect: #asString.
		  specsByField isEmpty
			  ifTrue: [
				  slotNames do: [ :ivName | builder string: ivName required: true ] ]
			  ifFalse: [
				  orderedFieldNames := OrderedCollection new.
				  slotNames do: [ :ivName |
					  (specsByField includesKey: ivName) ifTrue: [
						  orderedFieldNames add: ivName ] ].
				  ((specsByField keys reject: [ :k | slotNames includes: k ]) asArray sorted)
					  do: [ :extraName | orderedFieldNames add: extraName ].
				  orderedFieldNames do: [ :fName |
					  | spec |
					  spec := specsByField at: fName.
					  builder
						  property: spec first
						  schema: spec second
						  required: spec third ] ] ]
]

{ #category : 'instance creation' }
AISchema class >> fromJsonSchemaDictionary: aDictionary [

	| supported typeVal schema props reqs addProps |
	(aDictionary isNil or: [ aDictionary isDictionary not ]) ifTrue: [
		AIValidationError signal: 'JSON Schema dictionary must be a Dictionary.' ].
	supported := self supportedSchemaKeywords.
	aDictionary keysDo: [ :kw |
		(supported includes: kw asString) ifFalse: [
			AIValidationError signal:
				'Unsupported JSON Schema keyword ''' , kw asString , ''' in AISchema.' ] ].
	typeVal := aDictionary at: 'type' ifAbsent: [
		           (aDictionary includesKey: 'properties')
			           ifTrue: [ 'object' ]
			           ifFalse: [
				           (aDictionary includesKey: 'items')
					           ifTrue: [ 'array' ]
					           ifFalse: [ 'any' ] ] ].
	(typeVal isCollection and: [ typeVal isString not ])
		ifTrue: [
			| lowered nonNull |
			lowered := (typeVal collect: [ :t | t asString asLowercase ]) asArray.
			nonNull := lowered reject: [ :t | t = 'null' ].
			nonNull size > 1 ifTrue: [
				AIValidationError signal:
					'Multi-type union ' , typeVal printString , ' is not supported by AISchema.' ].
			schema := self new
				          schemaType: (nonNull ifEmpty: [ 'null' ] ifNotEmpty: [ nonNull first ]);
				          additionalProperties: nil;
				          yourself.
			(lowered includes: 'null') ifTrue: [ schema beNullable ] ]
		ifFalse: [
			schema := self new
				          schemaType: typeVal asString;
				          additionalProperties: nil;
				          yourself.
			schema schemaType = 'null' ifTrue: [ schema beNullable ] ].
	(aDictionary at: 'description' ifAbsent: [ nil ]) ifNotNil: [ :d |
		schema description: d asString ].
	(aDictionary at: 'format' ifAbsent: [ nil ]) ifNotNil: [ :fmt |
		fmt isString ifFalse: [ AIValidationError signal: 'format must be a String.' ].
		schema format: fmt ].
	(aDictionary at: 'nullable' ifAbsent: [ false ]) == true ifTrue: [
		schema beNullable ].
	(aDictionary includesKey: 'const') ifTrue: [
		| cVal |
		cVal := aDictionary at: 'const'.
		schema constValue: cVal.
		cVal isNil ifTrue: [ schema beNullable ] ].
	(aDictionary includesKey: 'enum') ifTrue: [
		| rawEnum |
		rawEnum := aDictionary at: 'enum'.
		(rawEnum isCollection and: [ rawEnum isString not and: [ rawEnum notEmpty ] ])
			ifFalse: [ AIValidationError signal: 'JSON Schema enum must be a non-empty array.' ].
		schema enumValues: rawEnum asArray.
		(schema enumValues includes: nil) ifTrue: [ schema beNullable ] ].
	(aDictionary at: 'minimum' ifAbsent: [ nil ]) ifNotNil: [ :v |
		v isNumber ifFalse: [ AIValidationError signal: 'minimum must be numeric.' ].
		schema minimum: v ].
	(aDictionary at: 'maximum' ifAbsent: [ nil ]) ifNotNil: [ :v |
		v isNumber ifFalse: [ AIValidationError signal: 'maximum must be numeric.' ].
		schema maximum: v ].
	(aDictionary at: 'exclusiveMinimum' ifAbsent: [ nil ]) ifNotNil: [ :v |
		v isNumber ifFalse: [ AIValidationError signal: 'exclusiveMinimum must be numeric.' ].
		schema exclusiveMinimum: v ].
	(aDictionary at: 'exclusiveMaximum' ifAbsent: [ nil ]) ifNotNil: [ :v |
		v isNumber ifFalse: [ AIValidationError signal: 'exclusiveMaximum must be numeric.' ].
		schema exclusiveMaximum: v ].
	(aDictionary at: 'multipleOf' ifAbsent: [ nil ]) ifNotNil: [ :v |
		(v isNumber and: [ v > 0 ]) ifFalse: [
			AIValidationError signal: 'multipleOf must be a positive Number.' ].
		schema multipleOf: v ].
	(aDictionary at: 'minLength' ifAbsent: [ nil ]) ifNotNil: [ :v |
		(v isInteger and: [ v >= 0 ]) ifFalse: [
			AIValidationError signal: 'minLength must be a non-negative Integer.' ].
		schema minLength: v ].
	(aDictionary at: 'maxLength' ifAbsent: [ nil ]) ifNotNil: [ :v |
		(v isInteger and: [ v >= 0 ]) ifFalse: [
			AIValidationError signal: 'maxLength must be a non-negative Integer.' ].
		schema maxLength: v ].
	(aDictionary at: 'minItems' ifAbsent: [ nil ]) ifNotNil: [ :v |
		(v isInteger and: [ v >= 0 ]) ifFalse: [
			AIValidationError signal: 'minItems must be a non-negative Integer.' ].
		schema minItems: v ].
	(aDictionary at: 'maxItems' ifAbsent: [ nil ]) ifNotNil: [ :v |
		(v isInteger and: [ v >= 0 ]) ifFalse: [
			AIValidationError signal: 'maxItems must be a non-negative Integer.' ].
		schema maxItems: v ].
	(aDictionary at: 'uniqueItems' ifAbsent: [ false ]) == true ifTrue: [
		schema uniqueItems: true ].
	(aDictionary at: 'minProperties' ifAbsent: [ nil ]) ifNotNil: [ :v |
		(v isInteger and: [ v >= 0 ]) ifFalse: [
			AIValidationError signal: 'minProperties must be a non-negative Integer.' ].
		schema minProperties: v ].
	(aDictionary at: 'maxProperties' ifAbsent: [ nil ]) ifNotNil: [ :v |
		(v isInteger and: [ v >= 0 ]) ifFalse: [
			AIValidationError signal: 'maxProperties must be a non-negative Integer.' ].
		schema maxProperties: v ].
	schema schemaType = 'array' ifTrue: [
		(aDictionary at: 'items' ifAbsent: [ nil ]) ifNotNil: [ :it |
			it isDictionary ifFalse: [
				AIValidationError signal: 'Tuple array items schema is not supported.' ].
			schema itemsSchema: (self fromJsonSchemaDictionary: it) ] ].
	schema schemaType = 'object' ifTrue: [
		props := aDictionary at: 'properties' ifAbsent: [ OrderedDictionary new ].
		reqs := ((aDictionary at: 'required' ifAbsent: [ #(  ) ]) collect: #asString) asSet.
		props keysAndValuesDo: [ :k :subDict |
			schema
				property: k asString
				schema: (self fromJsonSchemaDictionary: subDict)
				required: (reqs includes: k asString) ].
		(aDictionary includesKey: 'additionalProperties') ifTrue: [
			addProps := aDictionary at: 'additionalProperties'.
			addProps isDictionary
				ifTrue: [
					schema additionalProperties: true.
					schema additionalPropertiesSchema: (self fromJsonSchemaDictionary: addProps) ]
				ifFalse: [ schema additionalProperties: addProps == true ] ] ].
	"Save deep copy LAST so none of the setters called during parsing clear it."
	schema rawSchemaDictionary: (self deepCopyJsonValue: aDictionary).
	^ schema
]

{ #category : 'instance creation' }
AISchema class >> integer [

	^ self new
		  schemaType: 'integer';
		  yourself
]

{ #category : 'instance creation' }
AISchema class >> integer: aDescriptionString [

	^ self integer
		  description: aDescriptionString;
		  yourself
]

{ #category : 'instance creation' }
AISchema class >> number [

	^ self new
		  schemaType: 'number';
		  yourself
]

{ #category : 'instance creation' }
AISchema class >> number: aDescriptionString [

	^ self number
		  description: aDescriptionString;
		  yourself
]

{ #category : 'instance creation' }
AISchema class >> object: aBuilderBlock [

	| schema |
	schema := self new
		          schemaType: 'object';
		          additionalProperties: false;
		          yourself.
	aBuilderBlock value: schema.
	^ schema
]

{ #category : 'private' }
AISchema class >> schemaForTypeName: aSymbolOrString [

	| t |
	t := aSymbolOrString asString asLowercase.
	t = 'string' ifTrue: [ ^ self string ].
	t = 'integer' ifTrue: [ ^ self integer ].
	t = 'number' ifTrue: [ ^ self number ].
	t = 'float' ifTrue: [ ^ self number ].
	t = 'boolean' ifTrue: [ ^ self boolean ].
	AIValidationError signal: 'Unsupported pragma field type: ' , aSymbolOrString asString
]

{ #category : 'instance creation' }
AISchema class >> string [

	^ self new
		  schemaType: 'string';
		  yourself
]

{ #category : 'instance creation' }
AISchema class >> string: aDescriptionString [

	^ self string
		  description: aDescriptionString;
		  yourself
]

{ #category : 'constants' }
AISchema class >> supportedSchemaKeywords [

	^ #( 'type' 'description' 'format' 'title' 'default' 'examples' '$schema' '$id' '$comment'
	     'nullable' 'readOnly' 'writeOnly' 'deprecated' 'enum' 'const'
	     'minimum' 'maximum' 'exclusiveMinimum' 'exclusiveMaximum' 'multipleOf'
	     'minLength' 'maxLength' 'minItems' 'maxItems' 'uniqueItems'
	     'minProperties' 'maxProperties' 'properties' 'required' 'items' 'additionalProperties' ) asSet
]

{ #category : 'accessing' }
AISchema >> additionalProperties [

	^ additionalProperties
]

{ #category : 'accessing' }
AISchema >> additionalProperties: aBooleanOrNil [

	rawSchemaDictionary := nil.
	additionalProperties := aBooleanOrNil
]

{ #category : 'accessing' }
AISchema >> additionalPropertiesSchema [

	^ additionalPropertiesSchema
]

{ #category : 'accessing' }
AISchema >> additionalPropertiesSchema: anAISchemaOrNil [

	rawSchemaDictionary := nil.
	additionalPropertiesSchema := anAISchemaOrNil
]

{ #category : 'fluent - properties' }
AISchema >> array: aName of: anItemSchema [

	^ self property: aName schema: (self class arrayOf: anItemSchema) required: true
]

{ #category : 'fluent - properties' }
AISchema >> array: aName of: anItemSchema description: aDescriptionString [

	^ self
		  property: aName
		  schema: ((self class arrayOf: anItemSchema)
				   description: aDescriptionString;
				   yourself)
		  required: true
]

{ #category : 'fluent - properties' }
AISchema >> array: aName of: anItemSchema description: aDescriptionString required: reqBoolean [

	^ self
		  property: aName
		  schema: ((self class arrayOf: anItemSchema)
				   description: aDescriptionString;
				   yourself)
		  required: reqBoolean
]

{ #category : 'converting' }
AISchema >> asJsonSchemaDictionary [

	| dict propDict |
	rawSchemaDictionary ifNotNil: [ ^ self class deepCopyJsonValue: rawSchemaDictionary ].
	dict := OrderedDictionary new.
	schemaType = 'any' ifFalse: [
		(nullable and: [ schemaType ~= 'null' ])
			ifTrue: [ dict at: 'type' put: { schemaType. 'null' } ]
			ifFalse: [ dict at: 'type' put: schemaType ] ].
	descriptionText ifNotNil: [ dict at: 'description' put: descriptionText ].
	formatName ifNotNil: [ dict at: 'format' put: formatName ].
	hasConst ifTrue: [ dict at: 'const' put: constValue ].
	enumValues ifNotNil: [ dict at: 'enum' put: enumValues ].
	minimumValue ifNotNil: [ dict at: 'minimum' put: minimumValue ].
	maximumValue ifNotNil: [ dict at: 'maximum' put: maximumValue ].
	exclusiveMinimumValue ifNotNil: [ dict at: 'exclusiveMinimum' put: exclusiveMinimumValue ].
	exclusiveMaximumValue ifNotNil: [ dict at: 'exclusiveMaximum' put: exclusiveMaximumValue ].
	multipleOfValue ifNotNil: [ dict at: 'multipleOf' put: multipleOfValue ].
	minLengthValue ifNotNil: [ dict at: 'minLength' put: minLengthValue ].
	maxLengthValue ifNotNil: [ dict at: 'maxLength' put: maxLengthValue ].
	minItemsValue ifNotNil: [ dict at: 'minItems' put: minItemsValue ].
	maxItemsValue ifNotNil: [ dict at: 'maxItems' put: maxItemsValue ].
	uniqueItems == true ifTrue: [ dict at: 'uniqueItems' put: true ].
	minPropertiesValue ifNotNil: [ dict at: 'minProperties' put: minPropertiesValue ].
	maxPropertiesValue ifNotNil: [ dict at: 'maxProperties' put: maxPropertiesValue ].
	schemaType = 'array' ifTrue: [
		itemsSchema ifNotNil: [
			dict at: 'items' put: itemsSchema asJsonSchemaDictionary ] ].
	schemaType = 'object' ifTrue: [
		propDict := OrderedDictionary new.
		properties keysAndValuesDo: [ :k :subSchema |
			propDict at: k put: subSchema asJsonSchemaDictionary ].
		dict at: 'properties' put: propDict.
		requiredKeys notEmpty ifTrue: [ dict at: 'required' put: requiredKeys asArray ].
		additionalPropertiesSchema
			ifNotNil: [
				dict
					at: 'additionalProperties'
					put: additionalPropertiesSchema asJsonSchemaDictionary ]
			ifNil: [
				additionalProperties ifNotNil: [
					dict at: 'additionalProperties' put: additionalProperties ] ] ].
	^ dict
]

{ #category : 'configuring' }
AISchema >> beNullable [

	rawSchemaDictionary := nil.
	nullable := true
]

{ #category : 'fluent - properties' }
AISchema >> boolean: aName [

	^ self property: aName schema: self class boolean required: true
]

{ #category : 'fluent - properties' }
AISchema >> boolean: aName description: aDescriptionString [

	^ self
		  property: aName
		  schema: (self class boolean: aDescriptionString)
		  required: true
]

{ #category : 'fluent - properties' }
AISchema >> boolean: aName description: aDescriptionString required: reqBoolean [

	^ self
		  property: aName
		  schema: (self class boolean: aDescriptionString)
		  required: reqBoolean
]

{ #category : 'accessing' }
AISchema >> constValue: aValue [

	rawSchemaDictionary := nil.
	hasConst := true.
	constValue := aValue
]

{ #category : 'accessing' }
AISchema >> description [

	^ descriptionText
]

{ #category : 'accessing' }
AISchema >> description: aString [

	rawSchemaDictionary := nil.
	descriptionText := aString
]

{ #category : 'fluent - properties' }
AISchema >> enum: aName values: aCollection [

	^ self property: aName schema: (self class enum: aCollection) required: true
]

{ #category : 'fluent - properties' }
AISchema >> enum: aName values: aCollection description: aDescriptionString [

	^ self
		  property: aName
		  schema: ((self class enum: aCollection)
				   description: aDescriptionString;
				   yourself)
		  required: true
]

{ #category : 'accessing' }
AISchema >> enumValues [

	^ enumValues
]

{ #category : 'accessing' }
AISchema >> enumValues: anArray [

	rawSchemaDictionary := nil.
	enumValues := anArray
]

{ #category : 'accessing' }
AISchema >> exclusiveMaximum: aNumberOrNil [

	rawSchemaDictionary := nil.
	exclusiveMaximumValue := aNumberOrNil
]

{ #category : 'accessing' }
AISchema >> exclusiveMinimum: aNumberOrNil [

	rawSchemaDictionary := nil.
	exclusiveMinimumValue := aNumberOrNil
]

{ #category : 'accessing' }
AISchema >> format [

	^ formatName
]

{ #category : 'accessing' }
AISchema >> format: aFormatStringOrNil [

	rawSchemaDictionary := nil.
	formatName := aFormatStringOrNil
]

{ #category : 'initialization' }
AISchema >> initialize [

	super initialize.
	schemaType := 'object'.
	nullable := false.
	hasConst := false.
	uniqueItems := false.
	properties := OrderedDictionary new.
	requiredKeys := OrderedCollection new.
	additionalProperties := nil.
	additionalPropertiesSchema := nil.
	rawSchemaDictionary := nil
]

{ #category : 'fluent - properties' }
AISchema >> integer: aName [

	^ self property: aName schema: self class integer required: true
]

{ #category : 'fluent - properties' }
AISchema >> integer: aName description: aDescriptionString [

	^ self
		  property: aName
		  schema: (self class integer: aDescriptionString)
		  required: true
]

{ #category : 'fluent - properties' }
AISchema >> integer: aName description: aDescriptionString required: reqBoolean [

	^ self
		  property: aName
		  schema: (self class integer: aDescriptionString)
		  required: reqBoolean
]

{ #category : 'fluent - properties' }
AISchema >> integer: aName required: reqBoolean [

	^ self property: aName schema: self class integer required: reqBoolean
]

{ #category : 'testing' }
AISchema >> isNullable [

	^ nullable == true
]

{ #category : 'accessing' }
AISchema >> itemsSchema [

	^ itemsSchema
]

{ #category : 'accessing' }
AISchema >> itemsSchema: anAISchema [

	rawSchemaDictionary := nil.
	itemsSchema := anAISchema
]

{ #category : 'accessing' }
AISchema >> maxItems: anIntegerOrNil [

	rawSchemaDictionary := nil.
	maxItemsValue := anIntegerOrNil
]

{ #category : 'accessing' }
AISchema >> maxLength: anIntegerOrNil [

	rawSchemaDictionary := nil.
	maxLengthValue := anIntegerOrNil
]

{ #category : 'accessing' }
AISchema >> maxProperties: anIntegerOrNil [

	rawSchemaDictionary := nil.
	maxPropertiesValue := anIntegerOrNil
]

{ #category : 'accessing' }
AISchema >> maximum [

	^ maximumValue
]

{ #category : 'accessing' }
AISchema >> maximum: aNumberOrNil [

	rawSchemaDictionary := nil.
	maximumValue := aNumberOrNil
]

{ #category : 'accessing' }
AISchema >> minItems: anIntegerOrNil [

	rawSchemaDictionary := nil.
	minItemsValue := anIntegerOrNil
]

{ #category : 'accessing' }
AISchema >> minLength: anIntegerOrNil [

	rawSchemaDictionary := nil.
	minLengthValue := anIntegerOrNil
]

{ #category : 'accessing' }
AISchema >> minProperties: anIntegerOrNil [

	rawSchemaDictionary := nil.
	minPropertiesValue := anIntegerOrNil
]

{ #category : 'accessing' }
AISchema >> minimum [

	^ minimumValue
]

{ #category : 'accessing' }
AISchema >> minimum: aNumberOrNil [

	rawSchemaDictionary := nil.
	minimumValue := aNumberOrNil
]

{ #category : 'accessing' }
AISchema >> multipleOf: aNumberOrNil [

	rawSchemaDictionary := nil.
	multipleOfValue := aNumberOrNil
]

{ #category : 'fluent - properties' }
AISchema >> number: aName [

	^ self property: aName schema: self class number required: true
]

{ #category : 'fluent - properties' }
AISchema >> number: aName description: aDescriptionString [

	^ self
		  property: aName
		  schema: (self class number: aDescriptionString)
		  required: true
]

{ #category : 'fluent - properties' }
AISchema >> number: aName description: aDescriptionString required: reqBoolean [

	^ self
		  property: aName
		  schema: (self class number: aDescriptionString)
		  required: reqBoolean
]

{ #category : 'fluent - properties' }
AISchema >> object: aName build: aBlock [

	^ self property: aName schema: (self class object: aBlock) required: true
]

{ #category : 'fluent - properties' }
AISchema >> object: aName required: reqBoolean build: aBlock [

	^ self property: aName schema: (self class object: aBlock) required: reqBoolean
]

{ #category : 'accessing' }
AISchema >> properties [

	^ properties
]

{ #category : 'fluent - properties' }
AISchema >> property: aName schema: aSubSchema required: reqBoolean [

	| key |
	rawSchemaDictionary := nil.
	key := aName asString.
	key isEmpty ifTrue: [
		AIValidationError signal: 'AISchema property name must not be empty.' ].
	properties at: key put: aSubSchema.
	(reqBoolean and: [ (requiredKeys includes: key) not ]) ifTrue: [
		requiredKeys add: key ]
]

{ #category : 'accessing' }
AISchema >> rawSchemaDictionary: aDictionaryOrNil [

	rawSchemaDictionary := aDictionaryOrNil
]

{ #category : 'accessing' }
AISchema >> requiredKeys [

	^ requiredKeys asArray
]

{ #category : 'accessing' }
AISchema >> schemaType [

	^ schemaType
]

{ #category : 'accessing' }
AISchema >> schemaType: aTypeString [

	rawSchemaDictionary := nil.
	schemaType := aTypeString asString asLowercase
]

{ #category : 'fluent - properties' }
AISchema >> string: aName [

	^ self property: aName schema: self class string required: true
]

{ #category : 'fluent - properties' }
AISchema >> string: aName description: aDescriptionString [

	^ self
		  property: aName
		  schema: (self class string: aDescriptionString)
		  required: true
]

{ #category : 'fluent - properties' }
AISchema >> string: aName description: aDescriptionString required: reqBoolean [

	^ self
		  property: aName
		  schema: (self class string: aDescriptionString)
		  required: reqBoolean
]

{ #category : 'fluent - properties' }
AISchema >> string: aName required: reqBoolean [

	^ self property: aName schema: self class string required: reqBoolean
]

{ #category : 'accessing' }
AISchema >> uniqueItems: aBoolean [

	rawSchemaDictionary := nil.
	uniqueItems := aBoolean == true
]

{ #category : 'validation' }
AISchema >> validateAndNormalize: aDecodedValue [

	^ self validateAndNormalize: aDecodedValue atPath: '$'
]

{ #category : 'validation' }
AISchema >> validateAndNormalize: aValue atPath: pathString [

	| ordered extraKeys |
	aValue isNil ifTrue: [
		(nullable or: [ schemaType = 'null' or: [ schemaType = 'any' ] ]) ifTrue: [
			self validateConstAndEnumFor: nil atPath: pathString.
			^ nil ].
		AIResponseFormatError signal: 'Unexpected null at ' , pathString , '.' ].
	schemaType = 'null' ifTrue: [
		AIResponseFormatError signal: 'Expected null at ' , pathString , '.' ].
	schemaType = 'any' ifTrue: [
		self validateConstAndEnumFor: aValue atPath: pathString.
		^ aValue ].
	schemaType = 'string' ifTrue: [
		aValue isString ifFalse: [
			AIResponseFormatError signal:
				'Expected String at ' , pathString , ', got ' , aValue class name , '.' ].
		(minLengthValue notNil and: [ aValue size < minLengthValue ]) ifTrue: [
			AIResponseFormatError signal:
				'String length at ' , pathString , ' is below minLength ' , minLengthValue printString , '.' ].
		(maxLengthValue notNil and: [ aValue size > maxLengthValue ]) ifTrue: [
			AIResponseFormatError signal:
				'String length at ' , pathString , ' exceeds maxLength ' , maxLengthValue printString , '.' ].
		self validateConstAndEnumFor: aValue atPath: pathString.
		^ aValue ].
	schemaType = 'integer' ifTrue: [
		| intVal |
		(aValue isNumber and: [
			 aValue isNaN not and: [ aValue isInfinite not and: [ aValue fractionPart = 0 ] ] ])
			ifFalse: [
				AIResponseFormatError signal:
					'Expected Integer at ' , pathString , ', got ' , aValue printString , '.' ].
		intVal := aValue asInteger.
		self validateNumericBoundsFor: intVal atPath: pathString.
		self validateConstAndEnumFor: intVal atPath: pathString.
		^ intVal ].
	schemaType = 'number' ifTrue: [
		(aValue isNumber and: [ aValue isNaN not and: [ aValue isInfinite not ] ]) ifFalse: [
			AIResponseFormatError signal:
				'Expected finite Number at ' , pathString , ', got ' , aValue printString , '.' ].
		self validateNumericBoundsFor: aValue atPath: pathString.
		self validateConstAndEnumFor: aValue atPath: pathString.
		^ aValue asFloat ].
	schemaType = 'boolean' ifTrue: [
		(aValue == true or: [ aValue == false ]) ifFalse: [
			AIResponseFormatError signal:
				'Expected Boolean at ' , pathString , ', got ' , aValue class name , '.' ].
		self validateConstAndEnumFor: aValue atPath: pathString.
		^ aValue ].
	schemaType = 'array' ifTrue: [
		| arr |
		(aValue isCollection and: [ aValue isDictionary not and: [ aValue isString not ] ])
			ifFalse: [
				AIResponseFormatError signal:
					'Expected Array at ' , pathString , ', got ' , aValue class name , '.' ].
		arr := aValue asArray.
		(minItemsValue notNil and: [ arr size < minItemsValue ]) ifTrue: [
			AIResponseFormatError signal:
				'Array size at ' , pathString , ' is below minItems ' , minItemsValue printString , '.' ].
		(maxItemsValue notNil and: [ arr size > maxItemsValue ]) ifTrue: [
			AIResponseFormatError signal:
				'Array size at ' , pathString , ' exceeds maxItems ' , maxItemsValue printString , '.' ].
		(uniqueItems == true and: [ arr asSet size ~= arr size ]) ifTrue: [
			AIResponseFormatError signal:
				'Array items at ' , pathString , ' violate uniqueItems constraint.' ].
		self validateConstAndEnumFor: arr atPath: pathString.
		^ arr withIndexCollect: [ :elem :idx |
			  itemsSchema
				  ifNil: [ elem ]
				  ifNotNil: [
					  itemsSchema
						  validateAndNormalize: elem
						  atPath: pathString , '[' , idx printString , ']' ] ] ].
	schemaType = 'object' ifTrue: [
		aValue isDictionary ifFalse: [
			AIResponseFormatError signal:
				'Expected JSON object at ' , pathString , ', got ' , aValue class name , '.' ].
		(minPropertiesValue notNil and: [ aValue size < minPropertiesValue ]) ifTrue: [
			AIResponseFormatError signal:
				'Object at ' , pathString , ' has fewer than minProperties ' , minPropertiesValue printString , '.' ].
		(maxPropertiesValue notNil and: [ aValue size > maxPropertiesValue ]) ifTrue: [
			AIResponseFormatError signal:
				'Object at ' , pathString , ' exceeds maxProperties ' , maxPropertiesValue printString , '.' ].
		requiredKeys do: [ :reqKey |
			(aValue includesKey: reqKey) ifFalse: [
				AIResponseFormatError signal:
					'Missing required property ''' , reqKey , ''' at ' , pathString , '.' ] ].
		ordered := OrderedDictionary new.
		properties keysAndValuesDo: [ :propKey :subSchema |
			(aValue includesKey: propKey) ifTrue: [
				| rawPropVal |
				rawPropVal := aValue at: propKey.
				(rawPropVal isNil and: [
					 (requiredKeys includes: propKey) not and: [ subSchema isNullable not ] ])
					ifFalse: [
						ordered
							at: propKey
							put: (subSchema
									 validateAndNormalize: rawPropVal
									 atPath: pathString , '.' , propKey) ] ] ].
		extraKeys := (aValue keys collect: #asString) reject: [ :k |
			             properties includesKey: k ].
		extraKeys asArray sorted do: [ :extraKey |
			| rawExtra |
			additionalProperties == false ifTrue: [
				AIResponseFormatError signal:
					'Unexpected property ''' , extraKey , ''' at ' , pathString , '.' ].
			rawExtra := aValue at: extraKey.
			ordered
				at: extraKey
				put: (additionalPropertiesSchema
						 ifNil: [ rawExtra ]
						 ifNotNil: [ :addSchema |
							 addSchema
								 validateAndNormalize: rawExtra
								 atPath: pathString , '.' , extraKey ]) ].
		self validateConstAndEnumFor: ordered atPath: pathString.
		^ ordered ].
	^ aValue
]

{ #category : 'private' }
AISchema >> validateConstAndEnumFor: aValue atPath: pathString [

	(hasConst and: [ constValue ~= aValue ]) ifTrue: [
		AIResponseFormatError signal:
			'Value ' , aValue printString , ' at ' , pathString
			, ' does not match const ' , constValue printString , '.' ].
	enumValues ifNil: [ ^ self ].
	(enumValues anySatisfy: [ :allowed | allowed = aValue ]) ifFalse: [
		AIResponseFormatError signal:
			'Value ' , aValue printString , ' at ' , pathString
			, ' is not in allowed enum ' , enumValues printString , '.' ]
]

{ #category : 'private' }
AISchema >> validateNumericBoundsFor: aNumber atPath: pathString [

	(minimumValue notNil and: [ aNumber < minimumValue ]) ifTrue: [
		AIResponseFormatError signal:
			'Value ' , aNumber printString , ' at ' , pathString
			, ' is below minimum ' , minimumValue printString , '.' ].
	(maximumValue notNil and: [ aNumber > maximumValue ]) ifTrue: [
		AIResponseFormatError signal:
			'Value ' , aNumber printString , ' at ' , pathString
			, ' exceeds maximum ' , maximumValue printString , '.' ].
	(exclusiveMinimumValue notNil and: [ aNumber <= exclusiveMinimumValue ]) ifTrue: [
		AIResponseFormatError signal:
			'Value ' , aNumber printString , ' at ' , pathString
			, ' is not greater than exclusiveMinimum ' , exclusiveMinimumValue printString , '.' ].
	(exclusiveMaximumValue notNil and: [ aNumber >= exclusiveMaximumValue ]) ifTrue: [
		AIResponseFormatError signal:
			'Value ' , aNumber printString , ' at ' , pathString
			, ' is not less than exclusiveMaximum ' , exclusiveMaximumValue printString , '.' ].
	multipleOfValue ifNotNil: [
		| quotient |
		quotient := aNumber / multipleOfValue.
		quotient fractionPart abs > 1.0e-9 ifTrue: [
			AIResponseFormatError signal:
				'Value ' , aNumber printString , ' at ' , pathString
				, ' is not a multipleOf ' , multipleOfValue printString , '.' ] ]
]
