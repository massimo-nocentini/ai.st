"
I declare a callable function/tool exposed to Gemini (`name`, Gemini-safe `wireName`, `description`, `rawParametersJsonSchema`, `handlerBlock`, and security annotations).

Security & Schema Invariants:
- **Fail-closed default**: `isReadOnly` defaults to `false`, so every tool requires explicit user approval unless explicitly marked `beReadOnly` (and not `isPrivacySensitive`). Screenshot tools (`*screenshot` or `privacySensitiveHint == true`) always require approval (`requiresApproval == true`).
- **Raw JSON Schema pass-through**: when configured with a raw JSON Schema `Dictionary` (such as an MCP `inputSchema` using `anyOf`, `$defs`, `pattern`, or union types), I store a sanitized deep copy directly without passing through `AISchema` validation.
"
Class {
	#name : 'AIToolDeclaration',
	#superclass : 'Object',
	#instVars : [
		'name',
		'wireName',
		'description',
		'rawParametersJsonSchema',
		'handlerBlock',
		'isReadOnly',
		'isDestructive',
		'isPrivacySensitive',
		'annotations',
		'sourceName'
	],
	#category : 'AI-Gemini-Chat-Tools',
	#package : 'AI-Gemini-Chat',
	#tag : 'Tools'
}

{ #category : 'defaults' }
AIToolDeclaration class >> defaultObjectSchema [

	^ OrderedDictionary new
		  at: 'type' put: 'object';
		  at: 'properties' put: OrderedDictionary new;
		  yourself
]

{ #category : 'testing' }
AIToolDeclaration class >> isScreenshotToolName: aNameString [

	aNameString ifNil: [ ^ false ].
	^ aNameString asString asLowercase endsWith: 'screenshot'
]

{ #category : 'instance creation' }
AIToolDeclaration class >> named: aName description: aDescription schema: aSchemaOrDictOrNil handler: aBlock [

	^ self new
		  name: aName;
		  description: aDescription;
		  schema: aSchemaOrDictOrNil;
		  handlerBlock: aBlock;
		  yourself
]

{ #category : 'accessing' }
AIToolDeclaration >> annotations [

	^ annotations
]

{ #category : 'accessing' }
AIToolDeclaration >> annotations: aDictionaryOrNil [

	annotations := aDictionaryOrNil
		               ifNil: [ OrderedDictionary new ]
		               ifNotNil: [ :d | AIJsonValueSanitizer sanitizeForJsonEncoding: d ].
	((annotations at: 'privacySensitiveHint' ifAbsent: [ false ]) == true or: [
		 (annotations at: 'privacySensitive' ifAbsent: [ false ]) == true ]) ifTrue: [
		isPrivacySensitive := true ].
	(annotations at: 'destructiveHint' ifAbsent: [ false ]) == true ifTrue: [
		isDestructive := true.
		isReadOnly := false ]
]

{ #category : 'configuring' }
AIToolDeclaration >> applyAnnotations: aDictionaryOrNil trustReadOnly: trustBoolean [

	self annotations: aDictionaryOrNil.
	(self class isScreenshotToolName: name) ifTrue: [
		isPrivacySensitive := true ].
	trustBoolean == true ifFalse: [
		isReadOnly := false.
		^ self ].
	(isDestructive not and: [
		 isPrivacySensitive not and: [
			 (annotations at: 'readOnlyHint' ifAbsent: [ false ]) == true ] ])
		ifTrue: [ isReadOnly := true ]
		ifFalse: [ isReadOnly := false ]
]

{ #category : 'converting' }
AIToolDeclaration >> asGeminiFunctionDeclaration [

	^ OrderedDictionary new
		  at: 'name' put: (wireName ifNil: [ name ]);
		  at: 'description' put: (description ifNil: [ '' ]);
		  at: 'parametersJsonSchema'
		  put: (AIJsonValueSanitizer sanitizeForJsonEncoding: self parametersJsonSchema);
		  yourself
]

{ #category : 'configuring' }
AIToolDeclaration >> beDestructive [

	isDestructive := true.
	isReadOnly := false
]

{ #category : 'configuring' }
AIToolDeclaration >> beMutating [

	isReadOnly := false
]

{ #category : 'configuring' }
AIToolDeclaration >> bePrivacySensitive [

	isPrivacySensitive := true
]

{ #category : 'configuring' }
AIToolDeclaration >> beReadOnly [

	isReadOnly := true
]

{ #category : 'accessing' }
AIToolDeclaration >> description [

	^ description
]

{ #category : 'accessing' }
AIToolDeclaration >> description: aString [

	description := aString ifNil: [ '' ] ifNotNil: [ :s | s asString ]
]

{ #category : 'accessing' }
AIToolDeclaration >> handlerBlock [

	^ handlerBlock
]

{ #category : 'accessing' }
AIToolDeclaration >> handlerBlock: aBlock [

	handlerBlock := aBlock
]

{ #category : 'initialization' }
AIToolDeclaration >> initialize [

	super initialize.
	description := ''.
	rawParametersJsonSchema := nil.
	isReadOnly := false.
	isDestructive := false.
	isPrivacySensitive := false.
	annotations := OrderedDictionary new.
	sourceName := 'local'
]

{ #category : 'testing' }
AIToolDeclaration >> isDestructive [

	^ isDestructive == true
]

{ #category : 'accessing' }
AIToolDeclaration >> isDestructive: aBoolean [

	isDestructive := aBoolean == true.
	isDestructive ifTrue: [ isReadOnly := false ]
]

{ #category : 'testing' }
AIToolDeclaration >> isPrivacySensitive [

	^ isPrivacySensitive == true or: [ self class isScreenshotToolName: name ]
]

{ #category : 'accessing' }
AIToolDeclaration >> isPrivacySensitive: aBoolean [

	isPrivacySensitive := aBoolean == true
]

{ #category : 'testing' }
AIToolDeclaration >> isReadOnly [

	^ isReadOnly == true and: [ self isPrivacySensitive not ]
]

{ #category : 'accessing' }
AIToolDeclaration >> isReadOnly: aBoolean [

	isReadOnly := aBoolean == true
]

{ #category : 'accessing' }
AIToolDeclaration >> name [

	^ name
]

{ #category : 'accessing' }
AIToolDeclaration >> name: aNameString [

	(aNameString isNil or: [ aNameString asString trimBoth isEmpty ]) ifTrue: [
		AIValidationError signal: 'AIToolDeclaration name must not be empty.' ].
	name := AIJsonValueSanitizer plainStringFrom: aNameString asString trimBoth.
	(self class isScreenshotToolName: name) ifTrue: [
		isPrivacySensitive := true ]
]

{ #category : 'accessing' }
AIToolDeclaration >> parametersJsonSchema [

	^ rawParametersJsonSchema
		  ifNil: [ self class defaultObjectSchema ]
		  ifNotNil: [ :s | AIJsonValueSanitizer sanitizeForJsonEncoding: s ]
]

{ #category : 'printing' }
AIToolDeclaration >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		print: name;
		nextPutAll: ' wire=';
		print: (wireName ifNil: [ name ]);
		nextPutAll: (self requiresApproval
				 ifTrue: [ ' approvalRequired' ]
				 ifFalse: [ ' readOnly' ]);
		nextPut: $)
]

{ #category : 'accessing' }
AIToolDeclaration >> rawParametersJsonSchema [

	^ rawParametersJsonSchema
]

{ #category : 'accessing' }
AIToolDeclaration >> rawWireCandidateIfAny [

	^ wireName
]

{ #category : 'accessing' }
AIToolDeclaration >> rawParametersJsonSchema: aDictionaryOrNil [

	rawParametersJsonSchema := aDictionaryOrNil ifNotNil: [ :d |
		                           d isDictionary ifFalse: [
			                           AIValidationError signal:
				                           'rawParametersJsonSchema must be a Dictionary or nil.' ].
		                           AIJsonValueSanitizer sanitizeForJsonEncoding: d ]
]

{ #category : 'testing' }
AIToolDeclaration >> requiresApproval [

	^ self isReadOnly not
]

{ #category : 'configuring' }
AIToolDeclaration >> schema: anAISchemaOrDictionaryOrNil [

	anAISchemaOrDictionaryOrNil ifNil: [
		rawParametersJsonSchema := nil.
		^ self ].
	(anAISchemaOrDictionaryOrNil isKindOf: AISchema) ifTrue: [
		rawParametersJsonSchema := AIJsonValueSanitizer sanitizeForJsonEncoding:
			                           anAISchemaOrDictionaryOrNil asJsonSchemaDictionary.
		^ self ].
	anAISchemaOrDictionaryOrNil isDictionary ifTrue: [
		rawParametersJsonSchema := AIJsonValueSanitizer sanitizeForJsonEncoding:
			                           anAISchemaOrDictionaryOrNil.
		^ self ].
	AIValidationError signal:
		'Tool schema must be an AISchema, a raw JSON Schema Dictionary, or nil.'
]

{ #category : 'accessing' }
AIToolDeclaration >> sourceName [

	^ sourceName
]

{ #category : 'accessing' }
AIToolDeclaration >> sourceName: aString [

	sourceName := aString ifNil: [ 'local' ] ifNotNil: [ :s | s asString ]
]

{ #category : 'accessing' }
AIToolDeclaration >> wireName [

	^ wireName ifNil: [ name ]
]

{ #category : 'accessing' }
AIToolDeclaration >> wireName: aWireNameString [

	wireName := aWireNameString ifNotNil: [ :s |
		            AIJsonValueSanitizer plainStringFrom: s ]
]
