Class {
	#name : 'PluggableMockLazyCursor',
	#superclass : 'Object',
	#instVars : [
		'nextBlock',
		'closeBlock'
	],
	#category : 'AI-Lazy-Tests',
	#package : 'AI-Lazy-Tests'
}

{ #category : 'instance creation' }
PluggableMockLazyCursor class >> nextBlock: aNextBlock closeBlock: aCloseBlock [

	^ self new
		  nextBlock: aNextBlock;
		  closeBlock: aCloseBlock;
		  yourself
]

{ #category : 'lifecycle' }
PluggableMockLazyCursor >> close [

	closeBlock ifNotNil: [ closeBlock value ]
]

{ #category : 'accessing' }
PluggableMockLazyCursor >> closeBlock: aBlock [

	closeBlock := aBlock
]

{ #category : 'streaming' }
PluggableMockLazyCursor >> next [

	^ nextBlock value
]

{ #category : 'accessing' }
PluggableMockLazyCursor >> nextBlock: aBlock [

	nextBlock := aBlock
]
