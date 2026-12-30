Extension { #name : 'GeminiChatSession' }

{ #category : '*AI-Gemini-Chat-UI' }
GeminiChatSession >> inspectionConversation: aBuilder [

	<inspectorPresentationOrder: 10 title: 'Conversation'>
	| rows table |
	rows := OrderedCollection new.
	history withIndexDo: [ :msg :idx |
		| status summary |
		status := msg isToolResponseMessage
			          ifTrue: [
				          (msg toolResults anySatisfy: #isError)
					          ifTrue: [ #error ]
					          ifFalse: [ #ok ] ]
			          ifFalse: [
				          msg isUserMessage
					          ifTrue: [ #user ]
					          ifFalse: [
						          msg hasToolCalls
							          ifTrue: [ #exec ]
							          ifFalse: [ #model ] ] ].
		summary := msg isToolResponseMessage
			           ifTrue: [
				           ', ' join: (msg toolResults collect: [ :r |
						            (r toolCall
							             ifNil: [ 'tool' ]
							             ifNotNil: [ :c | c toolName ]) , ': ' , r summaryText ]) ]
			           ifFalse: [
				           msg hasToolCalls
					           ifTrue: [
						           'Tool calls: '
						           , (', ' join: (msg toolCalls collect: #toolName))
						           , (msg text ifEmpty: [ '' ] ifNotEmpty: [ :t | ' | ' , t ]) ]
					           ifFalse: [ msg text ] ].
		rows add: (OrderedDictionary new
				 at: #index put: idx;
				 at: #status put: status;
				 at: #role put: msg role;
				 at: #summary put: summary;
				 yourself) ].
	table := aBuilder newTable.
	table
		addColumn: ((SpImageTableColumn
				 title: 'Role'
				 evaluated: [ :row |
					 GeminiChatStatusPillRenderer pillFormForStatus: (row at: #status) ])
				 width: 68);
		addColumn: ((SpStringTableColumn
				 title: '#'
				 evaluated: [ :row | (row at: #index) printString ]) width: 38);
		addColumn: (SpStringTableColumn
				 title: 'Message'
				 evaluated: [ :row | row at: #summary ]);
		items: rows.
	^ table
]

{ #category : '*AI-Gemini-Chat-UI' }
GeminiChatSession >> inspectionToolCalls: aBuilder [

	<inspectorPresentationOrder: 20 title: 'Tool Calls'>
	| rows table |
	rows := OrderedCollection new.
	turns do: [ :turn |
		1 to: (turn toolCalls size min: turn toolResults size) do: [ :i |
			rows add: (turn toolCalls at: i) -> (turn toolResults at: i) ] ].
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
