"
I am a pure-Smalltalk strict RFC 8259 JSON parser used when `SimdJSONPlugin` is not present.
Unlike `STONReader`, I reject all STON-only extensions (class instantiations, symbols, single-quoted strings, cyclic `@` references, leading-zero numbers, trailing decimals, unescaped control characters, comments, trailing commas, and trailing non-whitespace tokens), and decode JSON objects into `OrderedDictionary` preserving wire key order.
"
Class {
	#name : 'AIStrictJsonReader',
	#superclass : 'Object',
	#instVars : [
		'source',
		'pos',
		'len',
		'maxDepth'
	],
	#category : 'AI-Core-Codec',
	#package : 'AI-Core',
	#tag : 'Codec'
}

{ #category : 'parsing' }
AIStrictJsonReader class >> fromString: aJsonString [

	^ self new parseString: aJsonString
]

{ #category : 'private' }
AIStrictJsonReader >> consumeLiteral: expectedString answer: value [

	1 to: expectedString size do: [ :i |
		(pos <= len and: [ (source at: pos) = (expectedString at: i) ]) ifFalse: [
			self parseError: 'Invalid JSON literal near position ' , pos printString ].
		pos := pos + 1 ].
	^ value
]

{ #category : 'private' }
AIStrictJsonReader >> consumeRfc8259Whitespace [

	| code |
	[ pos <= len ] whileTrue: [
		code := (source at: pos) asciiValue.
		(code = 32 or: [ code = 9 or: [ code = 10 or: [ code = 13 ] ] ])
			ifTrue: [ pos := pos + 1 ]
			ifFalse: [ ^ self ] ]
]

{ #category : 'private' }
AIStrictJsonReader >> decodeEscapeCharacter [

	| esc u1 u2 backslash |
	pos > len ifTrue: [ self parseError: 'Unterminated string escape.' ].
	backslash := Character value: 92.
	esc := source at: pos.
	pos := pos + 1.
	esc = (Character value: 34) ifTrue: [ ^ Character value: 34 ].
	esc = backslash ifTrue: [ ^ backslash ].
	esc = $/ ifTrue: [ ^ $/ ].
	esc = $b ifTrue: [ ^ Character backspace ].
	esc = $f ifTrue: [ ^ Character newPage ].
	esc = $n ifTrue: [ ^ Character lf ].
	esc = $r ifTrue: [ ^ Character cr ].
	esc = $t ifTrue: [ ^ Character tab ].
	esc = $u ifTrue: [
		u1 := self parseHex4.
		(u1 between: 16rD800 and: 16rDBFF) ifTrue: [
			(pos + 1 <= len and: [
				 (source at: pos) = backslash and: [ (source at: pos + 1) = $u ] ])
				ifFalse: [ self parseError: 'Unpaired high UTF-16 surrogate in JSON string.' ].
			pos := pos + 2.
			u2 := self parseHex4.
			(u2 between: 16rDC00 and: 16rDFFF) ifFalse: [
				self parseError: 'Invalid low UTF-16 surrogate in JSON string.' ].
			^ Character value: 16r10000 + ((u1 - 16rD800) * 16r400) + (u2 - 16rDC00) ].
		(u1 between: 16rDC00 and: 16rDFFF) ifTrue: [
			self parseError: 'Unpaired low UTF-16 surrogate in JSON string.' ].
		^ Character value: u1 ].
	self parseError: 'Invalid JSON string escape ' , esc asString
]

{ #category : 'initialization' }
AIStrictJsonReader >> initialize [

	super initialize.
	maxDepth := 512
]

{ #category : 'private' }
AIStrictJsonReader >> isAsciiDigit: aCharacter [

	^ aCharacter asciiValue between: 48 and: 57
]

{ #category : 'private' }
AIStrictJsonReader >> normalizeFloatToken: rawTokenString [

	^ String streamContents: [ :out |
		  | prevWasExp |
		  prevWasExp := false.
		  rawTokenString do: [ :ch |
			  (ch = $e or: [ ch = $E ])
				  ifTrue: [
					  out nextPut: $e.
					  prevWasExp := true ]
				  ifFalse: [
					  (prevWasExp and: [ ch = $+ ])
						  ifFalse: [ out nextPut: ch ].
					  prevWasExp := false ] ] ]
]

{ #category : 'private' }
AIStrictJsonReader >> parseArrayAtDepth: depth [

	| items closeBracket ch |
	depth > maxDepth ifTrue: [ self parseError: 'JSON nesting exceeds maximum depth.' ].
	closeBracket := Character value: 93.
	pos := pos + 1.
	self consumeRfc8259Whitespace.
	items := OrderedCollection new.
	(pos <= len and: [ (source at: pos) = closeBracket ]) ifTrue: [
		pos := pos + 1.
		^ #(  ) ].
	[
		items add: (self parseValueAtDepth: depth + 1).
		self consumeRfc8259Whitespace.
		pos > len ifTrue: [ self parseError: 'Unterminated JSON array.' ].
		ch := source at: pos.
		ch = closeBracket ifTrue: [
			pos := pos + 1.
			^ items asArray ].
		ch = $, ifFalse: [
			self parseError: 'Expected comma or closing bracket in JSON array at position ' , pos printString ].
		pos := pos + 1.
		self consumeRfc8259Whitespace ] repeat
]

{ #category : 'private' }
AIStrictJsonReader >> parseError: aMessageString [

	AIResponseFormatError signal: 'Invalid JSON payload: ' , aMessageString
]

{ #category : 'private' }
AIStrictJsonReader >> parseHex4 [

	| acc ch code digit |
	pos + 3 > len ifTrue: [ self parseError: 'Incomplete unicode hex escape.' ].
	acc := 0.
	1 to: 4 do: [ :i |
		ch := source at: pos.
		pos := pos + 1.
		code := ch asciiValue.
		digit := (code between: 48 and: 57)
			         ifTrue: [ code - 48 ]
			         ifFalse: [
				         (code between: 65 and: 70)
					         ifTrue: [ code - 55 ]
					         ifFalse: [
						         (code between: 97 and: 102)
							         ifTrue: [ code - 87 ]
							         ifFalse: [ self parseError: 'Invalid hex digit in unicode escape.' ] ] ].
		acc := acc * 16 + digit ].
	^ acc
]

{ #category : 'private' }
AIStrictJsonReader >> parseNumber [

	| start isFloat ch token stream parsed |
	start := pos.
	isFloat := false.
	(pos <= len and: [ (source at: pos) = $- ]) ifTrue: [ pos := pos + 1 ].
	pos > len ifTrue: [ self parseError: 'Incomplete JSON number.' ].
	ch := source at: pos.
	ch = $0
		ifTrue: [
			pos := pos + 1.
			(pos <= len and: [ self isAsciiDigit: (source at: pos) ]) ifTrue: [
				self parseError: 'Leading zeros are not permitted in JSON numbers.' ] ]
		ifFalse: [
			(ch asciiValue between: 49 and: 57) ifFalse: [
				self parseError: 'Invalid JSON number at position ' , pos printString ].
			[ pos <= len and: [ self isAsciiDigit: (source at: pos) ] ] whileTrue: [
				pos := pos + 1 ] ].
	(pos <= len and: [ (source at: pos) = $. ]) ifTrue: [
		isFloat := true.
		pos := pos + 1.
		(pos <= len and: [ self isAsciiDigit: (source at: pos) ]) ifFalse: [
			self parseError: 'Expected digit after decimal point in JSON number.' ].
		[ pos <= len and: [ self isAsciiDigit: (source at: pos) ] ] whileTrue: [
			pos := pos + 1 ] ].
	(pos <= len and: [
		 | e |
		 e := source at: pos.
		 e = $e or: [ e = $E ] ]) ifTrue: [
		isFloat := true.
		pos := pos + 1.
		(pos <= len and: [
			 | sign |
			 sign := source at: pos.
			 sign = $+ or: [ sign = $- ] ]) ifTrue: [ pos := pos + 1 ].
		(pos <= len and: [ self isAsciiDigit: (source at: pos) ]) ifFalse: [
			self parseError: 'Expected digit in JSON number exponent.' ].
		[ pos <= len and: [ self isAsciiDigit: (source at: pos) ] ] whileTrue: [
			pos := pos + 1 ] ].
	token := source copyFrom: start to: pos - 1.
	isFloat ifTrue: [
		stream := (self normalizeFloatToken: token) readStream.
		parsed := Float readFrom: stream.
		stream atEnd ifFalse: [
			self parseError: 'Malformed float literal: ' , token ].
		(parsed isNaN or: [ parsed isInfinite ]) ifTrue: [
			self parseError: 'JSON number overflows IEEE-754 Float64: ' , token ].
		^ parsed ].
	stream := token readStream.
	parsed := Integer readFrom: stream.
	stream atEnd ifFalse: [
		self parseError: 'Malformed integer literal: ' , token ].
	^ parsed
]

{ #category : 'private' }
AIStrictJsonReader >> parseObjectAtDepth: depth [

	| dict closeBrace dquote key ch |
	depth > maxDepth ifTrue: [ self parseError: 'JSON nesting exceeds maximum depth.' ].
	closeBrace := Character value: 125.
	dquote := Character value: 34.
	pos := pos + 1.
	self consumeRfc8259Whitespace.
	dict := OrderedDictionary new.
	(pos <= len and: [ (source at: pos) = closeBrace ]) ifTrue: [
		pos := pos + 1.
		^ dict ].
	[
		(pos <= len and: [ (source at: pos) = dquote ]) ifFalse: [
			self parseError: 'Expected double-quoted property name in JSON object.' ].
		key := self parseStringLiteral.
		self consumeRfc8259Whitespace.
		(pos <= len and: [ (source at: pos) = $: ]) ifFalse: [
			self parseError: 'Expected colon after property name in JSON object.' ].
		pos := pos + 1.
		self consumeRfc8259Whitespace.
		dict at: key put: (self parseValueAtDepth: depth + 1).
		self consumeRfc8259Whitespace.
		pos > len ifTrue: [ self parseError: 'Unterminated JSON object.' ].
		ch := source at: pos.
		ch = closeBrace ifTrue: [
			pos := pos + 1.
			^ dict ].
		ch = $, ifFalse: [
			self parseError: 'Expected comma or closing brace in JSON object at position ' , pos printString ].
		pos := pos + 1.
		self consumeRfc8259Whitespace ] repeat
]

{ #category : 'parsing' }
AIStrictJsonReader >> parseString: aJsonString [

	| value |
	(aJsonString isNil or: [ aJsonString isString not ]) ifTrue: [
		self parseError: 'Expected String input.' ].
	source := aJsonString.
	len := source size.
	pos := 1.
	self consumeRfc8259Whitespace.
	pos > len ifTrue: [ self parseError: 'Empty JSON payload.' ].
	value := self parseValueAtDepth: 1.
	self consumeRfc8259Whitespace.
	pos <= len ifTrue: [
		self parseError: 'Trailing non-whitespace characters at position ' , pos printString ].
	^ value
]

{ #category : 'private' }
AIStrictJsonReader >> parseStringLiteral [

	| dquote backslash out ch |
	dquote := Character value: 34.
	backslash := Character value: 92.
	pos := pos + 1.
	out := WriteStream on: String new.
	[ pos <= len ] whileTrue: [
		ch := source at: pos.
		pos := pos + 1.
		ch = dquote ifTrue: [ ^ out contents ].
		ch = backslash
			ifTrue: [ out nextPut: self decodeEscapeCharacter ]
			ifFalse: [
				ch asciiValue < 32 ifTrue: [
					self parseError: 'Unescaped control character in JSON string.' ].
				out nextPut: ch ] ].
	self parseError: 'Unterminated JSON string.'
]

{ #category : 'private' }
AIStrictJsonReader >> parseValueAtDepth: depth [

	| ch code |
	pos > len ifTrue: [ self parseError: 'Unexpected end of JSON input.' ].
	ch := source at: pos.
	code := ch asciiValue.
	code = 123 ifTrue: [ ^ self parseObjectAtDepth: depth ].
	code = 91 ifTrue: [ ^ self parseArrayAtDepth: depth ].
	code = 34 ifTrue: [ ^ self parseStringLiteral ].
	ch = $t ifTrue: [ ^ self consumeLiteral: 'true' answer: true ].
	ch = $f ifTrue: [ ^ self consumeLiteral: 'false' answer: false ].
	ch = $n ifTrue: [ ^ self consumeLiteral: 'null' answer: nil ].
	(ch = $- or: [ self isAsciiDigit: ch ]) ifTrue: [ ^ self parseNumber ].
	self parseError: 'Unexpected character ''' , ch asString , ''' at position ' , pos printString
]
