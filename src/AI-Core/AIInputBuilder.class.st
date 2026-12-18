"
I am a fluent builder for composing mixed multimodal inputs (text, JSON-encoded structured data, images, audio, video, and PDF documents).
Because the Decisions API concatenates adjacent text blocks without inserting a separator, use `line:` or `jsonLine:` to append a trailing newline cleanly.
"
Class {
	#name : 'AIInputBuilder',
	#superclass : 'Object',
	#instVars : [
		'blocks',
		'jsonCodec'
	],
	#category : 'AI-Core-Content',
	#package : 'AI-Core',
	#tag : 'Content'
}

{ #category : 'instance creation' }
AIInputBuilder class >> build: aBlock [

	| builder |
	builder := self new.
	aBlock value: builder.
	^ builder
]

{ #category : 'adding' }
AIInputBuilder >> addBlock: anAIContentBlock [

	blocks add: anAIContentBlock
]

{ #category : 'adding' }
AIInputBuilder >> addBlocks: aCollectionOfBlocks [

	blocks addAll: aCollectionOfBlocks
]

{ #category : 'converting' }
AIInputBuilder >> asAIContentBlocks [

	^ blocks asArray
]

{ #category : 'adding' }
AIInputBuilder >> audioBytes: aByteArray mimeType: aMimeType [

	self addBlock: (AIAudioContent bytes: aByteArray mimeType: aMimeType)
]

{ #category : 'adding' }
AIInputBuilder >> audioFile: aFileReference [

	self addBlock: (AIAudioContent fromFileReference: aFileReference)
]

{ #category : 'adding' }
AIInputBuilder >> audioUri: aUriString mimeType: aMimeType [

	self addBlock: (AIAudioContent uri: aUriString mimeType: aMimeType)
]

{ #category : 'accessing' }
AIInputBuilder >> blocks [

	^ blocks
]

{ #category : 'adding' }
AIInputBuilder >> imageBytes: aByteArray mimeType: aMimeType [

	self imageBytes: aByteArray mimeType: aMimeType resolution: nil
]

{ #category : 'adding' }
AIInputBuilder >> imageBytes: aByteArray mimeType: aMimeType resolution: aResolution [

	| block |
	block := AIImageContent bytes: aByteArray mimeType: aMimeType.
	aResolution ifNotNil: [ block resolution: aResolution ].
	self addBlock: block
]

{ #category : 'adding' }
AIInputBuilder >> imageFile: aFileReference [

	self imageFile: aFileReference resolution: nil
]

{ #category : 'adding' }
AIInputBuilder >> imageFile: aFileReference resolution: aResolution [

	| block |
	block := AIImageContent fromFileReference: aFileReference.
	aResolution ifNotNil: [ block resolution: aResolution ].
	self addBlock: block
]

{ #category : 'adding' }
AIInputBuilder >> imageUri: aUriString mimeType: aMimeType [

	self imageUri: aUriString mimeType: aMimeType resolution: nil
]

{ #category : 'adding' }
AIInputBuilder >> imageUri: aUriString mimeType: aMimeType resolution: aResolution [

	| block |
	block := AIImageContent uri: aUriString mimeType: aMimeType.
	aResolution ifNotNil: [ block resolution: aResolution ].
	self addBlock: block
]

{ #category : 'initialization' }
AIInputBuilder >> initialize [

	super initialize.
	blocks := OrderedCollection new.
	jsonCodec := AIJsonCodec default
]

{ #category : 'testing' }
AIInputBuilder >> isEmpty [

	^ blocks isEmpty
]

{ #category : 'adding' }
AIInputBuilder >> json: anObject [

	self addBlock: (AITextContent json: anObject codec: jsonCodec)
]

{ #category : 'accessing' }
AIInputBuilder >> jsonCodec [

	^ jsonCodec
]

{ #category : 'accessing' }
AIInputBuilder >> jsonCodec: anAIJsonCodec [

	jsonCodec := anAIJsonCodec
]

{ #category : 'adding' }
AIInputBuilder >> jsonLine: anObject [

	self text: (jsonCodec encode: anObject) , String lf
]

{ #category : 'adding' }
AIInputBuilder >> line: aString [

	self text: aString , String lf
]

{ #category : 'adding' }
AIInputBuilder >> pdfBytes: aByteArray [

	self pdfBytes: aByteArray resolution: nil
]

{ #category : 'adding' }
AIInputBuilder >> pdfBytes: aByteArray resolution: aResolution [

	| block |
	block := AIDocumentContent pdfBytes: aByteArray.
	aResolution ifNotNil: [ block resolution: aResolution ].
	self addBlock: block
]

{ #category : 'adding' }
AIInputBuilder >> pdfFile: aFileReference [

	self pdfFile: aFileReference resolution: nil
]

{ #category : 'adding' }
AIInputBuilder >> pdfFile: aFileReference resolution: aResolution [

	| block |
	block := AIDocumentContent fromFileReference: aFileReference.
	aResolution ifNotNil: [ block resolution: aResolution ].
	self addBlock: block
]

{ #category : 'adding' }
AIInputBuilder >> pdfUri: aUriString [

	self pdfUri: aUriString resolution: nil
]

{ #category : 'adding' }
AIInputBuilder >> pdfUri: aUriString resolution: aResolution [

	| block |
	block := AIDocumentContent pdfUri: aUriString.
	aResolution ifNotNil: [ block resolution: aResolution ].
	self addBlock: block
]

{ #category : 'accessing' }
AIInputBuilder >> size [

	^ blocks size
]

{ #category : 'adding' }
AIInputBuilder >> text: aString [

	self addBlock: (AITextContent text: aString)
]

{ #category : 'adding' }
AIInputBuilder >> videoUri: aUriString mimeType: aMimeType [

	self videoUri: aUriString mimeType: aMimeType resolution: nil
]

{ #category : 'adding' }
AIInputBuilder >> videoUri: aUriString mimeType: aMimeType resolution: aResolution [

	| block |
	block := AIVideoContent uri: aUriString mimeType: aMimeType.
	aResolution ifNotNil: [ block resolution: aResolution ].
	self addBlock: block
]

{ #category : 'adding' }
AIInputBuilder >> youtubeUrl: aUrlString [

	self youtubeUrl: aUrlString resolution: nil
]

{ #category : 'adding' }
AIInputBuilder >> youtubeUrl: aUrlString resolution: aResolution [

	| block |
	block := AIVideoContent youtubeUrl: aUrlString.
	aResolution ifNotNil: [ block resolution: aResolution ].
	self addBlock: block
]
