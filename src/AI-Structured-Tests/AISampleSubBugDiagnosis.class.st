Class {
	#name : 'AISampleSubBugDiagnosis',
	#superclass : 'AISampleBugDiagnosis',
	#instVars : [
		'error',
		'commitSha'
	],
	#category : 'AI-Structured-Tests',
	#package : 'AI-Structured-Tests'
}

{ #category : 'accessing' }
AISampleSubBugDiagnosis >> commitSha [

	<aiField: 'commitSha' type: 'string' description: 'Commit SHA'>
	^ commitSha
]

{ #category : 'accessing' }
AISampleSubBugDiagnosis >> commitSha: aString [

	commitSha := aString
]

{ #category : 'accessing' }
AISampleSubBugDiagnosis >> errorSlotValue [

	<aiField: 'error' type: 'string' description: 'Error text written to slot without calling Object>>#error:' required: false>
	^ error
]
