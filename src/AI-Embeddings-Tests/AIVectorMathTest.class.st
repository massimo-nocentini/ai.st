Class {
	#name : 'AIVectorMathTest',
	#superclass : 'TestCase',
	#category : 'AI-Embeddings-Tests',
	#package : 'AI-Embeddings-Tests'
}

{ #category : 'running' }
AIVectorMathTest >> tearDown [

	AIVectorMath matrixVMHidden: false.
	super tearDown
]

{ #category : 'tests' }
AIVectorMathTest >> testCoerceFloat32ArrayAndRejectInvalidInputs [

	| vec |
	vec := AIVectorMath coerceFloat32Array: #( 1 2.5 -3 ).
	self assert: (vec isKindOf: Float32Array).
	self assert: vec size equals: 3.
	self assert: ((vec at: 2) - 2.5) abs < 1.0e-5.

	self should: [ AIVectorMath coerceFloat32Array: #(  ) ] raise: AIValidationError.
	self should: [ AIVectorMath coerceFloat32Array: 'abc' ] raise: AIValidationError.
	self should: [ AIVectorMath coerceFloat32Array: { 1.0. 'bad' } ] raise: AIValidationError.
	self should: [ AIVectorMath coerceFloat32Array: { Float nan } ] raise: AIValidationError.
	self should: [ AIVectorMath coerceFloat32Array: { Float infinity } ] raise: AIValidationError.
	self should: [ AIVectorMath coerceFloat32Array: { 1.0e300 } ] raise: AIValidationError
]

{ #category : 'tests' }
AIVectorMathTest >> testL2NormalizeAndCosineSimilarity [

	| norm zero sim orthogonal |
	norm := AIVectorMath normalizedCopyOf: #( 3.0 4.0 ).
	self assert: ((AIVectorMath l2NormOf: norm) - 1.0) abs < 1.0e-5.
	self assert: ((norm at: 1) - 0.6) abs < 1.0e-5.
	self assert: ((norm at: 2) - 0.8) abs < 1.0e-5.

	self should: [ AIVectorMath normalizedCopyOf: #( 0.0 0.0 0.0 ) ] raise: AIValidationError.
	zero := Float32Array new: 3.
	self assert: (AIVectorMath l2NormOf: zero) equals: 0.0.
	self assert: (AIVectorMath cosineSimilarityBetween: zero and: #( 1.0 2.0 3.0 )) equals: 0.0.

	sim := AIVectorMath cosineSimilarityBetween: #( 1.0 2.0 3.0 ) and: #( 2.0 4.0 6.0 ).
	self assert: (sim - 1.0) abs < 1.0e-5.

	orthogonal := AIVectorMath cosineSimilarityBetween: #( 1.0 0.0 ) and: #( 0.0 5.0 ).
	self assert: orthogonal abs < 1.0e-5.

	self
		should: [ AIVectorMath cosineSimilarityBetween: #( 1.0 2.0 ) and: #( 1.0 2.0 3.0 ) ]
		raise: AIValidationError
]

{ #category : 'tests' }
AIVectorMathTest >> testLittleEndianByteRoundTripBitExact [

	| original bytes restored |
	original := Float32Array withAll: #( 0.0 -0.0 1.5 -2.25 3.1415927 1.0e-20 -1.0e20 ).
	bytes := AIVectorMath float32ArrayToLittleEndianBytes: original.
	self assert: bytes size equals: original size * 4.
	restored := AIVectorMath float32ArrayFromLittleEndianBytes: bytes.
	self assert: restored size equals: original size.
	1 to: original size do: [ :i |
		self assert: (restored basicAt: i) equals: (original basicAt: i) ].

	self
		should: [ AIVectorMath float32ArrayFromLittleEndianBytes: #[ 1 2 3 ] ]
		raise: AIValidationError.
	self
		should: [ AIVectorMath float32ArrayFromLittleEndianBytes: #[  ] ]
		raise: AIValidationError
]

{ #category : 'tests' }
AIVectorMathTest >> testMatrixVMGemmMatchesFallbackAndTieBreaksDeterministically [

	| dim count capacity slab query scoresFast scoresFallback qMat multiFast multiFallback top |
	dim := 7.
	count := 19.
	capacity := 32.
	slab := Float32Array new: dim * capacity.
	1 to: count do: [ :col |
		| v |
		v := AIVectorMath normalizedCopyOf: ((1 to: dim) collect: [ :r |
				      ((col * 3 + r) \\ 11) asFloat - 5.0 + 0.25 ]).
		slab replaceFrom: (col - 1) * dim + 1 to: col * dim with: v startingAt: 1 ].
	query := AIVectorMath normalizedCopyOf: #( 1.0 -2.0 0.5 3.0 -1.5 2.25 0.75 ).

	AIVectorMath matrixVMHidden: false.
	scoresFast := AIVectorMath
		              scoreNormalizedSlabWithGemm: slab
		              dimension: dim
		              count: count
		              againstQuery: query.

	AIVectorMath matrixVMHidden: true.
	scoresFallback := AIVectorMath
		                  scoreNormalizedSlab: slab
		                  dimension: dim
		                  count: count
		                  againstQuery: query.

	self assert: scoresFast size equals: count.
	1 to: count do: [ :i |
		self assert: ((scoresFast at: i) - (scoresFallback at: i)) abs < 1.0e-5 ].

	"4-query batch triggers MatrixVM 4x4-tiled GEMM path"
	qMat := Float32Array new: dim * 5.
	1 to: 5 do: [ :q |
		| qv |
		qv := AIVectorMath normalizedCopyOf: ((1 to: dim) collect: [ :r | (q + r) asFloat ]).
		qMat replaceFrom: (q - 1) * dim + 1 to: q * dim with: qv startingAt: 1 ].
	AIVectorMath matrixVMHidden: false.
	multiFast := AIVectorMath
		             scoreNormalizedSlab: slab
		             dimension: dim
		             count: count
		             againstQueries: qMat
		             queryCount: 5.
	AIVectorMath matrixVMHidden: true.
	multiFallback := AIVectorMath
		                 scoreNormalizedSlab: slab
		                 dimension: dim
		                 count: count
		                 againstQueries: qMat
		                 queryCount: 5.
	1 to: count * 5 do: [ :i |
		self assert: ((multiFast at: i) - (multiFallback at: i)) abs < 1.0e-5 ].

	top := AIVectorMath topIndicesAndScoresFrom: (Float32Array withAll: #( 0.5 0.9 0.9 0.1 )) k: 3.
	self assert: (top collect: #key) equals: #( 2 3 1 )
]
