"
I render crisp vector/pixel rounded capsule `Form` badges (`64 @ 18`, 32-bit RGBA) for `AIChatPresenter` and Spec2 Inspector tables (`OK`, `WAIT`, `THINK`, `ERR`, `DENY`, `READ`, `EXEC`, `STOP`, `USER`, `AI`).
I draw uppercase ASCII glyphs directly from a compact 5x7 bitmap font onto the `Form` so rendering never depends on Unicode block glyphs or host FreeType font fallback.
"
Class {
	#name : 'GeminiChatStatusPillRenderer',
	#superclass : 'Object',
	#classInstVars : [
		'pillCache'
	],
	#category : 'AI-Gemini-Chat-UI',
	#package : 'AI-Gemini-Chat-UI'
}

{ #category : 'colors' }
GeminiChatStatusPillRenderer class >> colorForStatus: aStatusSymbol [

	aStatusSymbol == #ok ifTrue: [ ^ Color fromHexString: '2E9E5B' ].
	aStatusSymbol == #read ifTrue: [ ^ Color fromHexString: '2E73B8' ].
	aStatusSymbol == #exec ifTrue: [ ^ Color fromHexString: '7B4BB7' ].
	(aStatusSymbol == #wait or: [
		 aStatusSymbol == #pending or: [ aStatusSymbol == #think ] ]) ifTrue: [
		^ Color fromHexString: 'D99126' ].
	(aStatusSymbol == #error or: [ aStatusSymbol == #denied ]) ifTrue: [
		^ Color fromHexString: 'C93B3B' ].
	aStatusSymbol == #user ifTrue: [ ^ Color fromHexString: '3B6E8C' ].
	aStatusSymbol == #model ifTrue: [ ^ Color fromHexString: '2F855A' ].
	^ Color fromHexString: '6B7A90'
]

{ #category : 'private - glyphs' }
GeminiChatStatusPillRenderer class >> drawGlyphChar: aChar onForm: aForm at: originPoint color: aColor [

	| rows |
	rows := self glyphRowsFor: aChar.
	1 to: rows size do: [ :rowIdx |
		| rowStr |
		rowStr := rows at: rowIdx.
		1 to: rowStr size do: [ :colIdx |
			(rowStr at: colIdx) = $# ifTrue: [
				| px py |
				px := originPoint x + colIdx - 1.
				py := originPoint y + rowIdx - 1.
				((px between: 0 and: aForm width - 1) and: [
					 py between: 0 and: aForm height - 1 ]) ifTrue: [
					aForm colorAt: px @ py put: aColor ] ] ] ]
]

{ #category : 'private - glyphs' }
GeminiChatStatusPillRenderer class >> drawRoundedPillOn: aForm fillColor: aColor [

	| w h r rSq |
	w := aForm width.
	h := aForm height.
	r := 5.
	rSq := r * r.
	aForm fillColor: Color transparent.
	0 to: h - 1 do: [ :y |
		0 to: w - 1 do: [ :x |
			| dx dy inside |
			dx := x < r
				      ifTrue: [ r - x ]
				      ifFalse: [
					      x >= (w - r)
						      ifTrue: [ x - (w - r - 1) ]
						      ifFalse: [ 0 ] ].
			dy := y < r
				      ifTrue: [ r - y ]
				      ifFalse: [
					      y >= (h - r)
						      ifTrue: [ y - (h - r - 1) ]
						      ifFalse: [ 0 ] ].
			inside := dx * dx + (dy * dy) <= rSq.
			inside ifTrue: [ aForm colorAt: x @ y put: aColor ] ] ]
]

{ #category : 'private - glyphs' }
GeminiChatStatusPillRenderer class >> glyphRowsFor: aCharacter [

	| ch map |
	ch := aCharacter asUppercase.
	map := Dictionary newFrom: {
			       ($A -> #( '.###.' '#...#' '#...#' '#####' '#...#' '#...#' '#...#' )).
			       ($C -> #( '.####' '#....' '#....' '#....' '#....' '#....' '.####' )).
			       ($D -> #( '####.' '#...#' '#...#' '#...#' '#...#' '#...#' '####.' )).
			       ($E -> #( '#####' '#....' '#....' '####.' '#....' '#....' '#####' )).
			       ($H -> #( '#...#' '#...#' '#...#' '#####' '#...#' '#...#' '#...#' )).
			       ($I -> #( '.###.' '..#..' '..#..' '..#..' '..#..' '..#..' '.###.' )).
			       ($K -> #( '#...#' '#..#.' '#.#..' '##...' '#.#..' '#..#.' '#...#' )).
			       ($L -> #( '#....' '#....' '#....' '#....' '#....' '#....' '#####' )).
			       ($M -> #( '#...#' '##.##' '#.#.#' '#...#' '#...#' '#...#' '#...#' )).
			       ($N -> #( '#...#' '##..#' '#.#.#' '#..##' '#...#' '#...#' '#...#' )).
			       ($O -> #( '.###.' '#...#' '#...#' '#...#' '#...#' '#...#' '.###.' )).
			       ($P -> #( '####.' '#...#' '#...#' '####.' '#....' '#....' '#....' )).
			       ($R -> #( '####.' '#...#' '#...#' '####.' '#.#..' '#..#.' '#...#' )).
			       ($S -> #( '.####' '#....' '#....' '.###.' '....#' '....#' '####.' )).
			       ($T -> #( '#####' '..#..' '..#..' '..#..' '..#..' '..#..' '..#..' )).
			       ($U -> #( '#...#' '#...#' '#...#' '#...#' '#...#' '#...#' '.###.' )).
			       ($W -> #( '#...#' '#...#' '#...#' '#.#.#' '#.#.#' '##.##' '#...#' )).
			       ($X -> #( '#...#' '#...#' '.#.#.' '..#..' '.#.#.' '#...#' '#...#' )).
			       ($Y -> #( '#...#' '#...#' '.#.#.' '..#..' '..#..' '..#..' '..#..' )) }.
	^ map
		  at: ch
		  ifAbsent: [ #( '#####' '#...#' '....#' '..##.' '.....' '..#..' '.....' ) ]
]

{ #category : 'labels' }
GeminiChatStatusPillRenderer class >> labelForStatus: aStatusSymbol [

	aStatusSymbol == #ok ifTrue: [ ^ 'OK' ].
	aStatusSymbol == #wait ifTrue: [ ^ 'WAIT' ].
	aStatusSymbol == #pending ifTrue: [ ^ 'WAIT' ].
	aStatusSymbol == #think ifTrue: [ ^ 'THINK' ].
	aStatusSymbol == #error ifTrue: [ ^ 'ERR' ].
	aStatusSymbol == #denied ifTrue: [ ^ 'DENY' ].
	aStatusSymbol == #read ifTrue: [ ^ 'READ' ].
	aStatusSymbol == #exec ifTrue: [ ^ 'EXEC' ].
	aStatusSymbol == #cancelled ifTrue: [ ^ 'STOP' ].
	aStatusSymbol == #stop ifTrue: [ ^ 'STOP' ].
	aStatusSymbol == #user ifTrue: [ ^ 'USER' ].
	aStatusSymbol == #model ifTrue: [ ^ 'AI' ].
	^ 'INFO'
]

{ #category : 'rendering' }
GeminiChatStatusPillRenderer class >> pillCache [

	^ pillCache ifNil: [ pillCache := Dictionary new ]
]

{ #category : 'rendering' }
GeminiChatStatusPillRenderer class >> pillFormForStatus: aStatusSymbol [

	^ self pillCache
		  at: aStatusSymbol
		  ifAbsentPut: [
			  self
				  renderPillFormLabel: (self labelForStatus: aStatusSymbol)
				  color: (self colorForStatus: aStatusSymbol)
				  extent: 58 @ 17 ]
]

{ #category : 'rendering' }
GeminiChatStatusPillRenderer class >> pillFormForToolResult: anAIToolResult [

	^ self pillFormForStatus: (self statusSymbolForToolResult: anAIToolResult)
]

{ #category : 'rendering' }
GeminiChatStatusPillRenderer class >> renderPillFormLabel: aLabelString color: fillColor extent: anExtentPoint [

	| form label textWidth startX startY |
	form := Form extent: anExtentPoint depth: 32.
	self drawRoundedPillOn: form fillColor: fillColor.
	label := (aLabelString ifNil: [ '' ]) asString asUppercase.
	label isEmpty ifTrue: [ ^ form ].
	textWidth := label size * 6 - 1.
	startX := (anExtentPoint x - textWidth) // 2 max: 2.
	startY := (anExtentPoint y - 7) // 2 max: 1.
	label withIndexDo: [ :ch :idx |
		self
			drawGlyphChar: ch
			onForm: form
			at: startX + ((idx - 1) * 6) @ startY
			color: Color white ].
	^ form
]

{ #category : 'accessing' }
GeminiChatStatusPillRenderer class >> resetCache [

	pillCache := nil
]

{ #category : 'rendering' }
GeminiChatStatusPillRenderer class >> statusSymbolForToolResult: anAIToolResult [

	anAIToolResult ifNil: [ ^ #wait ].
	anAIToolResult wasDenied ifTrue: [ ^ #denied ].
	anAIToolResult wasCancelled ifTrue: [ ^ #cancelled ].
	anAIToolResult isError ifTrue: [ ^ #error ].
	^ #ok
]
