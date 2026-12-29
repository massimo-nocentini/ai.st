"
I am the abstract base class for multimodal content blocks (`text`, `image`, `audio`, `video`, `document`) shared across Gemini Interactions and Decisions APIs.
"
Class {
	#name : 'AIContentBlock',
	#superclass : 'Object',
	#category : 'AI-Core-Content',
	#package : 'AI-Core',
	#tag : 'Content'
}

{ #category : 'converting' }
AIContentBlock >> asAIContentBlocks [

	^ { self }
]

{ #category : 'converting' }
AIContentBlock >> asGeminiPartDictionary [

	self subclassResponsibility
]

{ #category : 'converting' }
AIContentBlock >> asJsonDictionary [

	self subclassResponsibility
]

{ #category : 'testing' }
AIContentBlock >> isTextContent [

	^ false
]

{ #category : 'accessing' }
AIContentBlock >> typeName [

	self subclassResponsibility
]

{ #category : 'validating' }
AIContentBlock >> validate [

	self subclassResponsibility
]
