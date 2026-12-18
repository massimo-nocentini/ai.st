"
I am the abstract HTTP transport used by `ai.st` clients.
Subclasses implement `send:` taking an `AIHttpRequest` and returning an `AIHttpResponse`.
This abstraction lets desktop Pharo use `ZnClient`, tests run 100% offline via `AIBlockHttpTransport`, and WebAssembly builds plug in a browser `fetch` bridge.
"
Class {
	#name : 'AIHttpTransport',
	#superclass : 'Object',
	#category : 'AI-Core-Transport',
	#package : 'AI-Core',
	#tag : 'Transport'
}

{ #category : 'sending' }
AIHttpTransport >> send: anAIHttpRequest [

	self subclassResponsibility
]
