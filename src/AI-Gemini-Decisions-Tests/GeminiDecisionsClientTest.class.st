Class {
	#name : 'GeminiDecisionsClientTest',
	#superclass : 'TestCase',
	#category : 'AI-Gemini-Decisions-Tests',
	#package : 'AI-Gemini-Decisions-Tests'
}

{ #category : 'tests' }
GeminiDecisionsClientTest >> testClientSingleQuestionConvenienceMethods [

	| transport client answer sentPayload |
	transport := AIBlockHttpTransport returningJson:
		             '{"answers":{"q":{"type":"noul","noul":0.99,"confidence":0.99}},"usage":{"total_input_tokens":50,"total_output_tokens":0,"total_tokens":50}}'.
	client := (GeminiDecisionsClient withApiKey: 'test-key-123')
		          transport: transport;
		          yourself.
	answer := client
		          yesNo: 'Did the item arrive damaged?'
		          on: 'The blue mug arrived cracked.'.

	self assert: answer isYesNo.
	self assert: (answer probability closeTo: 0.99).
	self
		assert: transport lastRequest url
		equals: 'https://generativelanguage.googleapis.com/v1beta/decisions'.
	self assert: (transport lastRequest headerAt: 'x-goog-api-key') equals: 'test-key-123'.
	self
		assert: (transport lastRequest headerAt: 'Content-Type')
		equals: 'application/json'.
	sentPayload := AIJsonCodec default decode: transport lastRequest body.
	self assert: (sentPayload at: 'model') equals: 'gemini-decision-2'.
	self assert: (sentPayload at: 'input') equals: 'The blue mug arrived cracked.'
]

{ #category : 'tests' }
GeminiDecisionsClientTest >> testMissingApiKeySignalsConfigurationError [

	| client rubric |
	client := GeminiDecisionsClient new
		          apiKey: '';
		          apiKeyResolver: [ nil ];
		          transport: (AIBlockHttpTransport returningJson: '{}');
		          yourself.
	rubric := GeminiDecisionRubric new
		          yesNo: #ok instructions: 'Ok?';
		          yourself.
	self should: [ client evaluate: rubric on: 'hello' ] raise: AIConfigurationError
]

{ #category : 'tests' }
GeminiDecisionsClientTest >> testSinglePassBatchedReranker [

	| transport client ranked sentPayload |
	transport := AIBlockHttpTransport returningJson: '{
  "answers": {
    "candidate_1": { "type": "score", "score": 0.45, "probabilities": {"0":0.6,"1":0.35,"2":0.05,"3":0.0}, "legend": {"0":"Not","1":"Low","2":"Med","3":"High"}, "confidence": 0.7 },
    "candidate_2": { "type": "score", "score": 2.85, "probabilities": {"0":0.0,"1":0.0,"2":0.15,"3":0.85}, "legend": {"0":"Not","1":"Low","2":"Med","3":"High"}, "confidence": 0.91 },
    "candidate_3": { "type": "score", "score": 1.60, "probabilities": {"0":0.05,"1":0.35,"2":0.55,"3":0.05}, "legend": {"0":"Not","1":"Low","2":"Med","3":"High"}, "confidence": 0.65 }
  },
  "usage": { "total_input_tokens": 180, "total_output_tokens": 0, "total_tokens": 180 }
}'.
	client := (GeminiDecisionsClient withApiKey: 'test-key')
		          transport: transport;
		          yourself.

	ranked := client reranker
		          rank: #( 'Object>>#printString' 'FuzzyMatchV2>>#match:pattern:' 'String>>#includesSubstring:' )
		          query: 'Smith-Waterman fuzzy search'
		          using: [ :each | each ].

	"Only ONE HTTP request was sent for all 3 candidates!"
	self assert: transport recordedRequests size equals: 1.
	sentPayload := AIJsonCodec default decode: transport lastRequest body.
	self assert: (sentPayload at: 'questions') size equals: 3.

	self assert: ranked size equals: 3.
	self assert: ranked first rank equals: 1.
	self assert: ranked first candidate equals: 'FuzzyMatchV2>>#match:pattern:'.
	self assert: (ranked first score closeTo: 2.85).
	self assert: ranked second candidate equals: 'String>>#includesSubstring:'.
	self assert: ranked third candidate equals: 'Object>>#printString'
]
