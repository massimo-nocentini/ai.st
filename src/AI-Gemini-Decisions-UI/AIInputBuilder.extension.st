Extension { #name : 'AIInputBuilder' }

{ #category : '*AI-Gemini-Decisions-UI' }
AIInputBuilder >> form: aForm [

	self form: aForm resolution: nil
]

{ #category : '*AI-Gemini-Decisions-UI' }
AIInputBuilder >> form: aForm resolution: aResolutionOrNil [

	self addBlock: (aForm asAIImageContentWithResolution: aResolutionOrNil)
]

{ #category : '*AI-Gemini-Decisions-UI' }
AIInputBuilder >> morph: aMorph [

	self morph: aMorph resolution: nil
]

{ #category : '*AI-Gemini-Decisions-UI' }
AIInputBuilder >> morph: aMorph resolution: aResolutionOrNil [

	self addBlock: (aMorph asAIImageContentWithResolution: aResolutionOrNil)
]
