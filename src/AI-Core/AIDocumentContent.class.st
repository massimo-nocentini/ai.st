"
I represent a PDF document content block (`type = ""document""`, `mime_type = ""application/pdf""`) with optional resolution (`low`, `medium`, or `high`) and optional `processing` options (e.g., `page_options` with `content_layers`).
"
Class {
	#name : 'AIDocumentContent',
	#superclass : 'AIMediaContent',
	#instVars : [
		'processing'
	],
	#category : 'AI-Core-Content',
	#package : 'AI-Core',
	#tag : 'Content'
}

{ #category : 'instance creation' }
AIDocumentContent class >> fromFileReference: aFileReference [

	| ext |
	ext := aFileReference extension asLowercase.
	ext = 'pdf' ifFalse: [
		AIValidationError signal: 'AIDocumentContent only supports PDF documents (.pdf).' ].
	^ self pdfBytes: aFileReference binaryContents
]

{ #category : 'instance creation' }
AIDocumentContent class >> pdfBase64: aBase64String [

	^ self base64: aBase64String mimeType: 'application/pdf'
]

{ #category : 'instance creation' }
AIDocumentContent class >> pdfBytes: aByteArray [

	^ self bytes: aByteArray mimeType: 'application/pdf'
]

{ #category : 'instance creation' }
AIDocumentContent class >> pdfFile: aFileReference [

	^ self fromFileReference: aFileReference
]

{ #category : 'instance creation' }
AIDocumentContent class >> pdfUri: aUriString [

	^ self uri: aUriString mimeType: 'application/pdf'
]

{ #category : 'constants' }
AIDocumentContent class >> maxInlineBytes [
	"Decisions API inline PDF limit: 50 MB."

	^ 50 * 1024 * 1024
]

{ #category : 'accessing' }
AIDocumentContent class >> supportedMimeTypes [

	^ #( 'application/pdf' )
]

{ #category : 'accessing' }
AIDocumentContent class >> supportedResolutions [

	^ #( 'low' 'medium' 'high' )
]

{ #category : 'converting' }
AIDocumentContent >> asJsonDictionary [

	| dict |
	dict := super asJsonDictionary.
	(processing notNil and: [ processing notEmpty ]) ifTrue: [
		dict at: 'processing' put: processing ].
	^ dict
]

{ #category : 'configuring' }
AIDocumentContent >> contentLayers: aCollectionOfLayerNames [
	"Select document content layers such as #('page_image') or #('page_text') via processing.page_options.content_layers."

	| pageOptions |
	processing ifNil: [ processing := OrderedDictionary new ].
	pageOptions := processing
		               at: 'page_options'
		               ifAbsentPut: [ OrderedDictionary new ].
	pageOptions
		at: 'content_layers'
		put: (aCollectionOfLayerNames collect: [ :each | each asString ]) asArray
]

{ #category : 'accessing' }
AIDocumentContent >> processing [

	^ processing
]

{ #category : 'accessing' }
AIDocumentContent >> processing: aDictionary [

	processing := aDictionary
]

{ #category : 'accessing' }
AIDocumentContent >> typeName [

	^ 'document'
]
