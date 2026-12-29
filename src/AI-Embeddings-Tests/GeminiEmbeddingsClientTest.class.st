Class {
	#name : 'GeminiEmbeddingsClientTest',
	#superclass : 'TestCase',
	#category : 'AI-Embeddings-Tests',
	#package : 'AI-Embeddings-Tests'
}

{ #category : 'tests' }
GeminiEmbeddingsClientTest >> testBatchEmbedAutoChunkingAndModelQualification [

	| jsonCodec transport client vectors |
	jsonCodec := AIJsonCodec default.
	transport := AIBlockHttpTransport on: [ :req |
		             | payload count list |
		             payload := jsonCodec decode: req body.
		             count := (payload at: 'requests') size.
		             list := (1 to: count) collect: [ :i |
			                     OrderedDictionary new
				                     at: 'values' put: { i asFloat. 1.0. 0.0. 0.0 };
				                     yourself ].
		             AIHttpResponse ok: (jsonCodec encode: (OrderedDictionary new
				               at: 'embeddings' put: list asArray;
				               yourself)) ].
	client := (GeminiEmbeddingsClient withApiKey: 'test-key')
		          maxBatchSize: 2;
		          outputDimensionality: 4;
		          transport: transport;
		          yourself.

	self assert: (client embedAll: #(  )) equals: #(  ).

	vectors := client embedDocuments: #( 'one' 'two' 'three' 'four' 'five' ).
	self assert: vectors size equals: 5.
	self assert: transport recordedRequests size equals: 3.
	self assert: (transport lastRequest url endsWith: '/models/gemini-embedding-001:batchEmbedContents').
	vectors do: [ :v |
		self assert: (v isKindOf: Float32Array).
		self assert: ((AIVectorMath l2NormOf: v) - 1.0) abs < 1.0e-5 ]
]

{ #category : 'tests' }
GeminiEmbeddingsClientTest >> testHttpAndConfigurationErrors [

	| client errTransport |
	client := (GeminiEmbeddingsClient withApiKey: nil)
		          apiKeyResolver: [ nil ];
		          yourself.
	self should: [ client embedQuery: 'hello' ] raise: AIConfigurationError.

	errTransport := AIBlockHttpTransport
		                returningStatus: 429
		                body: '{"error":{"code":429,"message":"Quota exceeded","status":"RESOURCE_EXHAUSTED"}}'.
	client := (GeminiEmbeddingsClient withApiKey: 'test-key')
		          transport: errTransport;
		          yourself.
	self should: [ client embedQuery: 'hello' ] raise: AIHttpError
]

{ #category : 'tests' }
GeminiEmbeddingsClientTest >> testSingleEmbedWireSchemaAndMultimodalInput [

	| jsonCodec transport client vec sent imgVec sentImg |
	jsonCodec := AIJsonCodec default.
	transport := AIBlockHttpTransport returningJson: '{"embedding":{"values":[3.0,4.0,0.0,0.0]}}'.
	client := (GeminiEmbeddingsClient withApiKey: 'test-key')
		          outputDimensionality: 4;
		          transport: transport;
		          yourself.

	vec := client embedDocument: 'Spur64 GC compaction' title: 'Spur64 GC'.
	self assert: (vec isKindOf: Float32Array).
	self assert: ((vec at: 1) - 0.6) abs < 1.0e-5.
	self assert: ((vec at: 2) - 0.8) abs < 1.0e-5.

	sent := jsonCodec decode: transport lastRequest body.
	self assert: (sent at: 'model') equals: 'models/gemini-embedding-001'.
	self assert: (sent at: 'taskType') equals: 'RETRIEVAL_DOCUMENT'.
	self assert: (sent at: 'title') equals: 'Spur64 GC'.
	self assert: (sent at: 'outputDimensionality') equals: 4.
	self assert: (((sent at: 'content') at: 'parts') first at: 'text') equals: 'Spur64 GC compaction'.

	"Multimodal embedding (e.g. gemini-embedding-2) omits taskType, formats text task prefixes, and forwards image mediaResolution"
	client model: 'gemini-embedding-2-preview'.
	client embedQuery: 'find Spur64 PIC'.
	self
		assert: ((((jsonCodec decode: transport lastRequest body) at: 'content') at: 'parts') first at: 'text')
		equals: 'task: search result | query: find Spur64 PIC'.
	client embedDocument: 'body text' title: 'My Doc'.
	self
		assert: ((((jsonCodec decode: transport lastRequest body) at: 'content') at: 'parts') first at: 'text')
		equals: 'title: My Doc | text: body text'.
	imgVec := client embedQuery: ((AIImageContent pngBytes: #[ 137 80 78 71 ])
			           resolution: 'high';
			           yourself).
	self assert: imgVec size equals: 4.
	sentImg := jsonCodec decode: transport lastRequest body.
	self deny: (sentImg includesKey: 'taskType').
	self
		assert: ((((sentImg at: 'content') at: 'parts') first at: 'inlineData') at: 'mimeType')
		equals: 'image/png'.
	self
		assert: ((((sentImg at: 'content') at: 'parts') first at: 'mediaResolution') at: 'level')
		equals: 'MEDIA_RESOLUTION_HIGH'
]
