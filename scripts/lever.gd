extends Area3D
## Palanca: estando cerca, presionas "action" para activarla o desactivarla.
##
## Estructura: Lever (Area3D, este script)
##  ├─ CollisionShape3D   <- BoxShape3D, ej. 2 x 2 x 2 (zona donde puedes usarla), posición 0,0,0
##  └─ Handle (Node3D)    <- opcional: el mango, que se inclina al activarla
##      └─ MeshInstance3D

signal toggled(is_on: bool)

@export var targets: Array[Node3D] = []
@export var one_shot := false      # true = solo se puede activar una vez
@export var handle_angle := 35.0   # inclinación del mango en grados

var is_on := false
var player_in_range := false

@onready var handle: Node3D = get_node_or_null("Handle")


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_update_handle(false)


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		player_in_range = true


func _on_body_exited(body: Node3D) -> void:
	if body.is_in_group("player"):
		player_in_range = false


func _unhandled_input(event: InputEvent) -> void:
	if player_in_range and event.is_action_pressed("action"):
		if one_shot and is_on:
			return
		_toggle()


func _toggle() -> void:
	is_on = not is_on

	for target in targets:
		if target and target.has_method("set_powered"):
			target.set_powered(is_on)

	_update_handle(true)
	toggled.emit(is_on)


func _update_handle(animated: bool) -> void:
	if not handle:
		return
	var angle := deg_to_rad(handle_angle if is_on else -handle_angle)
	if animated:
		var t := create_tween()
		t.tween_property(handle, "rotation:x", angle, 0.2)
	else:
		handle.rotation.x = angle
