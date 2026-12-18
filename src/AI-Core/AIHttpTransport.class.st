"
I am the abstract HTTP transport used by `ai.st` clients.
Subclasses implement `send:` taking an `AIHttpRequest` and returning an `AIHttpResponse`.
My `default` class method automatically selects `AIWebFetchHttpTransport` on WebAssembly VMs with `WebFetchPlugin` (such as the Pharo Batteries web/node VM) and `AIZnHttpTransport` on native VMs, while tests can inject `AIBlockHttpTransport` to run 100% offline.
"
Class {
	#name : 'AIHttpTransport',
	#superclass : 'Object',
	#category : 'AI-Core-Transport',
	#package : 'AI-Core',
	#tag : 'Transport'
}

{ #category : 'instance creation' }
AIHttpTransport class >> default [

	AIWebFetchHttpTransport isPreferredForPlatform ifTrue: [
		^ AIWebFetchHttpTransport new ].
	^ AIZnHttpTransport new
]

{ #category : 'sending' }
AIHttpTransport >> send: anAIHttpRequest [

	self subclassResponsibility
]
