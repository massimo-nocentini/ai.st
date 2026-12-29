"
I represent a stored document/object embedding entry inside an `AIEmbeddingStore`, pairing a unique string `key`, source `text`, L2-normalized `Float32Array` `vector`, `contentHash` (32-byte SHA-256 of UTF-8 `text`), optional `metadata` dictionary, and optional live in-image `object` reference.
"
Class {
	#name : 'AIEmbeddingEntry',
	#superclass : 'Object',
	#instVars : [
		'key',
		'text',
		'vector',
		'contentHash',
		'metadata',
		'model',
		'object'
	],
	#category : 'AI-Embeddings-Model',
	#package : 'AI-Embeddings',
	#tag : 'Model'
}

{ #category : 'hashing' }
AIEmbeddingEntry class >> contentHashForModel: aModelString dimension: aDimOrNil taskType: aTaskTypeOrNil title: aTitleOrNil text: aTextString [

	| canonical |
	canonical := String streamContents: [ :s |
		             s
			             nextPutAll: 'fmt=v2';
			             lf;
			             nextPutAll: (aModelString ifNil: [ '' ]) asString;
			             lf;
			             nextPutAll: (aDimOrNil ifNil: [ '' ] ifNotNil: #printString);
			             lf;
			             nextPutAll: (aTaskTypeOrNil ifNil: [ '' ]) asString;
			             lf;
			             nextPutAll: (aTitleOrNil ifNil: [ '' ]) asString;
			             lf;
			             nextPutAll: (aTextString ifNil: [ '' ]) asString ].
	^ SHA256 hashMessage: canonical utf8Encoded
]

{ #category : 'hashing' }
AIEmbeddingEntry class >> sha256ForText: aString [

	^ SHA256 hashMessage: aString asString utf8Encoded
]

{ #category : 'accessing' }
AIEmbeddingEntry >> contentHash [

	^ contentHash ifNil: [ contentHash := self class sha256ForText: (text ifNil: [ '' ]) ]
]

{ #category : 'accessing' }
AIEmbeddingEntry >> contentHash: aByteArray [

	contentHash := aByteArray
]

{ #category : 'accessing' }
AIEmbeddingEntry >> dimension [

	^ vector ifNil: [ 0 ] ifNotNil: [ vector size ]
]

{ #category : 'accessing' }
AIEmbeddingEntry >> key [

	^ key
]

{ #category : 'accessing' }
AIEmbeddingEntry >> key: aString [

	key := aString asString
]

{ #category : 'accessing' }
AIEmbeddingEntry >> metadata [

	^ metadata ifNil: [ metadata := OrderedDictionary new ]
]

{ #category : 'accessing' }
AIEmbeddingEntry >> metadata: aDictionary [

	metadata := aDictionary
		            ifNil: [ OrderedDictionary new ]
		            ifNotNil: [ aDictionary copy ]
]

{ #category : 'accessing' }
AIEmbeddingEntry >> model [

	^ model
]

{ #category : 'accessing' }
AIEmbeddingEntry >> model: aModelString [

	model := aModelString
]

{ #category : 'accessing' }
AIEmbeddingEntry >> object [

	^ object
]

{ #category : 'accessing' }
AIEmbeddingEntry >> object: anObject [

	object := anObject
]

{ #category : 'printing' }
AIEmbeddingEntry >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		print: key;
		nextPutAll: ' dim=';
		print: self dimension;
		nextPut: $)
]

{ #category : 'accessing' }
AIEmbeddingEntry >> text [

	^ text
]

{ #category : 'accessing' }
AIEmbeddingEntry >> text: aString [

	text := aString asString
]

{ #category : 'accessing' }
AIEmbeddingEntry >> vector [

	^ vector
]

{ #category : 'accessing' }
AIEmbeddingEntry >> vector: aFloat32Array [

	vector := aFloat32Array
]
