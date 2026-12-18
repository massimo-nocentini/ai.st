Class {
	#name : 'AIHttpAndCodecTest',
	#superclass : 'TestCase',
	#category : 'AI-Core-Tests',
	#package : 'AI-Core-Tests'
}

{ #category : 'tests' }
AIHttpAndCodecTest >> testBlockTransportRecordsRequests [

	| transport req resp |
	transport := AIBlockHttpTransport returningJson: '{"ok":true}'.
	req := AIHttpRequest
		       postJsonTo: 'https://example.com/v1beta/decisions'
		       body: '{"model":"gemini-decision-2"}'
		       headers: { 'x-goog-api-key' -> 'secret' } asDictionary.
	resp := transport send: req.
	self assert: resp isSuccess.
	self assert: resp statusCode equals: 200.
	self assert: resp body equals: '{"ok":true}'.
	self assert: transport recordedRequests size equals: 1.
	self assert: (transport lastRequest headerAt: 'X-GOOG-API-KEY') equals: 'secret'
]

{ #category : 'tests' }
AIHttpAndCodecTest >> testSafetyErrorCodeDetection [

	#( 'safety' 'prohibited_content' 'blocklist' 'image_safety' 'content_blocked' 'SAFETY' )
		do: [ :code | self assert: (AISafetyError isSafetyCode: code) ].
	self deny: (AISafetyError isSafetyCode: 'invalid_argument').
	self deny: (AISafetyError isSafetyCode: nil)
]

{ #category : 'tests' }
AIHttpAndCodecTest >> testStonJsonCodecRoundTripAndInvalidJson [

	| codec payload json decoded |
	codec := AIStonJsonCodec new.
	payload := OrderedDictionary new
		           at: 'model' put: 'gemini-decision-2';
		           at: 'count' put: 3;
		           at: 'items' put: #( 'a' 'b' );
		           yourself.
	json := codec encode: payload.
	decoded := codec decode: json.
	self assert: (decoded at: 'model') equals: 'gemini-decision-2'.
	self assert: (decoded at: 'count') equals: 3.
	self assert: (decoded at: 'items') asArray equals: #( 'a' 'b' ).

	self should: [ codec decode: '' ] raise: AIResponseFormatError.
	self should: [ codec decode: '{not-json' ] raise: AIResponseFormatError
]

{ #category : 'tests' }
AIHttpAndCodecTest >> testUsageParsingByModality [

	| usage |
	usage := AIUsage fromJsonDictionary: (AIStonJsonCodec new decode:
			          '{"total_input_tokens":324,"input_tokens_by_modality":[{"modality":"text","tokens":124},{"modality":"image","tokens":200}],"total_output_tokens":0,"total_tokens":324}').
	self assert: usage totalInputTokens equals: 324.
	self assert: usage totalOutputTokens equals: 0.
	self assert: usage totalTokens equals: 324.
	self assert: (usage inputTokensForModality: 'text') equals: 124.
	self assert: (usage inputTokensForModality: 'image') equals: 200.
	self assert: (usage inputTokensForModality: 'audio') equals: 0
]
