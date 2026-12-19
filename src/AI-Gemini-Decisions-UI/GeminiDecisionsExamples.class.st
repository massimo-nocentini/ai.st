"
I collect every runnable Gemini Decisions API experiment shown in `docs/gallery.md`.

Each class-side `<example>` runs completely offline out of the box using recorded `v1beta/decisions` fixtures via `AIBlockHttpTransport`, and also accepts any live `GeminiDecisionsClient` via the `*WithClient:` methods (for native `ZnClient` or browser WebAssembly `AIWebFetchHttpTransport`).

Try in a Playground:
	GeminiDecisionsExamples multiQuestionBatchExample inspect.
	GeminiDecisionsExamples rerankerExample inspect.
	GeminiDecisionsExamples wasmBrowserExample inspect.
"
Class {
	#name : 'GeminiDecisionsExamples',
	#superclass : 'Object',
	#category : 'AI-Gemini-Decisions-UI',
	#package : 'AI-Gemini-Decisions-UI'
}

{ #category : 'examples' }
GeminiDecisionsExamples class >> choiceExample [
	<example>
	| client |
	client := self offlineClientReturningJson:
		          '{"answers":{"department":{"type":"choice","choice":"billing","probabilities":{"billing":0.99,"shipping":0.004,"other":0.003,"technical":0.002},"confidence":0.99}},"usage":{"total_input_tokens":94,"input_tokens_by_modality":[{"modality":"text","tokens":94}],"total_output_tokens":0,"total_tokens":94}}'.
	^ self choiceExampleWithClient: client
]

{ #category : 'examples - live' }
GeminiDecisionsExamples class >> choiceExampleWithClient: aClient [

	| rubric result |
	rubric := GeminiDecisionRubric new
		          choose: #department
		          instructions: 'Which department should handle this request?'
		          criteria: {
				          (#billing -> 'Payments, invoices, and refunds.').
				          (#technical -> 'Problems using the product.').
				          (#shipping -> 'Delivery and tracking.').
				          (#other -> 'Anything outside these categories.') };
		          yourself.
	result := aClient evaluate: rubric on: 'I was charged twice for my order.'.
	^ result at: #department
]

{ #category : 'examples' }
GeminiDecisionsExamples class >> multiQuestionBatchExample [
	<example>
	| client |
	client := self offlineClientReturningJson: '{
  "answers": {
    "is_defect": { "type": "noul", "noul": 0.94, "confidence": 0.94 },
    "mentions_cancel": { "type": "noul", "noul": 0.985, "confidence": 0.985 },
    "wants_refund_only": { "type": "noul", "noul": 0.14, "confidence": 0.86 },
    "next_action": {
      "type": "choice",
      "choice": "human_escalation",
      "probabilities": {
        "human_escalation": 0.76,
        "replacement_shipment": 0.18,
        "troubleshooting_flow": 0.04,
        "instant_refund": 0.02
      },
      "confidence": 0.76
    },
    "churn_risk": {
      "type": "score",
      "score": 2.91,
      "legend": {
        "0": "No churn signal",
        "1": "Mild frustration",
        "2": "Mentions alternatives",
        "3": "Threatens to cancel membership"
      },
      "probabilities": { "0": 0.01, "1": 0.02, "2": 0.06, "3": 0.91 },
      "confidence": 0.92
    },
    "policy_ambiguity": {
      "type": "noul",
      "noul": 0.58,
      "confidence": 0.58
    }
  },
  "usage": {
    "total_input_tokens": 324,
    "input_tokens_by_modality": [{ "modality": "text", "tokens": 324 }],
    "total_output_tokens": 0,
    "total_tokens": 324
  }
}'.
	^ self multiQuestionBatchExampleWithClient: client
]

{ #category : 'examples - live' }
GeminiDecisionsExamples class >> multiQuestionBatchExampleWithClient: aClient [

	| rubric input |
	rubric := GeminiDecisionRubric new
		          yesNo: #is_defect instructions: 'Does message describe a hardware defect?';
		          yesNo: #mentions_cancel instructions: 'Does the customer threaten to cancel?';
		          yesNo: #wants_refund_only instructions: 'Is the customer asking solely for a refund?';
		          choose: #next_action
		          instructions: 'What is the right resolution given tier and order?'
		          criteria: {
				          (#instant_refund -> 'Refund without return. Low value or clear fault.').
				          (#replacement_shipment -> 'Ship a replacement. Customer returns the original.').
				          (#troubleshooting_flow -> 'The issue may be fixable by the customer.').
				          (#human_escalation -> 'Escalate to senior support for retention handling.') };
		          score: #churn_risk
		          instructions: 'How likely is the customer to cancel their membership?'
		          rubric: #(
			          'No churn signal'
			          'Mild frustration'
			          'Mentions alternatives'
			          'Threatens to cancel membership' );
		          yesNo: #policy_ambiguity
		          instructions: 'Is the warranty coverage ambiguous under the stated return window?';
		          yourself.
	input := AIInputBuilder build: [ :b |
		         b
			         jsonLine: (OrderedDictionary new
					          at: 'order_id' put: 8821;
					          at: 'tier' put: 'enterprise';
					          at: 'days_since_delivery' put: 29;
					          yourself);
			         line:
				         'The left earcup hinge snapped in half after two weeks. Fix this today or I am cancelling our team subscription.' ].
	^ aClient evaluate: rubric on: input
]

{ #category : 'examples' }
GeminiDecisionsExamples class >> multimodalAudioExample [
	<example>
	| client |
	client := self offlineClientReturningJson:
		          '{"answers":{"mentions_launch":{"type":"noul","noul":0.96,"confidence":0.96},"delivery":{"type":"score","score":1.78,"legend":{"0":"Hesitant, searching for notes, or self-correcting.","1":"Mostly steady with minor pauses.","2":"Polished, fluent, and confident throughout."},"probabilities":{"0":0.02,"1":0.18,"2":0.80},"confidence":0.84}},"usage":{"total_input_tokens":440,"input_tokens_by_modality":[{"modality":"audio","tokens":380},{"modality":"text","tokens":60}],"total_output_tokens":0,"total_tokens":440}}'.
	^ self multimodalAudioExampleWithClient: client
]

{ #category : 'examples - live' }
GeminiDecisionsExamples class >> multimodalAudioExampleWithClient: aClient [

	| rubric audio |
	audio := AIAudioContent
		         uri: 'https://storage.googleapis.com/generativeai-downloads/audio/rehearsing.wav'
		         mimeType: 'audio/wav'.
	rubric := GeminiDecisionRubric new
		          yesNo: #mentions_launch
		          instructions: 'Is the speaker talking about a product campaign launch?';
		          score: #delivery
		          instructions: 'How fluent and prepared does the speaker sound?'
		          rubric: #(
			          'Hesitant, searching for notes, or self-correcting.'
			          'Mostly steady with minor pauses.'
			          'Polished, fluent, and confident throughout.' );
		          yourself.
	^ aClient evaluate: rubric on: audio
]

{ #category : 'examples' }
GeminiDecisionsExamples class >> multimodalImageExample [
	<example>
	| client sampleForm |
	client := self offlineClientReturningJson:
		          '{"answers":{"visible_damage":{"type":"noul","noul":0.91,"confidence":0.91},"packaging_only":{"type":"noul","noul":0.07,"confidence":0.93},"damage_severity":{"type":"score","score":1.84,"legend":{"0":"No visible defect","1":"Minor scuff or scratch","2":"Cracked or structurally broken"},"probabilities":{"0":0.02,"1":0.12,"2":0.86},"confidence":0.88}},"usage":{"total_input_tokens":342,"input_tokens_by_modality":[{"modality":"text","tokens":84},{"modality":"image","tokens":258}],"total_output_tokens":0,"total_tokens":342}}'.
	sampleForm := (Form extent: 48 @ 32 depth: 32)
		              fillColor: (Color fromHexString: '2E9E5B');
		              yourself.
	^ self multimodalImageExampleWithClient: client form: sampleForm
]

{ #category : 'examples - live' }
GeminiDecisionsExamples class >> multimodalImageExampleWithClient: aClient form: aForm [

	| rubric input |
	rubric := GeminiDecisionRubric new
		          yesNo: #visible_damage
		          instructions: 'Does the photo show physical damage to the device? Ignore packaging.';
		          yesNo: #packaging_only
		          instructions: 'Is damage limited to outer shipping packaging?';
		          score: #damage_severity
		          instructions: 'Rate the visible physical damage.'
		          rubric: #(
			          'No visible defect'
			          'Minor scuff or scratch'
			          'Cracked or structurally broken' );
		          yourself.
	input := AIInputBuilder build: [ :b |
		         b
			         line: 'Customer photo for return request #8821.';
			         form: aForm resolution: 'low' ].
	^ aClient evaluate: rubric on: input
]

{ #category : 'examples' }
GeminiDecisionsExamples class >> multimodalPdfExample [
	<example>
	| client |
	client := self offlineClientReturningJson:
		          '{"answers":{"has_po_number":{"type":"noul","noul":0.98,"confidence":0.98},"expense_category":{"type":"choice","choice":"cloud_infrastructure","probabilities":{"cloud_infrastructure":0.93,"software_licenses":0.05,"other":0.015,"travel":0.005},"confidence":0.93}},"usage":{"total_input_tokens":612,"input_tokens_by_modality":[{"modality":"text","tokens":196},{"modality":"image","tokens":416}],"total_output_tokens":0,"total_tokens":612}}'.
	^ self multimodalPdfExampleWithClient: client pdfBytes: '%PDF-1.7' asByteArray
]

{ #category : 'examples - live' }
GeminiDecisionsExamples class >> multimodalPdfExampleWithClient: aClient pdfBytes: aByteArray [

	| pdf rubric |
	pdf := (AIDocumentContent pdfBytes: aByteArray)
		       resolution: 'low';
		       contentLayers: #( 'page_image' );
		       yourself.
	rubric := GeminiDecisionRubric new
		          yesNo: #has_po_number
		          instructions: 'Does the invoice include a purchase order (PO) number?';
		          choose: #expense_category
		          instructions: 'Which expense category fits this invoice?'
		          criteria: {
				          (#cloud_infrastructure -> 'Servers, GPU compute, hosting, or storage.').
				          (#software_licenses -> 'SaaS subscriptions or seat licenses.').
				          (#travel -> 'Flights, hotels, meals, or ground transport.').
				          (#other -> 'Anything outside these categories.') };
		          yourself.
	^ aClient evaluate: rubric on: pdf
]

{ #category : 'examples' }
GeminiDecisionsExamples class >> multimodalVideoComparisonExample [
	<example>
	| client |
	client := self offlineClientReturningJson:
		          '{"answers":{"has_fire":{"type":"choice","choice":"clip_a","probabilities":{"clip_a":0.96,"both":0.02,"clip_b":0.01,"neither":0.01},"confidence":0.96}},"usage":{"total_input_tokens":1420,"input_tokens_by_modality":[{"modality":"image","tokens":1340},{"modality":"text","tokens":80}],"total_output_tokens":0,"total_tokens":1420}}'.
	^ self multimodalVideoComparisonExampleWithClient: client
]

{ #category : 'examples - live' }
GeminiDecisionsExamples class >> multimodalVideoComparisonExampleWithClient: aClient [

	| videoInput rubric |
	videoInput := AIInputBuilder build: [ :b |
		              b
			              text: 'Clip A:';
			              videoUri:
				              'https://storage.googleapis.com/generativeai-downloads/videos/ForBiggerBlazes.mp4'
			              mimeType: 'video/mp4'
			              resolution: 'low';
			              text: String lf , 'Clip B:';
			              youtubeUrl: 'https://www.youtube.com/watch?v=9hE5-98ZeCg'
			              resolution: 'low' ].
	rubric := GeminiDecisionRubric new
		          choose: #has_fire
		          instructions: 'Which clip shows fire or flames?'
		          criteria: {
				          (#clip_a -> 'Clip A only').
				          (#clip_b -> 'Clip B only').
				          (#both -> 'Both clips').
				          (#neither -> 'Neither clip') };
		          yourself.
	^ (aClient evaluate: rubric on: videoInput) at: #has_fire
]

{ #category : 'private' }
GeminiDecisionsExamples class >> offlineClientReturningJson: aJsonString [

	^ (GeminiDecisionsClient withApiKey: 'offline-example-key')
		  transport: (AIBlockHttpTransport returningJson: aJsonString);
		  yourself
]

{ #category : 'examples' }
GeminiDecisionsExamples class >> rerankerExample [
	<example>
	| client |
	client := self offlineClientReturningJson: '{
  "answers": {
    "candidate_1": { "type": "score", "score": 2.91, "legend": { "0": "Not relevant", "1": "Tangentially related", "2": "Relevant", "3": "Direct match" }, "probabilities": { "0": 0.01, "1": 0.02, "2": 0.05, "3": 0.92 }, "confidence": 0.91 },
    "candidate_2": { "type": "score", "score": 2.24, "legend": { "0": "Not relevant", "1": "Tangentially related", "2": "Relevant", "3": "Direct match" }, "probabilities": { "0": 0.03, "1": 0.12, "2": 0.43, "3": 0.42 }, "confidence": 0.72 },
    "candidate_3": { "type": "score", "score": 1.48, "legend": { "0": "Not relevant", "1": "Tangentially related", "2": "Relevant", "3": "Direct match" }, "probabilities": { "0": 0.14, "1": 0.36, "2": 0.38, "3": 0.12 }, "confidence": 0.64 },
    "candidate_4": { "type": "score", "score": 0.62, "legend": { "0": "Not relevant", "1": "Tangentially related", "2": "Relevant", "3": "Direct match" }, "probabilities": { "0": 0.52, "1": 0.36, "2": 0.10, "3": 0.02 }, "confidence": 0.79 },
    "candidate_5": { "type": "score", "score": 0.11, "legend": { "0": "Not relevant", "1": "Tangentially related", "2": "Relevant", "3": "Direct match" }, "probabilities": { "0": 0.91, "1": 0.07, "2": 0.02, "3": 0.00 }, "confidence": 0.94 }
  },
  "usage": {
    "total_input_tokens": 218,
    "input_tokens_by_modality": [{ "modality": "text", "tokens": 218 }],
    "total_output_tokens": 0,
    "total_tokens": 218
  }
}'.
	^ self rerankerExampleWithClient: client
]

{ #category : 'examples - live' }
GeminiDecisionsExamples class >> rerankerExampleWithClient: aClient [

	| candidates |
	candidates := #(
		'FzfMatcher>>#scoreFuzzyV2:pattern: — Smith-Waterman fuzzy scorer with boundary bonuses'
		'FzfSpotterPresenter>>#updateResults — Live Spec2 fuzzy search presenter'
		'String>>#includesSubstring:caseSensitive: — Exact substring search'
		'OrderedCollection>>#sort: — In-place TimSort collection sorting'
		'ZnClient>>#get: — HTTP GET request helper' ).
	^ aClient reranker
		  rank: candidates
		  query: 'Smith-Waterman fuzzy search scoring'
		  using: [ :each | each ]
]

{ #category : 'examples' }
GeminiDecisionsExamples class >> scoreExample [
	<example>
	| client |
	client := self offlineClientReturningJson:
		          '{"answers":{"severity":{"type":"score","score":1.12,"legend":{"0":"Cosmetic: appearance only, no lost functionality.","1":"Workaround available: a task fails, but another way works.","2":"Fully blocked: a task fails with no workaround."},"probabilities":{"0":0.03,"1":0.83,"2":0.14},"confidence":0.73}},"usage":{"total_input_tokens":108,"input_tokens_by_modality":[{"modality":"text","tokens":108}],"total_output_tokens":0,"total_tokens":108}}'.
	^ self scoreExampleWithClient: client
]

{ #category : 'examples - live' }
GeminiDecisionsExamples class >> scoreExampleWithClient: aClient [

	| rubric result |
	rubric := GeminiDecisionRubric new
		          score: #severity
		          instructions: 'How severe is this issue for the user?'
		          rubric: #(
			          'Cosmetic: appearance only, no lost functionality.'
			          'Workaround available: a task fails, but another way works.'
			          'Fully blocked: a task fails with no workaround.' );
		          yourself.
	result := aClient evaluate: rubric on: 'Export fails in Safari but works in Chrome.'.
	^ result at: #severity
]

{ #category : 'examples' }
GeminiDecisionsExamples class >> wasmBrowserExample [
	<example>
	| client |
	client := self offlineClientReturningJson: '{
  "answers": {
    "runs_in_wasm": { "type": "noul", "noul": 0.99, "confidence": 0.99 },
    "cors_direct": { "type": "noul", "noul": 0.97, "confidence": 0.97 },
    "transport_used": {
      "type": "choice",
      "choice": "webfetch",
      "probabilities": { "webfetch": 0.99, "zinc": 0.006, "mock": 0.004 },
      "confidence": 0.99
    },
    "browser_readiness": {
      "type": "score",
      "score": 2.95,
      "legend": {
        "0": "Not supported",
        "1": "Requires custom proxy",
        "2": "Works with manual setup",
        "3": "Works out-of-the-box via WebFetchPlugin"
      },
      "probabilities": { "0": 0.0, "1": 0.01, "2": 0.03, "3": 0.96 },
      "confidence": 0.96
    }
  },
  "usage": {
    "total_input_tokens": 172,
    "input_tokens_by_modality": [{ "modality": "text", "tokens": 172 }],
    "total_output_tokens": 0,
    "total_tokens": 172
  }
}'.
	^ self wasmBrowserExampleWithClient: client
]

{ #category : 'examples - live' }
GeminiDecisionsExamples class >> wasmBrowserExampleWithClient: aClient [

	| rubric |
	rubric := GeminiDecisionRubric new
		          yesNo: #runs_in_wasm
		          instructions: 'Is this Pharo image running inside WebAssembly with WebFetchPlugin?';
		          yesNo: #cors_direct
		          instructions: 'Does Gemini Decisions API allow direct browser CORS POST?';
		          choose: #transport_used
		          instructions: 'Which AIHttpTransport handled this request?'
		          criteria: {
				          (#webfetch -> 'AIWebFetchHttpTransport via WebFetchPlugin + browser fetch().').
				          (#zinc -> 'AIZnHttpTransport via native TCP sockets.').
				          (#mock -> 'Offline AIBlockHttpTransport.') };
		          score: #browser_readiness
		          instructions: 'How ready is ai.st for browser WebAssembly workflows?'
		          rubric: #(
			          'Not supported'
			          'Requires custom proxy'
			          'Works with manual setup'
			          'Works out-of-the-box via WebFetchPlugin' );
		          yourself.
	^ aClient
		  evaluate: rubric
		  on:
			  'Pharo 15 Batteries in Chromium WebAssembly (WebFetch availability = #ready, transport = AIWebFetchHttpTransport).'
]

{ #category : 'examples' }
GeminiDecisionsExamples class >> yesNoExample [
	<example>
	| client |
	client := self offlineClientReturningJson:
		          '{"answers":{"is_defect":{"type":"noul","noul":0.03,"confidence":0.97}},"usage":{"total_input_tokens":86,"input_tokens_by_modality":[{"modality":"text","tokens":86}],"total_output_tokens":0,"total_tokens":86}}'.
	^ self yesNoExampleWithClient: client
]

{ #category : 'examples - live' }
GeminiDecisionsExamples class >> yesNoExampleWithClient: aClient [

	| rubric result |
	rubric := GeminiDecisionRubric new
		          yesNo: #is_defect
		          instructions: 'Is the customer reporting a product defect?'
		          trueDescription: 'The product itself is broken or faulty.'
		          falseDescription: 'Preference, sizing, shipping, or pricing complaint.';
		          yourself.
	result := aClient
		          evaluate: rubric
		          on: 'Customer returned the sweater because they preferred green over blue.'.
	^ result at: #is_defect
]
