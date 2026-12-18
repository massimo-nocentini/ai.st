Class {
	#name : 'GeminiDecisionRubricTest',
	#superclass : 'TestCase',
	#category : 'AI-Gemini-Decisions-Tests',
	#package : 'AI-Gemini-Decisions-Tests'
}

{ #category : 'tests' }
GeminiDecisionRubricTest >> testChoiceOptionKeyValidationRules [

	self
		should: [
			GeminiDecisionRubric new
				choose: #q
				instructions: 'Pick one'
				criteria: {
						' leading' -> 'bad'.
						'ok' -> 'good' } ]
		raise: AIValidationError.
	self
		should: [
			GeminiDecisionRubric new
				choose: #q
				instructions: 'Pick one'
				criteria: {
						'trailing ' -> 'bad'.
						'ok' -> 'good' } ]
		raise: AIValidationError.
	self
		should: [
			GeminiDecisionRubric new
				choose: #q
				instructions: 'Pick one'
				criteria: {
						('bad' , String tab , 'key') -> 'ctrl'.
						'ok' -> 'good' } ]
		raise: AIValidationError.
	"Internal ASCII spaces and empty descriptions ARE explicitly allowed by the API"
	self
		shouldnt: [
			GeminiDecisionRubric new
				choose: #q
				instructions: 'Pick one'
				criteria: {
						'option one' -> ''.
						'option two' -> 'desc' } ]
		raise: AIValidationError
]

{ #category : 'tests' }
GeminiDecisionRubricTest >> testChoiceAcceptsOrderedDictionaryCriteria [

	| ordered rubric q |
	ordered := OrderedDictionary new
		           at: 'billing' put: 'Payments and refunds.';
		           at: 'shipping' put: 'Delivery and tracking.';
		           yourself.
	rubric := GeminiDecisionRubric new
		          choose: #dept instructions: 'Which dept?' criteria: ordered;
		          yourself.
	q := rubric questionAt: #dept.
	self assert: q criteria keys asArray equals: #( 'billing' 'shipping' ).
	self assert: (q criteria at: 'billing') equals: 'Payments and refunds.'
]

{ #category : 'tests' }
GeminiDecisionRubricTest >> testFluentDslAndMerging [

	| r1 r2 merged |
	r1 := GeminiDecisionRubric new
		      yesNo: #is_damaged instructions: 'Did the item arrive damaged?';
		      choose: #queue instructions: 'Which support queue?' criteria: {
				      #billing -> 'Payment questions.'.
				      #replacements -> 'Damaged or missing items.'.
				      #other -> '' };
		      yourself.
	r2 := GeminiDecisionRubric new
		      score: #urgency
		      instructions: 'Customer urgency'
		      rubric: #( 'Routine' 'Timely' 'Critical' );
		      yourself.
	merged := r1 mergedWith: r2.
	self assert: merged size equals: 3.
	self assert: merged keys asArray equals: #( 'is_damaged' 'queue' 'urgency' ).
	self assert: (merged questionAt: #is_damaged) typeName equals: 'noul'.
	self assert: (merged questionAt: #queue) typeName equals: 'choice'.
	self assert: (merged questionAt: #urgency) typeName equals: 'score'
]

{ #category : 'tests' }
GeminiDecisionRubricTest >> testQuestionCountAndCardinalityBounds [

	| emptyRubric |
	emptyRubric := GeminiDecisionRubric new.
	self should: [ emptyRubric validate ] raise: AIValidationError.

	self
		should: [
			GeminiDecisionRubric new
				choose: #only_one
				instructions: 'Pick'
				criteria: { #a -> 'only one option' } ]
		raise: AIValidationError.

	self
		should: [
			GeminiDecisionRubric new
				score: #too_few
				instructions: 'Rate'
				rubric: #( 'single level' ) ]
		raise: AIValidationError.

	self
		should: [
			GeminiDecisionRubric new
				score: #blank_level
				instructions: 'Rate'
				rubric: #( 'Low' '' 'High' ) ]
		raise: AIValidationError
]

{ #category : 'tests' }
GeminiDecisionRubricTest >> testQuestionKeyValidationRules [

	self
		should: [ GeminiDecisionRubric new yesNo: '' instructions: 'Valid?' ]
		raise: AIValidationError.
	self
		should: [ GeminiDecisionRubric new yesNo: 'bad space' instructions: 'Valid?' ]
		raise: AIValidationError.
	self
		should: [ GeminiDecisionRubric new yesNo: 'bad.dot' instructions: 'Valid?' ]
		raise: AIValidationError.
	self
		should: [
			GeminiDecisionRubric new
				yesNo: (String new: 65 withAll: $a)
				instructions: 'Valid?' ]
		raise: AIValidationError.
	self
		shouldnt: [
			GeminiDecisionRubric new
				yesNo: 'valid_Key-01'
				instructions: 'Valid?' ]
		raise: AIValidationError
]

{ #category : 'tests' }
GeminiDecisionRubricTest >> testQuestionInstructionsRejectMediaBlocks [

	| img |
	img := AIImageContent pngBytes: #[ 1 2 3 ].
	self
		should: [
			GeminiDecisionRubric new
				addQuestion: (GeminiYesNoQuestion key: 'q' instructions: { img }) ]
		raise: AIValidationError
]
