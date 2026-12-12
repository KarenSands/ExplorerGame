extends AnimatableBody3D
## Plataforma que va y viene sola entre su posición inicial y un punto de destino.
## El jugador se mueve con ella automáticamente al pararse encima.
##
## Estructura: MovingPlatform (AnimatableBody3D, este script)
##  ├─ CollisionShape3D   <- BoxShape3D, ej. 4 x 0.5 x 4, posición 0,0,0
##  └─ MeshInstance3D     <- BoxMesh del mismo tamaño, posición 0,0,0

@export var travel := Vector3(8.0, 0.0, 0.0)  # desplazamiento hacia el otro extremo
@export var duration := 3.0                    # segundos en cada trayecto
@export var pause := 1.0                       # espera en cada extremo
@export var start_delay := 0.0                 # útil para desfasar varias plataformas

var start_position: Vector3


func _ready() -> void:
	start_position = position
	_start_loop()


func _start_loop() -> void:
	var t := create_tween().set_loops()
	t.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)  # importante para cuerpos animados
	t.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)

	if start_delay > 0.0:
		t.tween_interval(start_delay)
	t.tween_property(self, "position", start_position + travel, duration)
	t.tween_interval(pause)
	t.tween_property(self, "position", start_position, duration)
	t.tween_interval(pause)
