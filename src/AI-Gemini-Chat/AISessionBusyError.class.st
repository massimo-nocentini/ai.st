"
I am signaled immediately when `sendTurn:` (or `send:` / `retryLastRound`) is invoked concurrently or re-entrantly on a `GeminiChatSession` that already has an active turn in flight.
"
Class {
	#name : 'AISessionBusyError',
	#superclass : 'AIError',
	#category : 'AI-Gemini-Chat-Errors',
	#package : 'AI-Gemini-Chat',
	#tag : 'Errors'
}
