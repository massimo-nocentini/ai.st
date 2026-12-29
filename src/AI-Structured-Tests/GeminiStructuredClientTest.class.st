Class {
	#name : 'GeminiStructuredClientTest',
	#superclass : 'TestCase',
	#category : 'AI-Structured-Tests',
	#package : 'AI-Structured-Tests'
}

{ #category : 'tests' }
GeminiStructuredClientTest >> testDefaultModelSkipsThoughtPartsAndMapsDomainObject [

	| transport client resp sent |
	transport := AIBlockHttpTransport returningJson:
		             '{"candidates":[{"finishReason":"STOP","content":{"role":"model","parts":['
		             , '{"thought":true,"text":"Let me inspect the stack trace first..."},'
		             , '{"text":"{\"severity\":\"critical\",\"subsystem\":\"MatrixVM\",\"frameCount\":7}"}'
		             , ']}}],"usageMetadata":{"promptTokenCount":42,"candidatesTokenCount":15,"totalTokenCount":77,"thoughtsTokenCount":20}}'.
	client := (GeminiStructuredClient withApiKey: 'test-key')
		          thinkingLevel: 'low';
		          transport: transport;
		          yourself.

	self assert: client model equals: 'gemini-3.5-flash-lite'.

	resp := client
		        extractResponse: (AISchema forClass: AISampleBugDiagnosis)
		        as: AISampleBugDiagnosis
		        instructions: 'Diagnose crash log.'
		        on: 'SIGSEGV in MatrixVM GEMM'.

	self assert: (resp value isKindOf: AISampleBugDiagnosis).
	self assert: resp value subsystem equals: 'MatrixVM'.
	self assert: resp value severity equals: 'critical'.
	self assert: resp value frameCount equals: 7.
	self assert: resp usage totalInputTokens equals: 42.
	self assert: resp usage totalThoughtTokens equals: 20.
	self assert: (transport lastRequest url endsWith: '/models/gemini-3.5-flash-lite:generateContent').

	sent := AIJsonCodec default decode: transport lastRequest body.
	self assert: ((sent at: 'generationConfig') at: 'responseMimeType') equals: 'application/json'.
	self assert: (((sent at: 'generationConfig') at: 'thinkingConfig') at: 'thinkingLevel') equals: 'LOW'
]

{ #category : 'tests' }
GeminiStructuredClientTest >> testMaxTokensTruncationAndSafetyFinishReasonsSignalErrors [

	| schema truncClient safetyClient promptBlockClient |
	schema := AISchema object: [ :s | s string: #name ].

	truncClient := (GeminiStructuredClient withApiKey: 'test-key')
		               transport: (AIBlockHttpTransport returningJson:
				                '{"candidates":[{"finishReason":"MAX_TOKENS","content":{"parts":[{"text":"{\"name\":\"trun"}]}}]}');
		               yourself.
	self should: [ truncClient extract: schema on: 'input' ] raise: AIResponseFormatError.

	safetyClient := (GeminiStructuredClient withApiKey: 'test-key')
		                transport: (AIBlockHttpTransport returningJson:
				                 '{"candidates":[{"finishReason":"SAFETY"}]}');
		                yourself.
	self should: [ safetyClient extract: schema on: 'input' ] raise: AISafetyError.

	promptBlockClient := (GeminiStructuredClient withApiKey: 'test-key')
		                     transport: (AIBlockHttpTransport returningJson:
				                      '{"promptFeedback":{"blockReason":"PROHIBITED_CONTENT"}}');
		                     yourself.
	self should: [ promptBlockClient extract: schema on: 'input' ] raise: AISafetyError
]
