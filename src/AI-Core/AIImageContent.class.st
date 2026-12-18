"
I represent an image content block (`type = ""image""`) with optional resolution (`low`, `medium`, `high`, or `ultra_high`).
"
Class {
	#name : 'AIImageContent',
	#superclass : 'AIMediaContent',
	#category : 'AI-Core-Content',
	#package : 'AI-Core',
	#tag : 'Content'
}

{ #category : 'instance creation' }
AIImageContent class >> fromFileReference: aFileReference [

	| ext mime |
	ext := aFileReference extension asLowercase.
	mime := self mimeTypeForExtension: ext.
	mime ifNil: [
		AIValidationError signal: 'Unsupported image file extension: .' , ext ].
	^ self bytes: aFileReference binaryContents mimeType: mime
]

{ #category : 'instance creation' }
AIImageContent class >> jpegBytes: aByteArray [

	^ self bytes: aByteArray mimeType: 'image/jpeg'
]

{ #category : 'accessing' }
AIImageContent class >> mimeTypeForExtension: anExtensionString [

	| map |
	map := Dictionary newFrom: {
		       'png' -> 'image/png'.
		       'jpg' -> 'image/jpeg'.
		       'jpeg' -> 'image/jpeg'.
		       'webp' -> 'image/webp'.
		       'heic' -> 'image/heic'.
		       'heif' -> 'image/heif'.
		       'gif' -> 'image/gif'.
		       'bmp' -> 'image/bmp'.
		       'tif' -> 'image/tiff'.
		       'tiff' -> 'image/tiff' }.
	^ map at: anExtensionString asLowercase ifAbsent: [ nil ]
]

{ #category : 'instance creation' }
AIImageContent class >> pngBytes: aByteArray [

	^ self bytes: aByteArray mimeType: 'image/png'
]

{ #category : 'accessing' }
AIImageContent class >> supportedMimeTypes [

	^ #( 'image/png' 'image/jpeg' 'image/webp' 'image/heic' 'image/heif' 'image/gif' 'image/bmp' 'image/tiff' )
]

{ #category : 'accessing' }
AIImageContent class >> supportedResolutions [

	^ #( 'low' 'medium' 'high' 'ultra_high' )
]

{ #category : 'accessing' }
AIImageContent >> typeName [

	^ 'image'
]
