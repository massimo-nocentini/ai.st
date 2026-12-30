Extension { #name : 'GeminiChatTurn' }

{ #category : '*AI-Gemini-Chat-UI' }
GeminiChatTurn >> inspectionConversation: aBuilder [

	<inspectorPresentationOrder: 10 title: 'Conversation'>
	| rows table |
	rows := OrderedCollection new.
	userMessage ifNotNil: [
		rows add: (OrderedDictionary new
				 at: #status put: #user;
				 at: #label put: 'User';
				 at: #text put: userMessage text;
				 yourself) ].
	self thoughtText ifNotEmpty: [ :thoughts |
		rows add: (OrderedDictionary new
				 at: #status put: #think;
				 at: #label put: 'Thought Summary';
				 at: #text put: thoughts;
				 yourself) ].
	finalMessage ifNotNil: [
		rows add: (OrderedDictionary new
				 at: #status put: (isCancelled ifTrue: [ #cancelled ] ifFalse: [ #model ]);
				 at: #label put: 'Gemini (' , (finishReason ifNil: [ 'STOP' ]) , ')';
				 at: #text put: self text;
				 yourself) ].
	table := aBuilder newTable.
	table
		addColumn: ((SpImageTableColumn
				 title: 'Badge'
				 evaluated: [ :r |
					 GeminiChatStatusPillRenderer pillFormForStatus: (r at: #status) ])
				 width: 68);
		addColumn: ((SpStringTableColumn
				 title: 'Part'
				 evaluated: [ :r | r at: #label ]) width: 150);
		addColumn: (SpStringTableColumn
				 title: 'Content'
				 evaluated: [ :r | r at: #text ]);
		items: rows.
	^ table
]

{ #category : '*AI-Gemini-Chat-UI' }
GeminiChatTurn >> inspectionToolCalls: aBuilder [

	<inspectorPresentationOrder: 20 title: 'Tool Calls'>
	| rows table |
	rows := OrderedCollection new.
	1 to: (toolCalls size min: toolResults size) do: [ :i |
		rows add: (toolCalls at: i) -> (toolResults at: i) ].
	table := aBuilder newTable.
	table
		addColumn: ((SpImageTableColumn
				 title: 'Status'
				 evaluated: [ :assoc |
					 GeminiChatStatusPillRenderer pillFormForToolResult: assoc value ])
				 width: 68);
		addColumn: ((SpStringTableColumn
				 title: 'Tool'
				 evaluated: [ :assoc | assoc key toolName ]) width: 170);
		addColumn: ((SpStringTableColumn
				 title: 'Time'
				 evaluated: [ :assoc |
					 assoc value durationMilliseconds printString , ' ms' ]) width: 76);
		addColumn: (SpStringTableColumn
				 title: 'Summary'
				 evaluated: [ :assoc | assoc value summaryText ]);
		items: rows.
	^ table
]
