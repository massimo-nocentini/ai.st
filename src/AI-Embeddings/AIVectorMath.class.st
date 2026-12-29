"
I provide SIMD-accelerated `Float32Array` vector math, IEEE-754 little-endian binary serialization for SQLite BLOB storage, and single-call batched cosine similarity search.

On Pharo Batteries VMs (native x86-64 SSE2, AArch64 NEON, and WebAssembly SIMD128), my batched matrix-vector cosine scoring dispatches directly to `<primitive: 'primitiveGemmF32' module: 'MatrixVM' error: ec>`. On stock Pharo VMs without `MatrixVM` (or when `AIVectorMath matrixVMHidden: true` is set in tests), I fall back seamlessly to `FloatArrayPlugin` (`Prim 105` slice copy + `Float32Array>>#dot:`) with identical ordering and IEEE-754 single-precision semantics.
"
Class {
	#name : 'AIVectorMath',
	#superclass : 'Object',
	#classInstVars : [
		'matrixVMHidden'
	],
	#category : 'AI-Embeddings-Math',
	#package : 'AI-Embeddings',
	#tag : 'Math'
}

{ #category : 'coercing' }
AIVectorMath class >> coerceFloat32Array: aCollection [

	| n out val floatVal |
	(aCollection isNil or: [ aCollection isCollection not or: [ aCollection isString ] ])
		ifTrue: [
			AIValidationError signal: 'Embedding vector must be a numeric Collection.' ].
	n := aCollection size.
	n = 0 ifTrue: [
		AIValidationError signal: 'Embedding vector must not be empty.' ].
	(aCollection isKindOf: Float32Array) ifTrue: [
		1 to: n do: [ :i |
			floatVal := aCollection at: i.
			(floatVal isNaN or: [ floatVal isInfinite ]) ifTrue: [
				AIValidationError signal:
					'Embedding vector contains NaN or Infinite at index ' , i printString , '.' ] ].
		^ aCollection ].
	out := Float32Array new: n.
	1 to: n do: [ :i |
		| narrowed |
		val := aCollection at: i.
		val isNumber ifFalse: [
			AIValidationError signal:
				'Embedding vector element at index ' , i printString , ' is not a Number.' ].
		floatVal := val asFloat.
		(floatVal isNaN or: [ floatVal isInfinite ]) ifTrue: [
			AIValidationError signal:
				'Embedding vector contains NaN or Infinite at index ' , i printString , '.' ].
		out at: i put: floatVal.
		narrowed := out at: i.
		(narrowed isNaN or: [ narrowed isInfinite ]) ifTrue: [
			AIValidationError signal:
				'Embedding vector element at index ' , i printString
				, ' overflows single-precision Float32.' ] ].
	^ out
]

{ #category : 'math' }
AIVectorMath class >> cosineSimilarityBetween: vectorA and: vectorB [

	| fa fb normA normB denom |
	fa := self coerceFloat32Array: vectorA.
	fb := self coerceFloat32Array: vectorB.
	fa size = fb size ifFalse: [
		AIValidationError signal:
			'Embedding vector dimension mismatch: ' , fa size printString
			, ' vs ' , fb size printString , '.' ].
	normA := self l2NormOf: fa.
	normB := self l2NormOf: fb.
	denom := normA * normB.
	denom <= 0.0 ifTrue: [ ^ 0.0 ].
	^ (fa dot: fb) asFloat / denom
]

{ #category : 'private' }
AIVectorMath class >> fallbackScoreSlab: slabF32 dimension: dim count: count againstQuery: queryF32 into: scoresF32 [

	| scratch offset |
	scratch := Float32Array new: dim.
	1 to: count do: [ :i |
		offset := (i - 1) * dim + 1.
		scratch replaceFrom: 1 to: dim with: slabF32 startingAt: offset.
		scoresF32 at: i put: (scratch dot: queryF32) ].
	^ scoresF32
]

{ #category : 'serialization' }
AIVectorMath class >> float32ArrayFromLittleEndianBytes: aByteArray [

	| byteLen count out |
	(aByteArray isNil or: [ (aByteArray isKindOf: ByteArray) not ]) ifTrue: [
		AIValidationError signal: 'Expected a ByteArray containing IEEE-754 float32 bytes.' ].
	byteLen := aByteArray size.
	(byteLen = 0 or: [ (byteLen \\ 4) ~= 0 ]) ifTrue: [
		AIValidationError signal:
			'Float32 BLOB byte length must be a positive multiple of 4 (got '
			, byteLen printString , ').' ].
	count := byteLen // 4.
	out := Float32Array new: count.
	1 to: count do: [ :i |
		out
			basicAt: i
			put: (aByteArray unsignedLongAt: (i - 1) * 4 + 1 bigEndian: false) ].
	^ out
]

{ #category : 'serialization' }
AIVectorMath class >> float32ArrayToLittleEndianBytes: aVector [

	| f32 count bytes |
	f32 := self coerceFloat32Array: aVector.
	count := f32 size.
	bytes := ByteArray new: count * 4.
	1 to: count do: [ :i |
		bytes
			unsignedLongAt: (i - 1) * 4 + 1
			put: (f32 basicAt: i)
			bigEndian: false ].
	^ bytes
]

{ #category : 'testing' }
AIVectorMath class >> isMatrixVMAvailable [

	| info |
	self matrixVMHidden ifTrue: [ ^ false ].
	info := self primMatrixVMInfo.
	^ info isArray and: [ info size >= 3 and: [ (info at: 3) == true ] ]
]

{ #category : 'math' }
AIVectorMath class >> l2NormOf: aFloat32Array [

	| dot |
	dot := (aFloat32Array dot: aFloat32Array) asFloat.
	dot <= 0.0 ifTrue: [ ^ 0.0 ].
	^ dot sqrt
]

{ #category : 'testing' }
AIVectorMath class >> matrixVMHidden [

	^ matrixVMHidden == true
]

{ #category : 'testing' }
AIVectorMath class >> matrixVMHidden: aBoolean [

	matrixVMHidden := aBoolean == true
]

{ #category : 'math' }
AIVectorMath class >> normalizedCopyOf: aCollection [

	| f32 copy norm |
	f32 := self coerceFloat32Array: aCollection.
	copy := f32 copy.
	norm := self l2NormOf: copy.
	(norm isNaN or: [ norm isInfinite or: [ norm <= 0.0 ] ]) ifTrue: [
		AIValidationError signal:
			'Embedding vector has zero or non-finite L2 norm and cannot be normalized.' ].
	copy *= (1.0 / norm) asFloat.
	^ copy
]

{ #category : 'private - primitives' }
AIVectorMath class >> primGemmF32C: cF32 a: aF32 b: bF32 m: m n: n k: k alpha: alphaF beta: betaF transA: transA transB: transB [

	<primitive: 'primitiveGemmF32' module: 'MatrixVM' error: ec>
	^ nil
]

{ #category : 'private - primitives' }
AIVectorMath class >> primMatrixVMInfo [

	<primitive: 'primitiveMatrixVMInfo' module: 'MatrixVM' error: ec>
	^ nil
]

{ #category : 'scoring' }
AIVectorMath class >> scoreNormalizedSlab: slabF32 dimension: dim count: count againstQueries: queryMatrixF32 queryCount: queryCount [
	"Compute cosine similarities of `count` stored vectors (`dim` floats each) against `queryCount` query vectors (`dim` floats each, column-major `dim x queryCount`).
	Uses MatrixVM 4x4-tiled SIMD `primitiveGemmF32` when `queryCount >= 4` (where 4x4 tiling beats per-column `dot:`), and `FloatArrayPlugin` (`Prim 105` + `dot:`) for `< 4` queries or on VMs without MatrixVM."

	| scores gemmResult qSlice qScores |
	(count <= 0 or: [ queryCount <= 0 ]) ifTrue: [ ^ Float32Array new: 0 ].
	queryMatrixF32 size < (dim * queryCount) ifTrue: [
		AIValidationError signal: 'Query matrix buffer is smaller than dim * queryCount.' ].
	slabF32 size < (dim * count) ifTrue: [
		AIValidationError signal: 'Packed vector slab is smaller than dim * count.' ].
	scores := Float32Array new: count * queryCount.
	(queryCount >= 4 and: [ self isMatrixVMAvailable ]) ifTrue: [
		gemmResult := self
			              primGemmF32C: scores
			              a: slabF32
			              b: queryMatrixF32
			              m: count
			              n: queryCount
			              k: dim
			              alpha: 1.0
			              beta: 0.0
			              transA: true
			              transB: false.
		gemmResult ifNotNil: [ ^ scores ] ].
	qSlice := Float32Array new: dim.
	qScores := Float32Array new: count.
	1 to: queryCount do: [ :q |
		qSlice replaceFrom: 1 to: dim with: queryMatrixF32 startingAt: (q - 1) * dim + 1.
		self
			fallbackScoreSlab: slabF32
			dimension: dim
			count: count
			againstQuery: qSlice
			into: qScores.
		scores replaceFrom: (q - 1) * count + 1 to: q * count with: qScores startingAt: 1 ].
	^ scores
]

{ #category : 'scoring' }
AIVectorMath class >> scoreNormalizedSlab: slabF32 dimension: dim count: count againstQuery: normalizedQueryF32 [
	"Single-query fast path using `FloatArrayPlugin` (`Prim 105` + `dot:`), or `scoreNormalizedSlabWithGemm:...` when explicitly benchmarking/testing GEMM."

	| scores |
	count <= 0 ifTrue: [ ^ Float32Array new: 0 ].
	normalizedQueryF32 size = dim ifFalse: [
		AIValidationError signal:
			'Query vector dimension (' , normalizedQueryF32 size printString
			, ') does not match store dimension (' , dim printString , ').' ].
	slabF32 size < (dim * count) ifTrue: [
		AIValidationError signal: 'Packed vector slab is smaller than dim * count.' ].
	scores := Float32Array new: count.
	^ self
		  fallbackScoreSlab: slabF32
		  dimension: dim
		  count: count
		  againstQuery: normalizedQueryF32
		  into: scores
]

{ #category : 'scoring' }
AIVectorMath class >> scoreNormalizedSlabWithGemm: slabF32 dimension: dim count: count againstQuery: normalizedQueryF32 [
	"Explicit single-query MatrixVM GEMM entry point (falls back to `dot:` when MatrixVM is unavailable or hidden)."

	| scores gemmResult |
	count <= 0 ifTrue: [ ^ Float32Array new: 0 ].
	normalizedQueryF32 size = dim ifFalse: [
		AIValidationError signal:
			'Query vector dimension (' , normalizedQueryF32 size printString
			, ') does not match store dimension (' , dim printString , ').' ].
	slabF32 size < (dim * count) ifTrue: [
		AIValidationError signal: 'Packed vector slab is smaller than dim * count.' ].
	scores := Float32Array new: count.
	self isMatrixVMAvailable ifTrue: [
		gemmResult := self
			              primGemmF32C: scores
			              a: slabF32
			              b: normalizedQueryF32
			              m: count
			              n: 1
			              k: dim
			              alpha: 1.0
			              beta: 0.0
			              transA: true
			              transB: false.
		gemmResult ifNotNil: [ ^ scores ] ].
	^ self
		  fallbackScoreSlab: slabF32
		  dimension: dim
		  count: count
		  againstQuery: normalizedQueryF32
		  into: scores
]

{ #category : 'scoring' }
AIVectorMath class >> topIndicesAndScoresFrom: scoresF32 k: kInteger [

	| n limit pairs |
	(kInteger isInteger and: [ kInteger >= 0 ]) ifFalse: [
		AIValidationError signal: 'Top-K parameter must be a non-negative Integer.' ].
	n := scoresF32 size.
	(n = 0 or: [ kInteger = 0 ]) ifTrue: [ ^ #(  ) ].
	limit := kInteger min: n.
	pairs := Array new: n.
	1 to: n do: [ :i | pairs at: i put: i -> (scoresF32 at: i) asFloat ].
	pairs sort: [ :a :b |
		a value = b value
			ifTrue: [ a key < b key ]
			ifFalse: [ a value > b value ] ].
	^ limit = n
		  ifTrue: [ pairs ]
		  ifFalse: [ pairs copyFrom: 1 to: limit ]
]
