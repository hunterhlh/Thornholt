extends Node2D
## A drawing layer: forwards _draw to a callable so the game owns all drawing logic.

var fn: Callable

func _draw() -> void:
	if fn.is_valid():
		fn.call(self)
