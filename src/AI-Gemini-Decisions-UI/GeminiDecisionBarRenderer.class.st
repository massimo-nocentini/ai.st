"
I render calibrated probability bars (both graphical `Form` bars and Unicode text bars) for Spec2 Inspector presentations of Gemini Decisions API responses and answers.
"
Class {
	#name : 'GeminiDecisionBarRenderer',
	#superclass : 'Object',
	#category : 'AI-Gemini-Decisions-UI',
	#package : 'AI-Gemini-Decisions-UI'
}

{ #category : 'rendering' }
GeminiDecisionBarRenderer class >> barColorFor: aProbability [

	| p |
	p := (aProbability asFloat max: 0.0) min: 1.0.
	p >= 0.75 ifTrue: [ ^ Color fromHexString: '2E9E5B' ].
	p >= 0.45 ifTrue: [ ^ Color fromHexString: 'D99126' ].
	^ Color fromHexString: '6B7A90'
]

{ #category : 'rendering' }
GeminiDecisionBarRenderer class >> barFormFor: aProbability [

	^ self barFormFor: aProbability width: 120 height: 12
]

{ #category : 'rendering' }
GeminiDecisionBarRenderer class >> barFormFor: aProbability width: widthInteger height: heightInteger [

	| p form fillWidth trackColor fillColor |
	p := (aProbability asFloat max: 0.0) min: 1.0.
	form := Form extent: widthInteger @ heightInteger depth: 32.
	trackColor := Color r: 0.50 g: 0.54 b: 0.60 alpha: 0.22.
	fillColor := self barColorFor: p.
	form fillColor: trackColor.
	fillWidth := (p * widthInteger) rounded min: widthInteger.
	fillWidth > 0 ifTrue: [
		form fill: (0 @ 0 extent: fillWidth @ heightInteger) fillColor: fillColor ].
	^ form
]

{ #category : 'rendering' }
GeminiDecisionBarRenderer class >> barStringFor: aProbability [

	^ self barStringFor: aProbability width: 16
]

{ #category : 'rendering' }
GeminiDecisionBarRenderer class >> barStringFor: aProbability width: anInteger [

	| p filled empty fullBlock lightShade |
	p := (aProbability asFloat max: 0.0) min: 1.0.
	filled := (p * anInteger) rounded min: anInteger.
	empty := anInteger - filled.
	fullBlock := Character value: 16r2588.
	lightShade := Character value: 16r2591.
	^ String streamContents: [ :stream |
		  filled timesRepeat: [ stream nextPut: fullBlock ].
		  empty timesRepeat: [ stream nextPut: lightShade ] ]
]

{ #category : 'rendering' }
GeminiDecisionBarRenderer class >> percentStringFor: aProbability [

	| p |
	p := (aProbability asFloat max: 0.0) min: 1.0.
	^ ((p * 100.0) printShowingDecimalPlaces: 1) , '%'
]
