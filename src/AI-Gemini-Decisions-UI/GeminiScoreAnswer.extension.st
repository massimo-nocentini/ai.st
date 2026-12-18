Extension { #name : 'GeminiScoreAnswer' }

{ #category : '*AI-Gemini-Decisions-UI' }
GeminiScoreAnswer >> inspectionRubric: aBuilder [

	<inspectorPresentationOrder: 0 title: 'Rubric'>
	| table rows |
	rows := probabilities associations collect: [ :assoc |
		        {
			        assoc key.
			        (self descriptionAtLevel: assoc key).
			        assoc value } ].
	table := aBuilder newTable.
	table
		addColumn: ((SpStringTableColumn
				 title: 'Level'
				 evaluated: [ :row |
					 row first = self bestLevelIndex
						 ifTrue: [ '* ' , row first printString ]
						 ifFalse: [ '  ' , row first printString ] ]) width: 56);
		addColumn: (SpStringTableColumn
				 title: 'Description'
				 evaluated: [ :row | row second ]);
		addColumn: ((SpStringTableColumn
				 title: 'Probability'
				 evaluated: [ :row |
					 GeminiDecisionBarRenderer percentStringFor: row third ]) width: 88);
		addColumn: ((SpImageTableColumn
				 title: 'Bar'
				 evaluated: [ :row |
					 GeminiDecisionBarRenderer barFormFor: row third ]) width: 136);
		items: rows.
	^ table
]
