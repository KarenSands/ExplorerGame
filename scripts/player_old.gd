extends CharacterBody3D
## Controlador del jugador con máquina de estados.
## Estados: MOVE, ROLL (rodar), LEDGE_CLIMB (trepar salientes), PUSH_PULL (cajas),
## CLIMB (trepar paredes y escaleras), HANG (pasamanos) y ROPE (cuerdas).
##
## Estructura de nodos esperada:
## Player (CharacterBody3D)   <- este script
##  ├─ CollisionShape3D       <- CapsuleShape3D (altura 1.8, radio 0.4), posición Y = 0.9
##  ├─ Model (Node3D)
##  └─ CameraPivot (Node3D)   <- cámara fija: se separa del jugador (top_level) y solo lo sigue
##      └─ SpringArm3D
##          └─ Camera3D
 
signal state_changed(old_state: State, new_state: State)
 
enum State { MOVE, ROLL, LEDGE_CLIMB, PUSH_PULL, CLIMB, HANG, ROPE }
 
@export_group("Movimiento")
@export var walk_speed := 2.5
@export var run_speed := 7.0
@export var jump_velocity := 6.0
@export var acceleration := 30.0       # aceleración en el suelo
@export var air_acceleration := 12.0   # control en el aire (menor = más inercia)
@export var turn_speed := 10.0
 
@export_group("Rodar")
@export var roll_speed := 9.0
@export var roll_duration := 0.6
@export var roll_height := 0.9      # altura de la cápsula mientras rueda
@export var roll_cooldown := 0.2
 
@export_group("Trepar saliente")
@export var ledge_reach := 0.8
@export var ledge_min_height := 1.5
@export var ledge_max_height := 3.0
@export var climb_up_time := 0.45
@export var climb_forward_time := 0.25
 
@export_group("Empujar / jalar")
@export var push_speed := 1.5
@export var push_reach := 0.9
@export var push_release_tolerance := 0.5
 
@export_group("Trepar pared / escalera")
@export var climb_speed := 2.0
@export var climb_reach := 0.9
@export var climb_hang_distance := 0.45
 
@export_group("Pasamanos")
@export var hang_speed := 2.0
@export var hang_hand_height := 2.1
@export var hang_grab_tolerance := 0.4
 
@export_group("Cuerda")
@export var rope_hand_height := 1.7        # altura de las manos sobre los pies al colgarse
@export var rope_grab_radius := 0.8        # qué tan cerca de la cuerda deben pasar las manos
@export var rope_jump_up := 3.0            # impulso hacia arriba al soltarse
@export var rope_jump_forward := 2.0       # impulso extra hacia adelante al soltarse
@export var rope_release_boost := 1.0      # cuánto de la velocidad del balanceo se conserva
@export var rope_max_launch_speed := 12.0  # límite de velocidad al soltarse
 
@export_group("Cámara")
## Cámara fija: no rota con el mouse ni con el personaje, solo sigue su posición.
@export var camera_height := 1.5          # altura del punto que mira la cámara (sobre los pies)
@export var camera_distance := 6.0        # distancia de la cámara al jugador
@export_range(-89.0, 0.0) var camera_pitch_deg := -20.0  # inclinación: más negativo = mira más desde arriba
@export var camera_yaw_deg := 0.0         # 0 = detrás del jugador mirando hacia -Z (hacia adelante en el pasillo)
@export var camera_follow_speed := 8.0    # suavizado del seguimiento (0 = sin suavizado, pegada al jugador)
 
var state: State = State.MOVE
var respawn_position := Vector3.ZERO
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
 
# Rodar
var roll_timer := 0.0
var roll_cooldown_timer := 0.0
var roll_direction := Vector3.ZERO
var capsule: CapsuleShape3D
var standing_height := 1.8
var standing_center_y := 0.9
 
# Trepar saliente
var ledge_target := Vector3.ZERO
var ledge_normal := Vector3.ZERO
var climb_tween: Tween
 
# Empujar / jalar
var grabbed_box: CharacterBody3D = null
var grab_axis := Vector3.ZERO
var grab_distance := 0.0
 
# Trepar pared / escalera
var climb_zones: Array = []
var climb_zone: Node3D = null
var climb_normal := Vector3.ZERO
var climb_cooldown_timer := 0.0
 
# Pasamanos
var hang_zones: Array = []
var hang_zone: Node3D = null
var hang_cooldown_timer := 0.0
 
# Cuerda
var ropes: Array = []                  # cuerdas cercanas al jugador
var rope: Node3D = null                # cuerda de la que está colgado
var rope_grab_length := 0.0            # a qué distancia del amarre se agarró
var rope_prev_point := Vector3.ZERO
var rope_velocity := Vector3.ZERO
var rope_cooldown_timer := 0.0
 
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var model: Node3D = $Model
@onready var collision: CollisionShape3D = $CollisionShape3D
 
 
func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	spring_arm.add_excluded_object(get_rid())
	_setup_fixed_camera()
	add_to_group("player")
	respawn_position = global_position
 
	# Copia propia de la cápsula para poder cambiarle la altura sin afectar el recurso original
	capsule = collision.shape.duplicate() as CapsuleShape3D
	collision.shape = capsule
	standing_height = capsule.height
	standing_center_y = collision.position.y
 
	_enter_state(state)
 
 
# ---------------------------------------------------------------------------
# CÁMARA FIJA (solo sigue la posición del jugador)
# ---------------------------------------------------------------------------
 
func _setup_fixed_camera() -> void:
	# top_level: el pivote deja de heredar la transformación del jugador,
	# así nunca rota con él; su posición la movemos nosotros cada frame.
	camera_pivot.top_level = true
	camera_pivot.rotation = Vector3(0.0, deg_to_rad(camera_yaw_deg), 0.0)
	spring_arm.rotation = Vector3(deg_to_rad(camera_pitch_deg), 0.0, 0.0)
	spring_arm.spring_length = camera_distance
	_snap_camera()
 
 
func _camera_target() -> Vector3:
	return global_position + Vector3.UP * camera_height
 
 
## Coloca la cámara de golpe sobre el jugador (al empezar y al reaparecer)
func _snap_camera() -> void:
	camera_pivot.global_position = _camera_target()
 
 
func _update_camera(delta: float) -> void:
	var target := _camera_target()
	if camera_follow_speed <= 0.0:
		camera_pivot.global_position = target
	else:
		var t := clampf(camera_follow_speed * delta, 0.0, 1.0)
		camera_pivot.global_position = camera_pivot.global_position.lerp(target, t)
 
 
# ---------------------------------------------------------------------------
# MÁQUINA DE ESTADOS
# ---------------------------------------------------------------------------
 
func _physics_process(delta: float) -> void:
	if roll_cooldown_timer > 0.0:
		roll_cooldown_timer -= delta
	if climb_cooldown_timer > 0.0:
		climb_cooldown_timer -= delta
	if hang_cooldown_timer > 0.0:
		hang_cooldown_timer -= delta
	if rope_cooldown_timer > 0.0:
		rope_cooldown_timer -= delta
 
	match state:
		State.MOVE:
			_state_move(delta)
		State.ROLL:
			_state_roll(delta)
		State.LEDGE_CLIMB:
			pass  # El movimiento lo controla el Tween creado al entrar al estado
		State.PUSH_PULL:
			_state_push_pull(delta)
		State.CLIMB:
			_state_climb(delta)
		State.HANG:
			_state_hang(delta)
		State.ROPE:
			_state_rope(delta)
 
	_update_camera(delta)
 
 
func change_state(new_state: State) -> void:
	if new_state == state:
		return
	var old_state := state
	_exit_state(old_state)
	state = new_state
	_enter_state(new_state)
	state_changed.emit(old_state, new_state)
 
 
## Se ejecuta una vez al entrar a un estado
func _enter_state(s: State) -> void:
	match s:
		State.MOVE:
			pass
		State.ROLL:
			roll_timer = roll_duration
			var dir := get_camera_direction()
			if dir.length() < 0.1:
				dir = get_facing_direction()
			roll_direction = dir
			_set_crouched(true)
		State.LEDGE_CLIMB:
			_start_ledge_climb()
		State.PUSH_PULL:
			velocity = Vector3.ZERO
			model.rotation.y = atan2(-grab_axis.x, -grab_axis.z)
			grab_distance = _flat_distance_to(grabbed_box)
			add_collision_exception_with(grabbed_box)
			grabbed_box.add_collision_exception_with(self)
		State.CLIMB:
			velocity = Vector3.ZERO
			model.rotation.y = atan2(climb_normal.x, climb_normal.z)
		State.HANG:
			velocity = Vector3.ZERO
		State.ROPE:
			velocity = Vector3.ZERO
			rope_velocity = Vector3.ZERO
			rope_prev_point = _rope_hold_point()
 
 
## Se ejecuta una vez al salir de un estado
func _exit_state(s: State) -> void:
	match s:
		State.MOVE:
			pass
		State.ROLL:
			_set_crouched(false)
			roll_cooldown_timer = roll_cooldown
		State.LEDGE_CLIMB:
			if climb_tween:
				climb_tween.kill()
		State.PUSH_PULL:
			if is_instance_valid(grabbed_box):
				remove_collision_exception_with(grabbed_box)
				grabbed_box.remove_collision_exception_with(self)
			grabbed_box = null
		State.CLIMB:
			climb_zone = null
		State.HANG:
			hang_zone = null
			hang_cooldown_timer = 0.3
		State.ROPE:
			rope = null
			rope_cooldown_timer = 0.5
 
 
# ---------------------------------------------------------------------------
# ESTADO: MOVE (caminar / correr / saltar)
# ---------------------------------------------------------------------------
 
func _state_move(delta: float) -> void:
	apply_gravity(delta)
	try_jump()
 
	# Iniciar rodar
	if Input.is_action_just_pressed("roll") and is_on_floor() and roll_cooldown_timer <= 0.0:
		change_state(State.ROLL)
		return
 
	# Agarrar un pasamanos al saltar con la tecla de acción presionada
	if _try_start_hang():
		return
 
	# Agarrar una cuerda al saltar hacia ella (se agarra sola)
	if _try_grab_rope():
		return
 
	# Engancharse a una pared o escalera al caminar hacia ella
	if _try_start_climb():
		return
 
	# Tecla de acción: primero intenta agarrar una caja, y si no hay, trepar un saliente
	if Input.is_action_pressed("action") and is_on_floor():
		var grab := _find_pushable()
		if not grab.is_empty():
			grabbed_box = grab.box
			grab_axis = grab.axis
			change_state(State.PUSH_PULL)
			return
 
		if Input.is_action_just_pressed("action"):
			var ledge := _find_ledge()
			if not ledge.is_empty():
				ledge_target = ledge.target
				ledge_normal = ledge.normal
				change_state(State.LEDGE_CLIMB)
				return
 
	var direction := get_camera_direction()
	var speed := walk_speed if Input.is_action_pressed("walk") else run_speed
 
	move_horizontal(direction, speed, delta)
	face_direction(direction, delta)
	move_and_slide()
 
 
# ---------------------------------------------------------------------------
# ESTADO: ROLL (rodar para pasar obstáculos bajos)
# ---------------------------------------------------------------------------
 
func _state_roll(delta: float) -> void:
	apply_gravity(delta)
 
	var speed := roll_speed
	roll_timer -= delta
 
	if roll_timer <= 0.0:
		if _can_stand():
			change_state(State.MOVE)
			return
		speed = roll_speed * 0.5
 
	velocity.x = roll_direction.x * speed
	velocity.z = roll_direction.z * speed
	model.rotation.y = atan2(-roll_direction.x, -roll_direction.z)
	move_and_slide()
 
 
func _set_crouched(crouched: bool) -> void:
	if crouched:
		capsule.height = roll_height
		collision.position.y = roll_height / 2.0
		model.scale.y = 0.5
	else:
		capsule.height = standing_height
		collision.position.y = standing_center_y
		model.scale.y = 1.0
 
 
func _can_stand() -> bool:
	return not test_move(global_transform, Vector3.UP * (standing_height - roll_height))
 
 
# ---------------------------------------------------------------------------
# ESTADO: LEDGE_CLIMB (trepar un saliente demasiado alto para saltarlo)
# ---------------------------------------------------------------------------
 
func _find_ledge() -> Dictionary:
	var space := get_world_3d().direct_space_state
	var forward := get_facing_direction()
 
	# 1) ¿Hay una pared al frente, a la altura del pecho?
	var chest := global_position + Vector3.UP * 1.0
	var wall_query := PhysicsRayQueryParameters3D.create(chest, chest + forward * ledge_reach)
	wall_query.exclude = [get_rid()]
	var wall := space.intersect_ray(wall_query)
	if wall.is_empty() or absf(wall.normal.y) > 0.3:
		return {}
 
	var wall_normal: Vector3 = wall.normal
	wall_normal.y = 0.0
	wall_normal = wall_normal.normalized()
 
	# 2) Busca la parte de arriba del saliente con un rayo hacia abajo, un poco dentro de la pared
	var inside: Vector3 = wall.position - wall_normal * 0.5
	var top_from := Vector3(inside.x, global_position.y + ledge_max_height + 0.3, inside.z)
	var top_to := Vector3(inside.x, global_position.y + ledge_min_height, inside.z)
	var top_query := PhysicsRayQueryParameters3D.create(top_from, top_to)
	top_query.exclude = [get_rid()]
	var top := space.intersect_ray(top_query)
	if top.is_empty() or top.normal.y < 0.7:
		return {}
 
	# 3) ¿Cabe el personaje de pie encima del saliente?
	var top_pos: Vector3 = top.position
	var clear_query := PhysicsRayQueryParameters3D.create(
		top_pos + Vector3.UP * 0.1,
		top_pos + Vector3.UP * standing_height
	)
	clear_query.exclude = [get_rid()]
	if not space.intersect_ray(clear_query).is_empty():
		return {}
 
	return {"target": top_pos, "normal": wall_normal}
 
 
func _start_ledge_climb() -> void:
	velocity = Vector3.ZERO
	model.rotation.y = atan2(ledge_normal.x, ledge_normal.z)
 
	var end := ledge_target + Vector3.UP * 0.02
	climb_tween = create_tween()
	climb_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	climb_tween.set_trans(Tween.TRANS_SINE)
	climb_tween.tween_property(self, "global_position:y", end.y, climb_up_time).set_ease(Tween.EASE_OUT)
	climb_tween.tween_property(self, "global_position", end, climb_forward_time).set_ease(Tween.EASE_IN_OUT)
	climb_tween.finished.connect(func(): change_state(State.MOVE))
 
 
# ---------------------------------------------------------------------------
# ESTADO: PUSH_PULL (empujar y jalar cajas)
# ---------------------------------------------------------------------------
 
func _find_pushable() -> Dictionary:
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3.UP * 0.5
	var query := PhysicsRayQueryParameters3D.create(origin, origin + get_facing_direction() * push_reach)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return {}
 
	var body = hit.collider
	if not (body is CharacterBody3D and body.is_in_group("pushable")):
		return {}
 
	var normal: Vector3 = hit.normal
	normal.y = 0.0
	if normal.length() < 0.5:
		return {}
 
	return {"box": body, "axis": -normal.normalized()}
 
 
func _state_push_pull(delta: float) -> void:
	if not Input.is_action_pressed("action") or not is_instance_valid(grabbed_box):
		change_state(State.MOVE)
		return
 
	apply_gravity(delta)
	velocity.x = 0.0
	velocity.z = 0.0
	move_and_slide()
	if not is_on_floor():
		change_state(State.MOVE)
		return
 
	model.rotation.y = atan2(-grab_axis.x, -grab_axis.z)
 
	if absf(_flat_distance_to(grabbed_box) - grab_distance) > push_release_tolerance:
		change_state(State.MOVE)
		return
 
	var along := get_camera_direction().dot(grab_axis)
	if absf(along) < 0.3:
		return
 
	var direction := signf(along)
	var motion := grab_axis * direction * push_speed * delta
	var actual := motion
 
	if direction > 0.0:
		var box_hit := grabbed_box.move_and_collide(motion)
		if box_hit:
			actual = box_hit.get_travel()
		move_and_collide(actual)
	else:
		var player_hit := move_and_collide(motion)
		if player_hit:
			actual = player_hit.get_travel()
		grabbed_box.move_and_collide(actual)
 
 
func _flat_distance_to(body: Node3D) -> float:
	var offset := body.global_position - global_position
	offset.y = 0.0
	return offset.length()
 
 
# ---------------------------------------------------------------------------
# ESTADO: CLIMB (trepar paredes y escaleras marcadas con ClimbZone)
# ---------------------------------------------------------------------------
 
func add_climb_zone(zone: Node3D) -> void:
	if not climb_zones.has(zone):
		climb_zones.append(zone)
 
 
func remove_climb_zone(zone: Node3D) -> void:
	climb_zones.erase(zone)
 
 
func _try_start_climb() -> bool:
	if climb_cooldown_timer > 0.0 or climb_zones.is_empty():
		return false
 
	var wish := get_camera_direction()
	if wish.length() < 0.1:
		return false
 
	for zone in climb_zones:
		if not is_instance_valid(zone):
			continue
		var n: Vector3 = zone.get_normal()
		if wish.dot(-n) < 0.5:
			continue
 
		var origin := global_position + Vector3.UP * 1.0
		var query := PhysicsRayQueryParameters3D.create(origin, origin - n * climb_reach)
		query.exclude = [get_rid()]
		if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			continue
 
		climb_zone = zone
		climb_normal = n
		change_state(State.CLIMB)
		return true
 
	return false
 
 
func _wall_at(offset: Vector3) -> Dictionary:
	var origin := global_position + Vector3.UP * 1.0 + offset
	var query := PhysicsRayQueryParameters3D.create(origin, origin - climb_normal * climb_reach)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)
 
 
func _state_climb(delta: float) -> void:
	if not is_instance_valid(climb_zone):
		change_state(State.MOVE)
		return
 
	# Mantenerse pegado a la pared real
	var wall := _wall_at(Vector3.ZERO)
	if not wall.is_empty():
		var wall_n: Vector3 = wall.normal
		wall_n.y = 0.0
		wall_n = wall_n.normalized()
		var anchor: Vector3 = wall.position + wall_n * climb_hang_distance
		global_position.x = lerpf(global_position.x, anchor.x, 20.0 * delta)
		global_position.z = lerpf(global_position.z, anchor.z, 20.0 * delta)
 
	# Saltar para soltarse de la pared
	if Input.is_action_just_pressed("jump"):
		velocity = climb_normal * 4.0 + Vector3.UP * jump_velocity * 0.7
		climb_cooldown_timer = 0.5
		change_state(State.MOVE)
		return
 
	var move_input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var right := (-climb_normal).cross(Vector3.UP).normalized()
	var h := move_input.x
	var v := -move_input.y  # W = subir, S = bajar
 
	# De lado: solo mientras haya pared
	if absf(h) > 0.1 and _wall_at(right * signf(h) * 0.45).is_empty():
		h = 0.0
 
	# Arriba: si ya no hay pared, llegó a la cima y se sube al borde
	if v > 0.1 and _wall_at(Vector3.UP * 0.3).is_empty():
		if _try_mantle():
			return
		v = 0.0
 
	velocity = right * h * climb_speed + Vector3.UP * v * climb_speed
	move_and_slide()
 
	# Abajo: al tocar el piso se suelta
	if v < -0.1 and is_on_floor():
		climb_cooldown_timer = 0.4
		change_state(State.MOVE)
 
 
func _try_mantle() -> bool:
	var space := get_world_3d().direct_space_state
	var base := global_position - climb_normal * 0.6
	var query := PhysicsRayQueryParameters3D.create(base + Vector3.UP * 2.2, base + Vector3.UP * 0.3)
	query.exclude = [get_rid()]
	var top := space.intersect_ray(query)
	if top.is_empty() or top.normal.y < 0.7:
		return false
 
	var top_pos: Vector3 = top.position
	var clear_query := PhysicsRayQueryParameters3D.create(
		top_pos + Vector3.UP * 0.1,
		top_pos + Vector3.UP * standing_height
	)
	clear_query.exclude = [get_rid()]
	if not space.intersect_ray(clear_query).is_empty():
		return false
 
	ledge_target = top_pos
	ledge_normal = climb_normal
	climb_cooldown_timer = 1.0
	change_state(State.LEDGE_CLIMB)
	return true
 
 
# ---------------------------------------------------------------------------
# ESTADO: HANG (colgarse de un pasamanos y avanzar)
# ---------------------------------------------------------------------------
 
func add_hang_zone(zone: Node3D) -> void:
	if not hang_zones.has(zone):
		hang_zones.append(zone)
 
 
func remove_hang_zone(zone: Node3D) -> void:
	hang_zones.erase(zone)
 
 
func _try_start_hang() -> bool:
	if hang_cooldown_timer > 0.0 or hang_zones.is_empty():
		return false
	if is_on_floor() or not Input.is_action_pressed("action"):
		return false
 
	var hands_y := global_position.y + hang_hand_height
	for zone in hang_zones:
		if not is_instance_valid(zone):
			continue
		if absf(hands_y - zone.get_bar_height()) <= hang_grab_tolerance:
			hang_zone = zone
			change_state(State.HANG)
			return true
 
	return false
 
 
func _state_hang(delta: float) -> void:
	if not Input.is_action_pressed("action") or not is_instance_valid(hang_zone):
		change_state(State.MOVE)
		return
 
	var target_y: float = hang_zone.get_bar_height() - hang_hand_height
	global_position.y = lerpf(global_position.y, target_y, 15.0 * delta)
 
	var direction := get_camera_direction()
	var desired := global_position + direction * hang_speed * delta
	var clamped: Vector3 = hang_zone.clamp_to_footprint(desired)
	var step := clamped - global_position
	step.y = 0.0
 
	velocity = (step / delta).limit_length(hang_speed)
	velocity.y = 0.0
	move_and_slide()
	face_direction(direction, delta)
 
 
# ---------------------------------------------------------------------------
# ESTADO: ROPE (cuerdas que se balancean solas)
# ---------------------------------------------------------------------------
 
## Las cuerdas nos avisan cuando estamos cerca de ellas
func add_rope(r: Node3D) -> void:
	if not ropes.has(r):
		ropes.append(r)
 
 
func remove_rope(r: Node3D) -> void:
	ropes.erase(r)
 
 
## En el aire, si las manos pasan cerca de una cuerda, se agarra sola
func _try_grab_rope() -> bool:
	if rope_cooldown_timer > 0.0 or ropes.is_empty() or is_on_floor():
		return false
 
	var hands := global_position + Vector3.UP * rope_hand_height
	for r in ropes:
		if not is_instance_valid(r):
			continue
		var hit: Dictionary = r.get_closest_point(hands)
		if hands.distance_to(hit.point) <= rope_grab_radius:
			rope = r
			rope_grab_length = hit.distance
			change_state(State.ROPE)
			return true
 
	return false
 
 
## Punto de la cuerda al que está agarrado el jugador
func _rope_hold_point() -> Vector3:
	if not is_instance_valid(rope):
		return global_position
	return rope.get_point_at_distance(rope_grab_length)
 
 
func _state_rope(delta: float) -> void:
	if not is_instance_valid(rope):
		change_state(State.MOVE)
		return
 
	# Seguir el punto de la cuerda y calcular su velocidad (para el impulso al soltarse)
	var hold := _rope_hold_point()
	if delta > 0.0:
		rope_velocity = (hold - rope_prev_point) / delta
	rope_prev_point = hold
 
	var target := hold - Vector3.UP * rope_hand_height
	global_position = global_position.lerp(target, clampf(30.0 * delta, 0.0, 1.0))
 
	# Mirar hacia donde apunta la cuerda (-Z), que es hacia la plataforma de llegada
	var forward := -rope.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	model.rotation.y = atan2(-forward.x, -forward.z)
 
	# Saltar para soltarse: conserva el impulso del balanceo
	if Input.is_action_just_pressed("jump"):
		var launch := rope_velocity * rope_release_boost
		launch += forward * rope_jump_forward + Vector3.UP * rope_jump_up
		velocity = launch.limit_length(rope_max_launch_speed)
		change_state(State.MOVE)
 
 
# ---------------------------------------------------------------------------
# FUNCIONES COMPARTIDAS (las usan varios estados)
# ---------------------------------------------------------------------------
 
func apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
 
 
func try_jump() -> void:
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity
 
 
## Dirección que el jugador pide con WASD, relativa a la cámara
func get_camera_direction() -> Vector3:
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := camera_pivot.global_transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)
	direction.y = 0.0
	return direction.normalized()
 
 
## Hacia dónde está mirando el modelo (en horizontal)
func get_facing_direction() -> Vector3:
	var forward := -model.global_transform.basis.z
	forward.y = 0.0
	return forward.normalized()
 
 
func move_horizontal(direction: Vector3, speed: float, delta: float) -> void:
	var accel := acceleration
	if not is_on_floor():
		# En el aire, sin pedir dirección, se conserva el impulso (saltos y cuerdas)
		if direction.length() < 0.1:
			return
		accel = air_acceleration
 
	var target := direction * speed
	velocity.x = move_toward(velocity.x, target.x, accel * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * delta)
 
 
func face_direction(direction: Vector3, delta: float) -> void:
	if direction.length() > 0.1:
		var target_angle := atan2(-direction.x, -direction.z)
		model.rotation.y = lerp_angle(model.rotation.y, target_angle, turn_speed * delta)
 
 
# ---------------------------------------------------------------------------
# CHECKPOINTS Y RESPAWN
# ---------------------------------------------------------------------------
 
func set_checkpoint(pos: Vector3) -> void:
	respawn_position = pos
 
 
func respawn() -> void:
	global_position = respawn_position
	velocity = Vector3.ZERO
	change_state(State.MOVE)
	_snap_camera()
 
