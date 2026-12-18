"
I represent a video content block (`type = ""video""`) with optional resolution (`low`, `medium`, or `high`; `ultra_high` is rejected).
"
Class {
	#name : 'AIVideoContent',
	#superclass : 'AIMediaContent',
	#category : 'AI-Core-Content',
	#package : 'AI-Core',
	#tag : 'Content'
}

{ #category : 'instance creation' }
AIVideoContent class >> fromFileReference: aFileReference [

	| ext mime |
	ext := aFileReference extension asLowercase.
	mime := self mimeTypeForExtension: ext.
	mime ifNil: [
		AIValidationError signal: 'Unsupported video file extension: .' , ext ].
	^ self bytes: aFileReference binaryContents mimeType: mime
]

{ #category : 'accessing' }
AIVideoContent class >> mimeTypeForExtension: anExtensionString [

	| map |
	map := Dictionary newFrom: {
		       'mp4' -> 'video/mp4'.
		       'mpeg' -> 'video/mpeg'.
		       'mpg' -> 'video/mpeg'.
		       'mov' -> 'video/mov'.
		       'avi' -> 'video/avi'.
		       'webm' -> 'video/webm'.
		       'wmv' -> 'video/wmv'.
		       'flv' -> 'video/x-flv'.
		       '3gp' -> 'video/3gpp' }.
	^ map at: anExtensionString asLowercase ifAbsent: [ nil ]
]

{ #category : 'accessing' }
AIVideoContent class >> supportedMimeTypes [

	^ #( 'video/mp4' 'video/mpeg' 'video/mov' 'video/avi' 'video/webm' 'video/wmv' 'video/x-flv' 'video/3gpp' )
]

{ #category : 'accessing' }
AIVideoContent class >> supportedResolutions [

	^ #( 'low' 'medium' 'high' )
]

{ #category : 'instance creation' }
AIVideoContent class >> youtubeUrl: aUrlString [

	^ self uri: aUrlString mimeType: 'video/mp4'
]

{ #category : 'accessing' }
AIVideoContent >> typeName [

	^ 'video'
]
