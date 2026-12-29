Extension { #name : 'AIMemoryEmbeddingStore' }

{ #category : '*AI-Toolkit-UI' }
AIMemoryEmbeddingStore >> inspectionEntries: aBuilder [

	<inspectorPresentationOrder: 0 title: 'Embeddings'>
	| table |
	table := aBuilder newTable.
	table
		addColumn: ((SpStringTableColumn
				 title: 'Key'
				 evaluated: [ :e | e key ]) width: 160);
		addColumn: ((SpStringTableColumn
				 title: 'Model'
				 evaluated: [ :e | e model ifNil: [ '' ] ]) width: 160);
		addColumn: ((SpStringTableColumn
				 title: 'Dim'
				 evaluated: [ :e | e dimension printString ]) width: 60);
		addColumn: (SpStringTableColumn
				 title: 'Text'
				 evaluated: [ :e |
					 | txt |
					 txt := e text ifNil: [ '' ].
					 txt size > 120 ifTrue: [ (txt first: 120) , '...' ] ifFalse: [ txt ] ]);
		items: self entries.
	^ table
]
