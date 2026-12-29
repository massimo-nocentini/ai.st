Extension { #name : 'GeminiStructuredResponse' }

{ #category : '*AI-Toolkit-UI' }
GeminiStructuredResponse >> inspectionExtractedData: aBuilder [

	<inspectorPresentationOrder: 0 title: 'Extracted Data'>
	| rows table |
	rows := OrderedCollection new.
	data isDictionary
		ifTrue: [
			data keysAndValuesDo: [ :k :v |
				rows add: k asString -> v printString ] ]
		ifFalse: [
			(data isCollection and: [ data isString not ])
				ifTrue: [
					data withIndexDo: [ :v :idx |
						rows add: '[' , idx printString , ']' -> v printString ] ]
				ifFalse: [ rows add: 'value' -> data printString ] ].
	table := aBuilder newTable.
	table
		addColumn: ((SpStringTableColumn title: 'Property' evaluated: #key) width: 160);
		addColumn: (SpStringTableColumn title: 'Value' evaluated: #value);
		items: rows.
	^ table
]
