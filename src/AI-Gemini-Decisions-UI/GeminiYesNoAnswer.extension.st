Extension { #name : 'GeminiYesNoAnswer' }

{ #category : '*AI-Gemini-Decisions-UI' }
GeminiYesNoAnswer >> inspectionDecision: aBuilder [

	<inspectorPresentationOrder: 0 title: 'Probability'>
	| table rows |
	rows := {
		        ('Yes' -> self probabilityYes).
		        ('No' -> self probabilityNo).
		        ('Confidence' -> self confidence) }.
	table := aBuilder newTable.
	table
		addColumn: (SpStringTableColumn
				 title: 'Outcome'
				 evaluated: [ :assoc | assoc key ]);
		addColumn: (SpStringTableColumn
				 title: 'Probability'
				 evaluated: [ :assoc |
					 GeminiDecisionBarRenderer percentStringFor: assoc value ]);
		addColumn: (SpImageTableColumn
				 title: 'Bar'
				 evaluated: [ :assoc |
					 GeminiDecisionBarRenderer barFormFor: assoc value ]);
		items: rows.
	^ table
]
