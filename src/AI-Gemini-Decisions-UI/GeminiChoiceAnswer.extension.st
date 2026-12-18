Extension { #name : 'GeminiChoiceAnswer' }

{ #category : '*AI-Gemini-Decisions-UI' }
GeminiChoiceAnswer >> inspectionDistribution: aBuilder [

	<inspectorPresentationOrder: 0 title: 'Distribution'>
	| table |
	table := aBuilder newTable.
	table
		addColumn: (SpStringTableColumn
				 title: 'Option'
				 evaluated: [ :assoc |
					 assoc key = choice
						 ifTrue: [ '* ' , assoc key ]
						 ifFalse: [ '  ' , assoc key ] ]);
		addColumn: (SpStringTableColumn
				 title: 'Probability'
				 evaluated: [ :assoc |
					 GeminiDecisionBarRenderer percentStringFor: assoc value ]);
		addColumn: (SpImageTableColumn
				 title: 'Bar'
				 evaluated: [ :assoc |
					 GeminiDecisionBarRenderer barFormFor: assoc value ]);
		items: self rankedChoices.
	^ table
]
