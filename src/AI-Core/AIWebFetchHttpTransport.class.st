"
I am an `AIHttpTransport` backed by `web-fetch.st` (`WebFetch` / `WebFetchPlugin`), which is preloaded in Pharo Batteries images for WebAssembly (browser and Node).
I resolve `WebFetch` dynamically from `Smalltalk globals` so `AI-Core` loads with zero undeclared variables on stock Pharo images without `WebFetch`.
On WebAssembly VMs, `AIHttpTransport default` selects me automatically so `GeminiDecisionsClient default` works in the browser without requiring `WebFetchZinc install`.
"
Class {
	#name : 'AIWebFetchHttpTransport',
	#superclass : 'AIHttpTransport',
	#instVars : [
		'webFetchClass'
	],
	#category : 'AI-Core-Transport',
	#package : 'AI-Core',
	#tag : 'Transport'
}

{ #category : 'testing' }
AIWebFetchHttpTransport class >> availability [

	| wfClass |
	wfClass := Smalltalk globals at: #WebFetch ifAbsent: [ nil ].
	wfClass ifNil: [ ^ #unavailable ].
	^ [ wfClass availability ]
		  on: Error
		  do: [ #unavailable ]
]

{ #category : 'testing' }
AIWebFetchHttpTransport class >> isAvailable [

	^ self availability == #ready
]

{ #category : 'testing' }
AIWebFetchHttpTransport class >> isPreferredForPlatform [
	"True when running on a WebFetchPlugin VM (browser or Node WebAssembly), even if the user toggled network off (#off) so WebFetch reports WebFetchNetworkOff cleanly instead of failing on native sockets."

	^ #( #ready #off ) includes: self availability
]

{ #category : 'private' }
AIWebFetchHttpTransport >> buildWebFetchRequestFrom: anAIHttpRequest using: wfClass [

	| wfReq |
	wfReq := wfClass request: anAIHttpRequest url.
	wfReq method: anAIHttpRequest method.
	anAIHttpRequest contentType ifNotNil: [ :ct |
		wfReq headerAt: 'Content-Type' put: ct ].
	anAIHttpRequest headers keysAndValuesDo: [ :key :value |
		wfReq headerAt: key put: value ].
	anAIHttpRequest body ifNotNil: [ :body | wfReq body: body ].
	anAIHttpRequest timeoutSeconds ifNotNil: [ :secs |
		wfReq timeout: secs seconds ].
	^ wfReq
]

{ #category : 'private' }
AIWebFetchHttpTransport >> extractBodyFrom: aWebFetchResponse [

	| content |
	content := aWebFetchResponse contents.
	content ifNil: [ ^ '' ].
	content isString ifTrue: [ ^ content ].
	(content isKindOf: ByteArray) ifTrue: [
		^ [ content utf8Decoded ]
			  on: Error
			  do: [ content asString ] ].
	^ content asString
]

{ #category : 'private' }
AIWebFetchHttpTransport >> extractHeadersFrom: aWebFetchResponse [

	| dict |
	dict := OrderedDictionary new.
	aWebFetchResponse headersDo: [ :name :value | dict at: name put: value ].
	^ dict
]

{ #category : 'private' }
AIWebFetchHttpTransport >> resolvedWebFetchClass [

	^ webFetchClass ifNil: [
		  Smalltalk globals at: #WebFetch ifAbsent: [
			  AIConfigurationError signal: 'WebFetch is not loaded in this image.' ] ]
]

{ #category : 'sending' }
AIWebFetchHttpTransport >> send: anAIHttpRequest [

	| wfClass wfReq wfResp |
	wfClass := self resolvedWebFetchClass.
	wfReq := self buildWebFetchRequestFrom: anAIHttpRequest using: wfClass.
	wfResp := [ wfReq fetch ]
		          on: Error
		          do: [ :ex |
			          (ex isKindOf: AIError) ifTrue: [ ex pass ].
			          AIError signal: 'WebFetch transport failure: ' , ex messageText ].
	^ AIHttpResponse
		  statusCode: wfResp status
		  body: (self extractBodyFrom: wfResp)
		  headers: (self extractHeadersFrom: wfResp)
]

{ #category : 'accessing' }
AIWebFetchHttpTransport >> webFetchClass [

	^ webFetchClass
]

{ #category : 'accessing' }
AIWebFetchHttpTransport >> webFetchClass: aClassOrDouble [

	webFetchClass := aClassOrDouble
]
