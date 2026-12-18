Extension { #name : 'GeminiDecisionResponse' }

{ #category : '*AI-Gemini-Decisions-UI' }
GeminiDecisionResponse >> inspectionAnswers: aBuilder [

	<inspectorPresentationOrder: 0 title: 'Decisions'>
	| table |
	table := aBuilder newTable.
	table
		addColumn: (SpStringTableColumn
				 title: 'Question'
				 evaluated: [ :answer | answer questionKey ]);
		addColumn: ((SpStringTableColumn
				 title: 'Type'
				 evaluated: [ :answer | answer typeName ]) width: 64);
		addColumn: (SpStringTableColumn
				 title: 'Answer'
				 evaluated: [ :answer | answer summaryText ]);
		addColumn: ((SpStringTableColumn
				 title: 'Confidence'
				 evaluated: [ :answer |
					 GeminiDecisionBarRenderer percentStringFor: answer confidence ]) width: 88);
		addColumn: ((SpImageTableColumn
				 title: 'Bar'
				 evaluated: [ :answer |
					 GeminiDecisionBarRenderer barFormFor: answer confidence ]) width: 136);
		items: answers values.
	^ table
]
