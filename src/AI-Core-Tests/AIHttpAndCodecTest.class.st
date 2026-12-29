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
	self should: [ codec decode: '{not-json' ] raise: AIResponseFormatError.
	"Must strictly reject STON class syntax, symbols, single-quotes, cyclic @1 refs, leading zeros, Unicode digits, float overflow, and trailing garbage (in both AIStonJsonCodec and active AIJsonCodec default / SimdJSON)"
	#( 'Object{}' 'Point[1,2]' '{"a":Time["10:00:00"]}' '[1,@1]' '#symbol' '''single''' '01' '1.' '1e400' '-1e400' '{"a":1} trailing' )
		do: [ :invalid |
			self
				should: [ codec decode: invalid ]
				raise: AIResponseFormatError ].
	self
		should: [ AIJsonCodec default decode: '{"a":"x"} trailing' ]
		raise: AIResponseFormatError.
	self
		should: [ codec decode: '1' , (Character value: 16r0661) asString ]
		raise: AIResponseFormatError.

	"Scientific notation exponents with uppercase E and explicit + / - signs must decode accurately"
	decoded := codec decode: '[1.5e+3, 1E5, 1e+20, 1.5E-3, -2.5E+2, 0e0]'.
	self assert: ((decoded at: 1) - 1500.0) abs < 1.0e-9.
	self assert: ((decoded at: 2) - 100000.0) abs < 1.0e-6.
	self assert: ((decoded at: 3) - 1.0e20) abs < 1.0e8.
	self assert: ((decoded at: 4) - 0.0015) abs < 1.0e-12.
	self assert: ((decoded at: 5) - -250.0) abs < 1.0e-9.
	self assert: ((decoded at: 6) - 0.0) abs < 1.0e-12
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

{ #category : 'tests' }
AIHttpAndCodecTest >> testDefaultTransportFallsBackToZincWhenWebFetchUnavailable [

	AIWebFetchHttpTransport isPreferredForPlatform ifFalse: [
		self assert: AIHttpTransport default class equals: AIZnHttpTransport ]
]

{ #category : 'tests' }
AIHttpAndCodecTest >> testWebFetchTransportTranslatesRequestAndResponse [

	| fakeWebFetchClass transport req resp |
	fakeWebFetchClass := Object newAnonymousSubclass.
	fakeWebFetchClass class compile:
		'request: urlString ^ self new url: urlString; yourself'.
	fakeWebFetchClass
		addInstVarNamed: #url;
		addInstVarNamed: #method;
		addInstVarNamed: #headers;
		addInstVarNamed: #body;
		addInstVarNamed: #timeout.
	fakeWebFetchClass compile: 'initialize super initialize. headers := OrderedDictionary new'.
	fakeWebFetchClass compile: 'url: u url := u'.
	fakeWebFetchClass compile: 'method: m method := m'.
	fakeWebFetchClass compile: 'headerAt: k put: v headers at: k put: v'.
	fakeWebFetchClass compile: 'body: b body := b'.
	fakeWebFetchClass compile: 'timeout: d timeout := d'.
	fakeWebFetchClass compile: 'fetch
		| respClass resp |
		self class logAt: #url put: url.
		self class logAt: #method put: method.
		self class logAt: #headers put: headers.
		self class logAt: #body put: body.
		self class logAt: #timeout put: timeout.
		respClass := Object newAnonymousSubclass.
		respClass compile: ''status ^ 200''.
		respClass compile: ''contents ^ ''''{"ok":true}''''''.
		respClass compile: ''headersDo: aBlock aBlock value: ''''content-type'''' value: ''''application/json''''''.
		^ respClass new'.
	fakeWebFetchClass class addInstVarNamed: #log.
	fakeWebFetchClass class compile: 'log ^ log ifNil: [ log := OrderedDictionary new ]'.
	fakeWebFetchClass class compile: 'logAt: k put: v self log at: k put: v'.

	transport := AIWebFetchHttpTransport new
		             webFetchClass: fakeWebFetchClass;
		             yourself.
	req := AIHttpRequest
		       postJsonTo: 'https://generativelanguage.googleapis.com/v1beta/decisions'
		       body: '{"model":"gemini-decision-2"}'
		       headers: { 'x-goog-api-key' -> 'byok-123' } asDictionary.
	req timeoutSeconds: 15.

	resp := transport send: req.
	self assert: resp isSuccess.
	self assert: resp statusCode equals: 200.
	self assert: resp body equals: '{"ok":true}'.
	self assert: (resp headers at: 'content-type') equals: 'application/json'.
	self assert: (fakeWebFetchClass log at: #method) equals: #POST.
	self
		assert: (fakeWebFetchClass log at: #url)
		equals: 'https://generativelanguage.googleapis.com/v1beta/decisions'.
	self assert: ((fakeWebFetchClass log at: #headers) at: 'x-goog-api-key') equals: 'byok-123'.
	self assert: ((fakeWebFetchClass log at: #headers) at: 'Content-Type') equals: 'application/json'.
	self assert: (fakeWebFetchClass log at: #body) equals: '{"model":"gemini-decision-2"}'.
	self assert: (fakeWebFetchClass log at: #timeout) equals: 15 seconds
]

{ #category : 'tests' }
AIHttpAndCodecTest >> testWebFetchTransportWithRealWebFetchTestHost [

	| wfHostClass testHostClass prev host transport req resp |
	wfHostClass := Smalltalk globals at: #WebFetchHost ifAbsent: [ nil ].
	testHostClass := Smalltalk globals at: #WebFetchTestHost ifAbsent: [ nil ].
	(wfHostClass isNil or: [ testHostClass isNil ]) ifTrue: [
		^ self skip: 'WebFetchTestHost is not loaded in this image.' ].

	prev := wfHostClass default.
	host := testHostClass new.
	host
		enqueueStatus: 200
		headers: { 'content-type' -> 'application/json' }
		body: '{"ok":true}'.
	wfHostClass default: host.
	[
	self assert: AIHttpTransport default class equals: AIWebFetchHttpTransport.
	transport := AIHttpTransport default.
	req := AIHttpRequest
		       postJsonTo: 'https://generativelanguage.googleapis.com/v1beta/decisions'
		       body: '{"model":"gemini-decision-2"}'
		       headers: { 'x-goog-api-key' -> 'test-key' } asDictionary.
	resp := transport send: req.
	self assert: resp isSuccess.
	self assert: resp statusCode equals: 200.
	self assert: resp body equals: '{"ok":true}' ] ensure: [
		wfHostClass default: prev ]
]
