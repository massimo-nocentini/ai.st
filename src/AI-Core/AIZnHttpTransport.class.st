"
I am an `AIHttpTransport` backed by Pharo's built-in Zinc HTTP client (`ZnClient`).
"
Class {
	#name : 'AIZnHttpTransport',
	#superclass : 'AIHttpTransport',
	#category : 'AI-Core-Transport',
	#package : 'AI-Core',
	#tag : 'Transport'
}

{ #category : 'private' }
AIZnHttpTransport >> buildEntityFor: anAIHttpRequest [

	| mime |
	anAIHttpRequest body ifNil: [ ^ nil ].
	mime := anAIHttpRequest contentType
		        ifNil: [ ZnMimeType applicationJson ]
		        ifNotNil: [ :ct | ZnMimeType fromString: ct ].
	^ ZnEntity with: anAIHttpRequest body type: mime
]

{ #category : 'private' }
AIZnHttpTransport >> extractHeadersFrom: aZnResponse [

	| dict |
	dict := OrderedDictionary new.
	aZnResponse headers headersDo: [ :key :value | dict at: key put: value ].
	^ dict
]

{ #category : 'sending' }
AIZnHttpTransport >> send: anAIHttpRequest [

	| znClient znResponse bodyString |
	znClient := ZnClient new.
	znClient
		beOneShot;
		enforceHttpSuccess: false;
		url: anAIHttpRequest url.
	anAIHttpRequest timeoutSeconds ifNotNil: [ :secs | znClient timeout: secs ].
	anAIHttpRequest headers keysAndValuesDo: [ :key :value |
		znClient headerAt: key put: value ].
	(self buildEntityFor: anAIHttpRequest) ifNotNil: [ :entity | znClient entity: entity ].

	^ [
		  [
			  anAIHttpRequest method = #POST
				  ifTrue: [ znClient post ]
				  ifFalse: [
					  anAIHttpRequest method = #GET
						  ifTrue: [ znClient get ]
						  ifFalse: [
							  anAIHttpRequest method = #DELETE
								  ifTrue: [ znClient delete ]
								  ifFalse: [
									  anAIHttpRequest method = #PUT
										  ifTrue: [ znClient put ]
										  ifFalse: [
											  AIValidationError signal:
												  'Unsupported HTTP method: ' , anAIHttpRequest method asString ] ] ] ] ]
			  on: Error
			  do: [ :ex |
				  (ex isKindOf: AIError) ifTrue: [ ex pass ].
				  AIError signal: 'HTTP transport failure: ' , ex messageText ].

		  znResponse := znClient response.
		  bodyString := znClient contents ifNil: [ '' ].
		  AIHttpResponse
			  statusCode: znResponse code
			  body: bodyString
			  headers: (self extractHeadersFrom: znResponse) ]
		  ensure: [ [ znClient close ] on: Error do: [ ] ]
]
