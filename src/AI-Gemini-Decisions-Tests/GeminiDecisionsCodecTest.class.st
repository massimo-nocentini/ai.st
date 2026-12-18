Class {
	#name : 'GeminiDecisionsCodecTest',
	#superclass : 'TestCase',
	#category : 'AI-Gemini-Decisions-Tests',
	#package : 'AI-Gemini-Decisions-Tests'
}

{ #category : 'tests' }
GeminiDecisionsCodecTest >> testDecodeDecision2FullZeroToOneNoulRange [
	"Gemini Decision 2 returns noul probabilities across the full [0, 1] range (e.g. 0.004, 0.997, 0.0, 1.0)."

	| codec httpResp resp |
	codec := GeminiDecisionsCodec new.
	httpResp := AIHttpResponse ok:
		            '{"answers":{"low":{"type":"noul","noul":0.004,"confidence":0.996},"high":{"type":"noul","noul":0.997,"confidence":0.997},"zero":{"type":"noul","noul":0.0,"confidence":1.0},"one":{"type":"noul","noul":1.0,"confidence":1.0}}}'.
	resp := codec
		        decodeHttpResponse: httpResp
		        model: 'gemini-decision-2'
		        jsonCodec: AIJsonCodec default.
	self assert: ((resp at: #low) probability closeTo: 0.004).
	self assert: ((resp at: #high) probability closeTo: 0.997).
	self assert: (resp at: #zero) probability equals: 0.0.
	self assert: (resp at: #one) probability equals: 1.0
]

{ #category : 'tests' }
GeminiDecisionsCodecTest >> testDecodeMultiQuestionOfficialFixture [

	| codec fixtureJson resp defect action churn |
	codec := GeminiDecisionsCodec new.
	fixtureJson := '{
  "answers": {
    "is_defect": { "type": "noul", "noul": 0.94, "confidence": 0.94 },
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
      "score": 2.99,
      "legend": {
        "0": "No churn signal",
        "1": "Mild frustration",
        "2": "Mentions alternatives",
        "3": "Threatens to cancel"
      },
      "probabilities": { "0": 0.0, "1": 0.0, "2": 0.01, "3": 0.99 },
      "confidence": 0.99
    }
  },
  "usage": {
    "total_input_tokens": 324,
    "input_tokens_by_modality": [{ "modality": "text", "tokens": 324 }],
    "total_output_tokens": 0,
    "total_tokens": 324
  }
}'.
	resp := codec
		        decodeHttpResponse: (AIHttpResponse ok: fixtureJson)
		        model: 'gemini-decision-2'
		        jsonCodec: AIJsonCodec default.

	self assert: resp size equals: 3.
	self assert: resp usage totalInputTokens equals: 324.
	self assert: resp usage totalOutputTokens equals: 0.

	defect := resp at: #is_defect.
	self assert: defect isYesNo.
	self assert: (defect probability closeTo: 0.94).
	self assert: (defect probabilityNo closeTo: 0.06).

	action := resp at: #next_action.
	self assert: action isChoice.
	self assert: action choice equals: 'human_escalation'.
	self assert: action choiceSymbol equals: #human_escalation.
	self assert: ((action probabilityOf: #replacement_shipment) closeTo: 0.18).
	self assert: action rankedChoices first key equals: 'human_escalation'.

	churn := resp at: #churn_risk.
	self assert: churn isScore.
	self assert: (churn score closeTo: 2.99).
	self assert: churn bestLevelIndex equals: 3.
	self assert: churn bestLevelDescription equals: 'Threatens to cancel'.
	self assert: (churn normalizedScore closeTo: 2.99 / 3.0)
]

{ #category : 'tests' }
GeminiDecisionsCodecTest >> testDecodeSafetyAndHttpErrors [

	| codec safetyResp rateResp |
	codec := GeminiDecisionsCodec new.
	safetyResp := AIHttpResponse
		              statusCode: 400
		              body:
			              '{"error":{"code":"safety","message":"Request blocked due to safety violations."}}'.
	[
	codec
		decodeHttpResponse: safetyResp
		model: 'gemini-decision-2'
		jsonCodec: AIJsonCodec default.
	self fail: 'Expected AISafetyError' ]
		on: AISafetyError
		do: [ :ex |
			self assert: ex statusCode equals: 400.
			self assert: ex apiErrorCode equals: 'safety'.
			self assert: ex isSafetyBlock ].

	rateResp := AIHttpResponse
		            statusCode: 429
		            body: '{"error":{"code":"resource_exhausted","message":"Quota exceeded"}}'.
	[
	codec
		decodeHttpResponse: rateResp
		model: 'gemini-decision-2'
		jsonCodec: AIJsonCodec default.
	self fail: 'Expected AIHttpError' ]
		on: AIHttpError
		do: [ :ex |
			self assert: ex statusCode equals: 429.
			self assert: ex isRateLimited.
			self deny: ex isSafetyBlock ].

	"Standard Google RPC shape with details[].reason = SAFETY"
	self
		should: [
			codec
				decodeHttpResponse: (AIHttpResponse
						 statusCode: 400
						 body: '{"error":{"code":400,"status":"INVALID_ARGUMENT","message":"Blocked","details":[{"reason":"SAFETY"}]}}')
				model: 'gemini-decision-2'
				jsonCodec: AIJsonCodec default ]
		raise: AISafetyError
]

{ #category : 'tests' }
GeminiDecisionsCodecTest >> testDecodePromptFeedbackBlockAndMissingOrNullAnswers [

	| codec rubric |
	codec := GeminiDecisionsCodec new.
	rubric := GeminiDecisionRubric new
		          yesNo: #first_q instructions: 'First?';
		          yesNo: #second_q instructions: 'Second?';
		          yourself.

	"HTTP 200 prompt_feedback.block_reason signals AISafetyError"
	self
		should: [
			codec
				decodeHttpResponse: (AIHttpResponse ok:
						 '{"answers":{},"prompt_feedback":{"block_reason":"prohibited_content"}}')
				model: 'gemini-decision-2'
				rubric: rubric
				jsonCodec: AIJsonCodec default ]
		raise: AISafetyError.

	"Missing answer key signals AIResponseFormatError"
	self
		should: [
			codec
				decodeHttpResponse: (AIHttpResponse ok:
						 '{"answers":{"first_q":{"type":"noul","noul":0.9,"confidence":0.9}}}')
				model: 'gemini-decision-2'
				rubric: rubric
				jsonCodec: AIJsonCodec default ]
		raise: AIResponseFormatError.

	"JSON null numeric value signals AIResponseFormatError rather than MNU"
	self
		should: [
			codec
				decodeHttpResponse: (AIHttpResponse ok:
						 '{"answers":{"first_q":{"type":"noul","noul":null,"confidence":0.9},"second_q":{"type":"noul","noul":0.5,"confidence":0.5}}}')
				model: 'gemini-decision-2'
				rubric: rubric
				jsonCodec: AIJsonCodec default ]
		raise: AIResponseFormatError.

	"Raw OrderedDictionary input is rejected (must serialize via AITextContent json:)"
	self
		should: [
			codec encodeInput: (OrderedDictionary new
					 at: 'id' put: 1;
					 yourself) ]
		raise: AIValidationError
]

{ #category : 'tests' }
GeminiDecisionsCodecTest >> testDecodePreservesRubricQuestionOrder [

	| codec rubric resp |
	codec := GeminiDecisionsCodec new.
	rubric := GeminiDecisionRubric new
		          yesNo: #z_first instructions: 'Z?';
		          yesNo: #a_second instructions: 'A?';
		          yesNo: #m_third instructions: 'M?';
		          yourself.
	resp := codec
		        decodeHttpResponse: (AIHttpResponse ok:
				         '{"answers":{"a_second":{"type":"noul","noul":0.2,"confidence":0.8},"m_third":{"type":"noul","noul":0.5,"confidence":0.5},"z_first":{"type":"noul","noul":0.9,"confidence":0.9}}}')
		        model: 'gemini-decision-2'
		        rubric: rubric
		        jsonCodec: AIJsonCodec default.
	self assert: resp keys asArray equals: #( 'z_first' 'a_second' 'm_third' )
]

{ #category : 'tests' }
GeminiDecisionsCodecTest >> testEncodeRequestMatchesOfficialWireSchema [

	| codec rubric payload qDict noulCriteria |
	codec := GeminiDecisionsCodec new.
	rubric := GeminiDecisionRubric new
		          yesNo: #is_defect
		          instructions: 'Is the customer reporting a product defect?'
		          trueDescription: 'The product itself is broken or faulty.'
		          falseDescription: 'Preference, sizing, shipping, or pricing complaint.';
		          choose: #department instructions: 'Which department?' criteria: {
				          #billing -> 'Payments and refunds.'.
				          #other -> '' };
		          score: #severity
		          instructions: 'How severe?'
		          rubric: #( 'Cosmetic' 'Workaround available' 'Fully blocked' );
		          yourself.
	payload := codec
		           encodeRequestForModel: 'gemini-decision-2'
		           input: 'Customer returned the sweater.'
		           rubric: rubric.
	self assert: (payload at: 'model') equals: 'gemini-decision-2'.
	self assert: (payload at: 'input') equals: 'Customer returned the sweater.'.
	qDict := payload at: 'questions'.
	self assert: ((qDict at: 'is_defect') at: 'type') equals: 'noul'.
	noulCriteria := (qDict at: 'is_defect') at: 'criteria'.
	self
		assert: (noulCriteria at: 'true_description')
		equals: 'The product itself is broken or faulty.'.
	self
		assert: (noulCriteria at: 'false_description')
		equals: 'Preference, sizing, shipping, or pricing complaint.'.
	self assert: ((qDict at: 'department') at: 'type') equals: 'choice'.
	self assert: (((qDict at: 'department') at: 'criteria') at: 'other') equals: ''.
	self assert: ((qDict at: 'severity') at: 'type') equals: 'score'.
	self
		assert: ((qDict at: 'severity') at: 'criteria')
		equals: #( 'Cosmetic' 'Workaround available' 'Fully blocked' )
]
