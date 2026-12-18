Class {
	#name : 'AIContentBlockTest',
	#superclass : 'TestCase',
	#category : 'AI-Core-Tests',
	#package : 'AI-Core-Tests'
}

{ #category : 'tests' }
AIContentBlockTest >> testAudioRejectsResolution [

	| block |
	block := AIAudioContent
		         uri: 'https://storage.googleapis.com/generativeai-downloads/audio/rehearsing.wav'
		         mimeType: 'audio/wav'.
	self assert: (block asJsonDictionary at: 'type') equals: 'audio'.
	block resolution: 'low'.
	self should: [ block validate ] raise: AIValidationError
]

{ #category : 'tests' }
AIContentBlockTest >> testDocumentProcessingAndResolutionLimits [

	| doc dict |
	doc := AIDocumentContent pdfBytes: '%PDF-1.4' asByteArray.
	doc
		resolution: 'low';
		contentLayers: #( 'page_image' ).
	dict := doc asJsonDictionary.
	self assert: (dict at: 'type') equals: 'document'.
	self assert: (dict at: 'mime_type') equals: 'application/pdf'.
	self assert: (dict at: 'resolution') equals: 'low'.
	self
		assert: (((dict at: 'processing') at: 'page_options') at: 'content_layers')
		equals: #( 'page_image' ).

	doc resolution: 'ultra_high'.
	self should: [ doc validate ] raise: AIValidationError.
	self assert: AIDocumentContent maxInlineBytes equals: 50 * 1024 * 1024.
	self assert: AIImageContent maxInlineBytes equals: 100 * 1024 * 1024
]

{ #category : 'tests' }
AIContentBlockTest >> testImageAllowsUltraHighResolutionAndBase64Encoding [

	| rawBytes img dict |
	rawBytes := #[ 137 80 78 71 13 10 26 10 ].
	img := (AIImageContent pngBytes: rawBytes)
		       resolution: 'ultra_high';
		       yourself.
	dict := img asJsonDictionary.
	self assert: (dict at: 'type') equals: 'image'.
	self assert: (dict at: 'mime_type') equals: 'image/png'.
	self assert: (dict at: 'resolution') equals: 'ultra_high'.
	self assert: (dict at: 'data') equals: rawBytes base64Encoded.
	self deny: (dict includesKey: 'uri')
]

{ #category : 'tests' }
AIContentBlockTest >> testInputBuilderComposesMultimodalBlocks [

	| builder blocks |
	builder := AIInputBuilder build: [ :b |
		           b
			           jsonLine: (OrderedDictionary new
					            at: 'id' put: 8821;
					            yourself);
			           text: 'Customer photo:';
			           imageBytes: #[ 1 2 3 4 ] mimeType: 'image/jpeg' resolution: 'low';
			           audioUri: 'https://example.com/call.wav' mimeType: 'audio/wav';
			           youtubeUrl: 'https://www.youtube.com/watch?v=9hE5-98ZeCg' resolution: 'low';
			           pdfBytes: '%PDF' asByteArray resolution: 'medium' ].
	blocks := builder asAIContentBlocks.
	self assert: blocks size equals: 6.
	self assert: (blocks first asJsonDictionary at: 'text') last equals: Character lf.
	self assert: (blocks collect: #typeName) equals: #( 'text' 'text' 'image' 'audio' 'video' 'document' )
]

{ #category : 'tests' }
AIContentBlockTest >> testRejectsCloudStorageGsUriAndOctetStream [

	| gsBlock octetBlock |
	gsBlock := AIVideoContent uri: 'gs://my-bucket/clip.mp4' mimeType: 'video/mp4'.
	self should: [ gsBlock validate ] raise: AIValidationError.

	octetBlock := AIImageContent
		              bytes: #[ 1 2 3 ]
		              mimeType: 'application/octet-stream'.
	self should: [ octetBlock validate ] raise: AIValidationError
]

{ #category : 'tests' }
AIContentBlockTest >> testTextAndStructuredJsonBlock [

	| textBlock jsonBlock parsed |
	textBlock := AITextContent text: 'hello world'.
	self assert: (textBlock asJsonDictionary at: 'type') equals: 'text'.
	self assert: (textBlock asJsonDictionary at: 'text') equals: 'hello world'.

	jsonBlock := AITextContent json: (OrderedDictionary new
			              at: 'tier' put: 'Gold';
			              at: 'age_days' put: 14;
			              yourself).
	parsed := AIJsonCodec default decode: jsonBlock text.
	self assert: (parsed at: 'tier') equals: 'Gold'.
	self assert: (parsed at: 'age_days') equals: 14.

	self should: [ (AITextContent text: '') validate ] raise: AIValidationError
]

{ #category : 'tests' }
AIContentBlockTest >> testVideoRejectsUltraHighResolution [

	| vid |
	vid := (AIVideoContent
		        uri: 'https://storage.googleapis.com/generativeai-downloads/videos/ForBiggerBlazes.mp4'
		        mimeType: 'video/mp4')
		       resolution: 'low';
		       yourself.
	self assert: (vid asJsonDictionary at: 'resolution') equals: 'low'.
	vid resolution: 'ultra_high'.
	self should: [ vid validate ] raise: AIValidationError
]
