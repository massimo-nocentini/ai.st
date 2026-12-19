Class {
	#name : 'GeminiDecisionsUITest',
	#superclass : 'TestCase',
	#category : 'AI-Gemini-Decisions-UI-Tests',
	#package : 'AI-Gemini-Decisions-UI-Tests'
}

{ #category : 'tests' }
GeminiDecisionsUITest >> testBarRendererOutputsFormsAndPercentStrings [

	| form barStr |
	form := GeminiDecisionBarRenderer barFormFor: 0.85.
	self assert: (form isKindOf: Form).
	self assert: form extent equals: 120 @ 12.
	self assert: (GeminiDecisionBarRenderer percentStringFor: 0.854) equals: '85.4%'.
	barStr := GeminiDecisionBarRenderer barStringFor: 0.5 width: 10.
	self assert: barStr size equals: 10
]

{ #category : 'tests' }
GeminiDecisionsUITest >> testFormAndMorphEncodeToValidPngImageContent [

	| form img decodedBytes morph morphImg builder |
	form := Form extent: 16 @ 16 depth: 32.
	form fillColor: Color blue.
	img := form asAIImageContentWithResolution: 'low'.
	self assert: img typeName equals: 'image'.
	self assert: img mimeType equals: 'image/png'.
	self assert: img resolution equals: 'low'.
	decodedBytes := ZnBase64Encoder new decode: img data.
	"PNG magic header: 89 50 4E 47 0D 0A 1A 0A"
	self assert: (decodedBytes first: 8) equals: #[ 137 80 78 71 13 10 26 10 ].

	morph := Morph new
		         extent: 20 @ 12;
		         color: Color red;
		         yourself.
	morphImg := morph asAIImageContent.
	self assert: morphImg mimeType equals: 'image/png'.

	builder := AIInputBuilder build: [ :b |
		           b
			           text: 'Check this screenshot:';
			           form: form resolution: 'low';
			           morph: morph resolution: 'medium' ].
	self assert: builder size equals: 3
]

{ #category : 'tests' }
GeminiDecisionsUITest >> testInspectorPresentationsBuildWithoutError [

	| yesNo choice score resp presenter |
	yesNo := GeminiYesNoAnswer questionKey: 'damaged' probability: 0.95 confidence: 0.95.
	choice := GeminiChoiceAnswer
		          questionKey: 'queue'
		          choice: 'billing'
		          probabilities: (Dictionary newFrom: {
					           'billing' -> 0.9.
					           'other' -> 0.1 })
		          confidence: 0.9.
	score := GeminiScoreAnswer
		         questionKey: 'urgency'
		         score: 1.5
		         probabilities: (Dictionary newFrom: {
					          '0' -> 0.1.
					          '1' -> 0.3.
					          '2' -> 0.6 })
		         legend: (Dictionary newFrom: {
					          '0' -> 'Low'.
					          '1' -> 'Med'.
					          '2' -> 'High' })
		         confidence: 0.8.
	resp := GeminiDecisionResponse
		        answers: (OrderedDictionary new
				         at: 'damaged' put: yesNo;
				         at: 'queue' put: choice;
				         at: 'urgency' put: score;
				         yourself)
		        usage: AIUsage new
		        model: 'gemini-decision-2'
		        rawDictionary: Dictionary new.

	presenter := SpPresenter new.
	self assert: (resp inspectionAnswers: presenter) items size equals: 3.
	self assert: (yesNo inspectionDecision: presenter) items size equals: 3.
	self assert: (choice inspectionDistribution: presenter) items size equals: 2.
	self assert: (score inspectionRubric: presenter) items size equals: 3
]

{ #category : 'tests' }
GeminiDecisionsUITest >> testGalleryExamplesRunOfflineWithCalibratedAnswers [

	| aNoul aChoice aScore batch ranked rImg rPdf rAudio aVideo rWasm |
	aNoul := GeminiDecisionsExamples yesNoExample.
	self assert: aNoul isYes equals: false.
	self assert: (aNoul threshold: 0.85 ifTrue: [ #defect ] ifFalse: [ #standardReturn ] ifUncertain: [ #ask ])
		equals: #standardReturn.

	aChoice := GeminiDecisionsExamples choiceExample.
	self assert: aChoice choiceSymbol equals: #billing.
	self assert: aChoice confidence >= 0.95.

	aScore := GeminiDecisionsExamples scoreExample.
	self assert: aScore bestLevelIndex equals: 1.
	self assert: aScore normalizedScore equals: 0.56.

	batch := GeminiDecisionsExamples multiQuestionBatchExample.
	self assert: batch answers size equals: 6.
	self assert: (batch at: #next_action) choiceSymbol equals: #human_escalation.

	ranked := GeminiDecisionsExamples rerankerExample.
	self assert: ranked size equals: 5.
	self assert: (ranked first candidate includesSubstring: 'FzfMatcher').

	rImg := GeminiDecisionsExamples multimodalImageExample.
	self assert: (rImg at: #visible_damage) isYes.
	self assert: (rImg usage inputTokensForModality: 'image') equals: 258.

	rPdf := GeminiDecisionsExamples multimodalPdfExample.
	self assert: (rPdf at: #expense_category) choiceSymbol equals: #cloud_infrastructure.

	rAudio := GeminiDecisionsExamples multimodalAudioExample.
	self assert: (rAudio at: #mentions_launch) isYes.

	aVideo := GeminiDecisionsExamples multimodalVideoComparisonExample.
	self assert: aVideo choiceSymbol equals: #clip_a.

	rWasm := GeminiDecisionsExamples wasmBrowserExample.
	self assert: (rWasm at: #transport_used) choiceSymbol equals: #webfetch
]
