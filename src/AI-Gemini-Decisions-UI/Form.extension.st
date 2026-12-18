Extension { #name : 'Form' }

{ #category : '*AI-Gemini-Decisions-UI' }
Form >> asAIContentBlocks [

	^ { self asAIImageContent }
]

{ #category : '*AI-Gemini-Decisions-UI' }
Form >> asAIImageContent [

	^ self asAIImageContentWithResolution: nil
]

{ #category : '*AI-Gemini-Decisions-UI' }
Form >> asAIImageContentWithResolution: aResolutionOrNil [

	| bytes content |
	bytes := ByteArray streamContents: [ :stream |
		         PNGReadWriter putForm: self onStream: stream ].
	content := AIImageContent pngBytes: bytes.
	aResolutionOrNil ifNotNil: [ :res | content resolution: res ].
	^ content
]
