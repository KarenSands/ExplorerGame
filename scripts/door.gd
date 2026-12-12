extends AnimatableBody3D
## Puerta genérica: se abre moviéndose (por defecto hacia arriba) cuando algo le manda energía.
## La activan botones de piso, palancas o lo que sea que llame a set_powered().
##
## Estructura: Door (AnimatableBody3D, este script)
##  ├─ CollisionShape3D   <- BoxShape3D, ej. 4 x 4 x 0.5, posición 0,0,0
##  └─ MeshInstance3D     <- BoxMesh del mismo tamaño, posición 0,0,0

@export var open_offset := Vector3(0.0, 7.5, 0.0)  # cuánto se mueve al abrirse
@export var duration := 0.8
@export var stays_open := false  # true = una vez abierta, ya no se cierra

var is_open := false
var closed_position: Vector3
var tween: Tween


func _ready() -> void:
	closed_position = position


## Lo llaman los botones y palancas
func set_powered(powered: bool) -> void:
	if powered:
		open()
	elif not stays_open:
		close()


func open() -> void:
	if is_open:
		return
	is_open = true
	_move_to(closed_position + open_offset)


func close() -> void:
	if not is_open:
		return
	is_open = false
	_move_to(closed_position)


func _move_to(target: Vector3) -> void:
	if tween:
		tween.kill()
	tween = create_tween()
	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)  # importante para cuerpos animados
	tween.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(self, "position", target, duration)
