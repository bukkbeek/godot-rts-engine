class_name RTSAIModule
extends RefCounted
## Base class for one part of a computer player's brain.
##
## [RTSAIController] calls [method think] on every module each decision tick.
## Add your own by extending this class and listing the script in
## [member RTSAIProfile.custom_modules]. Use the helpers on [member ai]
## ([method RTSAIController.train], [method RTSAIController.build], ...).

var ai: RTSAIController


func setup(controller: RTSAIController) -> void:
	ai = controller
	_setup()


## Called once after [member ai] is set.
func _setup() -> void:
	pass


## Called every decision tick. [param delta] is the time since the last tick.
func think(_delta: float) -> void:
	pass
