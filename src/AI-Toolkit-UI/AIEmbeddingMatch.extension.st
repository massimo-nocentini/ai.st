Extension { #name : 'AIEmbeddingMatch' }

{ #category : '*AI-Toolkit-UI' }
AIEmbeddingMatch >> inspectionSimilarity: aBuilder [

	<inspectorPresentationOrder: 0 title: 'Similarity'>
	| rows table emptyForm |
	emptyForm := Form extent: 1 @ 1 depth: 32.
	rows := OrderedCollection new.
	rows add: { 'Rank'. rank printString. nil }.
	rows add: { 'Key'. (self key ifNil: [ '' ]). nil }.
	rows add: {
			'Score'.
			((score ifNil: [ 0.0 ]) printShowingDecimalPlaces: 4).
			self displayProbability }.
	denseScore ifNotNil: [
		rows add: {
				'Dense Cosine'.
				(denseScore printShowingDecimalPlaces: 4).
				((denseScore asFloat max: 0.0) min: 1.0) } ].
	lexicalRank ifNotNil: [
		rows add: { 'FTS5 BM25 Rank'. '#' , lexicalRank printString. nil } ].
	rerankAnswer ifNotNil: [
		rows add: {
				'Rerank Confidence'.
				(GeminiDecisionBarRenderer percentStringFor: rerankAnswer confidence).
				rerankAnswer confidence } ].
	rows add: { 'Text'. (self text ifNil: [ '' ]). nil }.
	table := aBuilder newTable.
	table
		addColumn: ((SpStringTableColumn title: 'Field' evaluated: #first) width: 145);
		addColumn: (SpStringTableColumn title: 'Value' evaluated: #second);
		addColumn: ((SpImageTableColumn
				 title: 'Bar'
				 evaluated: [ :row |
					 row third
						 ifNil: [ emptyForm ]
						 ifNotNil: [ :p | GeminiDecisionBarRenderer barFormFor: p ] ]) width: 136);
		items: rows.
	^ table
]
