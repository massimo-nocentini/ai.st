Class {
	#name : 'AIToolkitUITest',
	#superclass : 'TestCase',
	#category : 'AI-Toolkit-UI-Tests',
	#package : 'AI-Toolkit-UI-Tests'
}

{ #category : 'tests' }
AIToolkitUITest >> testEmbeddingAndStructuredInspectorPresentationsBuildCleanly [

	| store matches match structResp builder p1 p2 p3 |
	store := AIMemoryEmbeddingStore new.
	store putKey: 'doc1' text: 'Spur64 PIC layout' vector: #( 1.0 0.0 0.0 ).
	matches := store nearestToVector: #( 1.0 0.0 0.0 ) top: 1.
	match := matches first.
	structResp := GeminiStructuredResponse new
		              model: 'gemini-3.5-flash-lite';
		              data: (OrderedDictionary new
				               at: 'subsystem' put: 'MatrixVM';
				               at: 'severity' put: 'high';
				               yourself);
		              yourself.

	builder := SpPresenter new.
	p1 := store inspectionEntries: builder.
	p2 := match inspectionSimilarity: builder.
	p3 := structResp inspectionExtractedData: builder.
	self assert: p1 notNil.
	self assert: p2 notNil.
	self assert: p3 notNil
]
