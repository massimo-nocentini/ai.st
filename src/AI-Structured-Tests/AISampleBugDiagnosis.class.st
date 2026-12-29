Class {
	#name : 'AISampleBugDiagnosis',
	#superclass : 'Object',
	#instVars : [
		'subsystem',
		'severity',
		'frameCount'
	],
	#category : 'AI-Structured-Tests',
	#package : 'AI-Structured-Tests'
}

{ #category : 'accessing' }
AISampleBugDiagnosis >> frameCount [

	<aiField: 'frameCount' type: 'integer' description: 'Number of stack frames' required: false>
	^ frameCount
]

{ #category : 'accessing' }
AISampleBugDiagnosis >> frameCount: anInteger [

	frameCount := anInteger
]

{ #category : 'accessing' }
AISampleBugDiagnosis >> severity [

	<aiField: 'severity' type: 'string' description: 'Bug severity'>
	^ severity
]

{ #category : 'accessing' }
AISampleBugDiagnosis >> severity: aString [

	severity := aString
]

{ #category : 'accessing' }
AISampleBugDiagnosis >> subsystem [

	<aiField: 'subsystem' type: 'string' description: 'Affected VM subsystem'>
	^ subsystem
]

{ #category : 'accessing' }
AISampleBugDiagnosis >> subsystem: aString [

	subsystem := aString
]
