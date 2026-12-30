"
I am a test double for `UIManager` allowing headless SUnit tests to simulate calling `GeminiChatSession >> #sendTurn:` directly from an interactive `uiProcess` while background tool workers schedule callbacks via `UIManager default defer:`.

Uses an isolated `WorldState` instance (when Morphic is present) so tests exercise the exact `currentWorld -> worldState -> deferredUIMessages` Morphic path without racing any dormant background `UIProcess` on the global `World`.
"
Class {
	#name : 'AIFakeInteractiveUIManagerForChatTest',
	#superclass : 'UIManager',
	#instVars : [
		'simulatedUiProcess',
		'isolatedWorldState',
		'deferredQueue',
		'useWorldDeferredQueue'
	],
	#category : 'AI-Gemini-Chat-Tests',
	#package : 'AI-Gemini-Chat-Tests'
}

{ #category : 'testing' }
AIFakeInteractiveUIManagerForChatTest class >> isActiveManager [
	"Never auto-select this test double during UIManager startup/session discovery."

	^ false
]

{ #category : 'accessing' }
AIFakeInteractiveUIManagerForChatTest >> currentWorld [

	^ (useWorldDeferredQueue == true and: [ isolatedWorldState notNil ])
		  ifTrue: [ self ]
		  ifFalse: [ nil ]
]

{ #category : 'ui process' }
AIFakeInteractiveUIManagerForChatTest >> defer: aValuable [

	(useWorldDeferredQueue == true and: [ isolatedWorldState notNil ])
		ifTrue: [ isolatedWorldState defer: aValuable ]
		ifFalse: [ self deferredUIMessages nextPut: aValuable ]
]

{ #category : 'accessing' }
AIFakeInteractiveUIManagerForChatTest >> deferredUIMessages [

	^ deferredQueue ifNil: [ deferredQueue := WaitfreeQueue new ]
]

{ #category : 'initialization' }
AIFakeInteractiveUIManagerForChatTest >> initialize [

	super initialize.
	deferredQueue := WaitfreeQueue new.
	isolatedWorldState := (Smalltalk globals at: #WorldState ifAbsent: [ nil ])
		                      ifNotNil: [ :wsClass | wsClass new ].
	useWorldDeferredQueue := true
]

{ #category : 'accessing' }
AIFakeInteractiveUIManagerForChatTest >> simulatedUiProcess: aProcess [

	simulatedUiProcess := aProcess
]

{ #category : 'ui process' }
AIFakeInteractiveUIManagerForChatTest >> uiProcess [

	^ simulatedUiProcess
]

{ #category : 'accessing' }
AIFakeInteractiveUIManagerForChatTest >> useWorldDeferredQueue: aBoolean [

	useWorldDeferredQueue := aBoolean == true
]

{ #category : 'accessing' }
AIFakeInteractiveUIManagerForChatTest >> worldState [

	^ isolatedWorldState
]
