"
I represent an audio content block (`type = ""audio""`). Resolution settings are not supported for audio blocks.
"
Class {
	#name : 'AIAudioContent',
	#superclass : 'AIMediaContent',
	#category : 'AI-Core-Content',
	#package : 'AI-Core',
	#tag : 'Content'
}

{ #category : 'instance creation' }
AIAudioContent class >> fromFileReference: aFileReference [

	| ext mime |
	ext := aFileReference extension asLowercase.
	mime := self mimeTypeForExtension: ext.
	mime ifNil: [
		AIValidationError signal: 'Unsupported audio file extension: .' , ext ].
	^ self bytes: aFileReference binaryContents mimeType: mime
]

{ #category : 'accessing' }
AIAudioContent class >> mimeTypeForExtension: anExtensionString [

	| map |
	map := Dictionary newFrom: {
		       'wav' -> 'audio/wav'.
		       'mp3' -> 'audio/mpeg'.
		       'aiff' -> 'audio/aiff'.
		       'aif' -> 'audio/aiff'.
		       'aac' -> 'audio/aac'.
		       'ogg' -> 'audio/ogg'.
		       'flac' -> 'audio/flac'.
		       'm4a' -> 'audio/m4a'.
		       'opus' -> 'audio/opus'.
		       'webm' -> 'audio/webm' }.
	^ map at: anExtensionString asLowercase ifAbsent: [ nil ]
]

{ #category : 'accessing' }
AIAudioContent class >> supportedMimeTypes [

	^ #( 'audio/wav' 'audio/mp3' 'audio/mpeg' 'audio/aiff' 'audio/aac' 'audio/ogg' 'audio/flac' 'audio/m4a' 'audio/opus' 'audio/webm' 'audio/l16' 'audio/alaw' 'audio/mulaw' )
]

{ #category : 'accessing' }
AIAudioContent class >> supportedResolutions [

	^ #(  )
]

{ #category : 'accessing' }
AIAudioContent >> typeName [

	^ 'audio'
]
