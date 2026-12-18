Extension { #name : 'Morph' }

{ #category : '*AI-Gemini-Decisions-UI' }
Morph >> asAIContentBlocks [

	^ { self asAIImageContent }
]

{ #category : '*AI-Gemini-Decisions-UI' }
Morph >> asAIImageContent [

	^ self asAIImageContentWithResolution: nil
]

{ #category : '*AI-Gemini-Decisions-UI' }
Morph >> asAIImageContentWithResolution: aResolutionOrNil [

	^ self imageForm asAIImageContentWithResolution: aResolutionOrNil
]
