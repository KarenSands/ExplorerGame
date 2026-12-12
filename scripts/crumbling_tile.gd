extends StaticBody3D
## Baldosa que se cae si el jugador la pisa corriendo.
## Si el jugador camina lento (por debajo de speed_threshold), no se activa.
##
## Estructura de nodos esperada:
## CrumblingTile (StaticBody3D)    <- este script
##  ├─ CollisionShape3D            <- BoxShape3D, ej. 3 x 0.3 x 3
##  ├─ MeshInstance3D              <- BoxMesh del mismo tamaño
##  └─ Trigger (Area3D)
##      └─ CollisionShape3D        <- BoxShape3D 3 x 0.6 x 3, posición Y = 0.4 (sobresale por encima de la baldosa)

@export var speed_threshold := 4.0   # entre walk_speed (2.5) y run_speed (7.0)
@export var shake_time := 0.6        # segundos de temblor antes de caer
@export var fall_distance := 15.0
@export var respawn_time := 4.0      # segundos para que reaparezca (0 = no reaparece)
@export var idle_shake_intensity := 0.015  # temblor permanente del mesh, en metros (0 = sin temblor)
@export var idle_shake_frequency := 30.0   # cambios de posición por segundo del temblor permanente

enum State { IDLE, SHAKING, FALLEN }

var state := State.IDLE
var player_on_tile: CharacterBody3D = null
var start_position: Vector3
var _mesh_rest_position: Vector3
var _idle_shake_tick := 0.0

@onready var collision: CollisionShape3D = $CollisionShape3D
@onready var mesh: MeshInstance3D = $MeshInstance3D
@onready var trigger: Area3D = $Trigger


func _ready() -> void:
	start_position = position
	_mesh_rest_position = mesh.position
	trigger.body_entered.connect(_on_body_entered)
	trigger.body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if body is CharacterBody3D:
		player_on_tile = body


func _on_body_exited(body: Node3D) -> void:
	if body == player_on_tile:
		player_on_tile = null


func _physics_process(_delta: float) -> void:
	if state != State.IDLE or player_on_tile == null:
		return

	# Solo mide la velocidad horizontal (ignora salto/caída)
	var horizontal_speed := Vector2(player_on_tile.velocity.x, player_on_tile.velocity.z).length()
	if horizontal_speed > speed_threshold:
		_crumble()


func _process(delta: float) -> void:
	# Temblor permanente (solo el mesh visual, la colisión no se mueve)
	if state != State.IDLE or idle_shake_intensity <= 0.0:
		return
	_idle_shake_tick -= delta
	if _idle_shake_tick > 0.0:
		return
	_idle_shake_tick = 1.0 / maxf(idle_shake_frequency, 1.0)
	var a := idle_shake_intensity
	mesh.position = _mesh_rest_position + Vector3(randf_range(-a, a), randf_range(-a, a) * 0.3, randf_range(-a, a))


func _crumble() -> void:
	state = State.SHAKING
	mesh.position = _mesh_rest_position

	# Temblor: el mesh se mueve de lado a lado
	var shake := create_tween()
	var steps := 6
	for i in steps:
		var offset := 0.05 if i % 2 == 0 else -0.05
		shake.tween_property(mesh, "position:x", offset, shake_time / steps)
	shake.tween_property(mesh, "position:x", 0.0, 0.02)
	await shake.finished

	# Caída
	state = State.FALLEN
	collision.set_deferred("disabled", true)
	var fall := create_tween()
	fall.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fall.tween_property(self, "position:y", start_position.y - fall_distance, 1.0)

	if respawn_time <= 0.0:
		return

	# Reaparecer
	await get_tree().create_timer(respawn_time).timeout
	position = start_position
	collision.set_deferred("disabled", false)
	state = State.IDLE
