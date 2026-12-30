"
I am signaled when a `GeminiChatSession` exceeds its configured `maxToolRounds` without reaching a final model answer.
"
Class {
	#name : 'AIToolLoopLimitError',
	#superclass : 'AIError',
	#instVars : [
		'maxToolRounds',
		'roundsCompleted'
	],
	#category : 'AI-Gemini-Chat-Errors',
	#package : 'AI-Gemini-Chat',
	#tag : 'Errors'
}

{ #category : 'signaling' }
AIToolLoopLimitError class >> signalForLimit: limitInteger roundsCompleted: completedInteger [

	^ (self new
		   maxToolRounds: limitInteger;
		   roundsCompleted: completedInteger;
		   messageText:
			   'Gemini tool-calling loop exceeded maxToolRounds ('
			   , limitInteger printString , ') after ' , completedInteger printString
			   , ' rounds.';
		   yourself) signal
]

{ #category : 'accessing' }
AIToolLoopLimitError >> maxToolRounds [

	^ maxToolRounds
]

{ #category : 'accessing' }
AIToolLoopLimitError >> maxToolRounds: anInteger [

	maxToolRounds := anInteger
]

{ #category : 'accessing' }
AIToolLoopLimitError >> roundsCompleted [

	^ roundsCompleted
]

{ #category : 'accessing' }
AIToolLoopLimitError >> roundsCompleted: anInteger [

	roundsCompleted := anInteger
]
