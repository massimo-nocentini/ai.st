"
I am a reusable, composable batch of 1 to 1,000 typed Gemini Decisions API questions (`noul`, `choice`, `score`) evaluated in a single forward pass against a shared multimodal input.

Example:
```smalltalk
rubric := GeminiDecisionRubric new
	yesNo: #is_damaged instructions: 'Did the item arrive damaged?';
	choose: #queue instructions: 'Which support queue?' criteria: {
		#billing      -> 'Payment, invoice, or refund questions.'.
		#replacements -> 'Damaged, missing, or wrong items.'.
		#general      -> 'Product questions and account updates.' };
	score: #urgency instructions: 'Customer urgency' rubric: #(
		'Routine question'
		'Needs timely follow-up'
		'Blocking or time-critical' );
	yourself.
```
"
Class {
	#name : 'GeminiDecisionRubric',
	#superclass : 'Object',
	#instVars : [
		'questions'
	],
	#category : 'AI-Gemini-Decisions-Questions',
	#package : 'AI-Gemini-Decisions',
	#tag : 'Questions'
}

{ #category : 'adding' }
GeminiDecisionRubric >> addQuestion: aGeminiDecisionQuestion [

	aGeminiDecisionQuestion validate.
	questions at: aGeminiDecisionQuestion key put: aGeminiDecisionQuestion.
	^ aGeminiDecisionQuestion
]

{ #category : 'converting' }
GeminiDecisionRubric >> asJsonDictionary [

	| dict |
	self validate.
	dict := OrderedDictionary new.
	questions keysAndValuesDo: [ :k :question |
		dict at: k put: question asJsonDictionary ].
	^ dict
]

{ #category : 'dsl' }
GeminiDecisionRubric >> choose: aKey instructions: aString criteria: aCriteria [

	self addQuestion: (GeminiChoiceQuestion
			 key: aKey
			 instructions: aString
			 criteria: aCriteria)
]

{ #category : 'testing' }
GeminiDecisionRubric >> includesKey: aKey [

	^ questions includesKey: aKey asString
]

{ #category : 'initialization' }
GeminiDecisionRubric >> initialize [

	super initialize.
	questions := OrderedDictionary new
]

{ #category : 'testing' }
GeminiDecisionRubric >> isEmpty [

	^ questions isEmpty
]

{ #category : 'accessing' }
GeminiDecisionRubric >> keys [

	^ questions keys
]

{ #category : 'composing' }
GeminiDecisionRubric >> mergedWith: anotherRubric [
	"Return a new rubric containing all questions from me followed by all questions from anotherRubric (later keys override earlier ones)."

	| combined |
	combined := self class new.
	questions valuesDo: [ :q | combined addQuestion: q ].
	anotherRubric questions valuesDo: [ :q | combined addQuestion: q ].
	^ combined
]

{ #category : 'printing' }
GeminiDecisionRubric >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		print: questions size;
		nextPutAll: ' questions)'
]

{ #category : 'accessing' }
GeminiDecisionRubric >> questionAt: aKey [

	^ questions at: aKey asString
]

{ #category : 'accessing' }
GeminiDecisionRubric >> questionAt: aKey ifAbsent: aBlock [

	^ questions at: aKey asString ifAbsent: aBlock
]

{ #category : 'accessing' }
GeminiDecisionRubric >> questions [

	^ questions
]

{ #category : 'removing' }
GeminiDecisionRubric >> removeQuestionAt: aKey [

	^ questions removeKey: aKey asString
]

{ #category : 'dsl' }
GeminiDecisionRubric >> score: aKey instructions: aString criteria: aLevelCollection [

	self addQuestion: (GeminiScoreQuestion
			 key: aKey
			 instructions: aString
			 criteria: aLevelCollection)
]

{ #category : 'dsl' }
GeminiDecisionRubric >> score: aKey instructions: aString rubric: aLevelCollection [

	self score: aKey instructions: aString criteria: aLevelCollection
]

{ #category : 'accessing' }
GeminiDecisionRubric >> size [

	^ questions size
]

{ #category : 'validating' }
GeminiDecisionRubric >> validate [

	(questions size between: 1 and: 1000) ifFalse: [
		AIValidationError signal:
			'GeminiDecisionRubric requires between 1 and 1,000 questions (got '
			, questions size printString , ').' ].
	questions valuesDo: [ :question | question validate ]
]

{ #category : 'dsl' }
GeminiDecisionRubric >> yesNo: aKey instructions: aString [

	self addQuestion: (GeminiYesNoQuestion key: aKey instructions: aString)
]

{ #category : 'dsl' }
GeminiDecisionRubric >> yesNo: aKey instructions: aString trueDescription: trueDesc falseDescription: falseDesc [

	self addQuestion: (GeminiYesNoQuestion
			 key: aKey
			 instructions: aString
			 trueDescription: trueDesc
			 falseDescription: falseDesc)
]
