"
I perform single-request batched top-K semantic reranking using the Gemini Decisions API.
Instead of issuing K sequential HTTP requests, I place all candidates (up to 1,000) into one shared input and ask K parallel `score` questions in a single forward pass — ideal for reranking top-K `fzf.st` matches, issues, or documents in ~200 ms with zero output tokens.

Example:
```smalltalk
ranked := GeminiDecisionsClient default reranker
	rank: topCandidates
	query: 'fuzzy string matching'
	using: [ :each | each printString ].
```
"
Class {
	#name : 'GeminiDecisionReranker',
	#superclass : 'Object',
	#instVars : [
		'client',
		'defaultRubric'
	],
	#category : 'AI-Gemini-Decisions-Client',
	#package : 'AI-Gemini-Decisions',
	#tag : 'Client'
}

{ #category : 'constants' }
GeminiDecisionReranker class >> defaultRelevanceRubric [

	^ #( 'Not relevant to the query.'
	     'Tangentially related to the query.'
	     'Moderately relevant to the query.'
	     'Highly relevant direct match for the query.' )
]

{ #category : 'instance creation' }
GeminiDecisionReranker class >> on: aGeminiDecisionsClient [

	^ self new
		  client: aGeminiDecisionsClient;
		  yourself
]

{ #category : 'accessing' }
GeminiDecisionReranker >> client [

	^ client
]

{ #category : 'accessing' }
GeminiDecisionReranker >> client: aGeminiDecisionsClient [

	client := aGeminiDecisionsClient
]

{ #category : 'accessing' }
GeminiDecisionReranker >> defaultRubric [

	^ defaultRubric
]

{ #category : 'accessing' }
GeminiDecisionReranker >> defaultRubric: aLevelCollection [

	defaultRubric := aLevelCollection asArray
]

{ #category : 'initialization' }
GeminiDecisionReranker >> initialize [

	super initialize.
	defaultRubric := self class defaultRelevanceRubric
]

{ #category : 'ranking' }
GeminiDecisionReranker >> rank: aCollection instructionsBlock: anInstructionsBlock rubric: aLevelCollection using: aTextBlock [

	| items builder rubric response ranked |
	items := aCollection asArray.
	items isEmpty ifTrue: [ ^ #(  ) ].
	items size > 1000 ifTrue: [
		AIValidationError signal:
			'Single-pass Decisions API reranking supports at most 1,000 candidates (got '
			, items size printString , ').' ].
	builder := AIInputBuilder new.
	rubric := GeminiDecisionRubric new.
	items withIndexDo: [ :candidate :index |
		| label key text encodedText |
		label := 'Candidate ' , index printString.
		key := 'candidate_' , index printString.
		text := (aTextBlock value: candidate) asString.
		encodedText := AIJsonCodec default encode: text.
		builder line: '[' , label , '] ' , encodedText.
		rubric
			score: key
			instructions: (anInstructionsBlock cull: label cull: index cull: candidate)
			rubric: aLevelCollection ].
	response := client evaluate: rubric on: builder.
	ranked := items withIndexCollect: [ :candidate :index |
		          GeminiRankedCandidate
			          candidate: candidate
			          originalIndex: index
			          answer: (response at: 'candidate_' , index printString) ].
	ranked sort: [ :a :b |
		a score = b score
			ifTrue: [
				a confidence = b confidence
					ifTrue: [ a originalIndex < b originalIndex ]
					ifFalse: [ a confidence > b confidence ] ]
			ifFalse: [ a score > b score ] ].
	ranked withIndexDo: [ :each :rankIndex | each rank: rankIndex ].
	^ ranked
]

{ #category : 'ranking' }
GeminiDecisionReranker >> rank: aCollection query: aQueryString rubric: aLevelCollection using: aTextBlock [

	(aQueryString isNil or: [ aQueryString isEmpty ]) ifTrue: [
		AIValidationError signal: 'Reranker query must not be empty.' ].
	^ self
		  rank: aCollection
		  instructionsBlock: [ :label |
			  'How relevant is [' , label , '] to the query: ' , aQueryString , '?' ]
		  rubric: aLevelCollection
		  using: aTextBlock
]

{ #category : 'ranking' }
GeminiDecisionReranker >> rank: aCollection query: aQueryString using: aTextBlock [

	^ self
		  rank: aCollection
		  query: aQueryString
		  rubric: defaultRubric
		  using: aTextBlock
]
