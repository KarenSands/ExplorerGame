extends CharacterBody3D
## Controlador del jugador con máquina de estados.
## Estados: MOVE, ROLL (rodar), LEDGE_CLIMB (trepar salientes), PUSH_PULL (cajas),
## CLIMB (trepar paredes y escaleras), HANG (pasamanos), ROPE (cuerdas)
## y HANG_JUMP (salto desde abajo de un pasamanos para agarrarse).
##
## Estructura de nodos esperada:
## Player (CharacterBody3D)   <- este script
##  ├─ CollisionShape3D       <- CapsuleShape3D (altura 1.8, radio 0.4), posición Y = 0.9
##  ├─ Model (Node3D)
##  └─ CameraPivot (Node3D)   <- cámara fija: se separa del jugador (top_level) y solo lo sigue
##      └─ SpringArm3D
##          └─ Camera3D

signal state_changed(old_state: State, new_state: State)

enum State { MOVE, ROLL, LEDGE_CLIMB, PUSH_PULL, CLIMB, HANG, ROPE, HANG_JUMP }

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
@export var climb_up_time := 1.0
@export var climb_forward_time := 0.4

@export_group("Empujar / jalar")
@export var push_speed := 1.5
@export var push_reach := 0.9
@export var push_release_tolerance := 0.5

@export_group("Trepar pared / escalera")
@export var climb_speed := 2.0
@export var climb_reach := 0.9
@export var climb_hang_distance := 0.45
@export var climb_top_check := 1.1   # altura (sobre el pecho) a la que se revisa si se acabó la pared; más alto = se sube al borde antes

@export_group("Pasamanos")
@export var hang_speed := 2.0
@export var hang_hand_height := 2.1
@export var hang_grab_tolerance := 0.2     # margen entre las manos y la barra para poder agarrarse
@export var hang_jump_grab_time := 1.0     # segundo de la animación en que las manos llegan a la barra: aquí se decide si se agarra
@export var hang_jump_takeoff := 0.0       # segundo en que los pies dejan el piso (0 = se detecta solo)
@export var hang_jump_max_rise := 1.8      # cuánto puede subir como máximo; si la barra está más alta, hace el salto normal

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
## Vista mientras está colgada del pasamanos: la cámara baja y mira hacia arriba, por debajo de las barras.
@export var camera_hang_height := 1.2     # igual que camera_height, pero colgada
@export_range(-89.0, 60.0) var camera_hang_pitch_deg := 5.0  # positivo = mira desde abajo hacia arriba
@export var camera_hang_speed := 4.0      # qué tan rápido cambia entre las dos vistas

@export_group("Animaciones")
## El AnimationPlayer que tiene tus animaciones. Si lo dejas vacío, se busca uno dentro de Model.
@export var animation_player: AnimationPlayer
@export var anim_blend := 0.15            # segundos de mezcla entre una animación y otra
## Nombres de las animaciones. Si cargaste cada .fbx como librería, basta el nombre del archivo
## (por ejemplo "Walking"): el script también prueba "Walking/mixamo_com".
@export var anim_idle := "Idle"
@export var anim_walk := "Catwalk Walk Forward"     # caminar lento (con Shift)
@export var anim_run := "Slow Run"     # moverse normal (sin Shift)
@export var anim_jump := "Jump"
@export var anim_roll := "Stand To Roll"
@export var anim_ledge_climb := "Climb up"
@export var anim_push := "Pushing"
@export var anim_pull := "Pull Heavy Object"
@export var anim_climb_up := "Climbing Up Wall"
@export var anim_climb_down := "Climbing Down Wall"
@export var anim_climb_left := "Left Shimmy"
@export var anim_climb_right := "Right Shimmy"
@export var anim_hang_jump := "Stand To Freehang"   # salto desde abajo del pasamanos
@export var anim_hang_drop := "Jump"   # caída al soltarse; si es la misma del salto, usa solo su segunda mitad
@export var anim_hang_idle := "Hanging Idle"
@export var anim_hang_move := "Right Shimmy"
@export var anim_rope := "Rope Swinging2"
## Velocidad de animaciones concretas (1 = normal, 0.5 = tarda el doble, 2 = la mitad).
## Ejemplo: "Idle" -> 0.7. No afecta a rodar ni a trepar saliente, que usan su propio tiempo.
@export var anim_speeds: Dictionary[String, float] = {}

var state: State = State.MOVE
var _anim_cache := {}                  # nombre pedido -> nombre real en el AnimationPlayer
var _current_anim := ""
var _last_climb_anim := ""            # para congelar la pose al quedarse quieto en la pared
var _mantle_warned := false
var respawn_position := Vector3.ZERO
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

var _camera_hang_blend := 0.0          # 0 = vista normal, 1 = vista de colgada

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
var _hang_zones_scanned := false
var _hang_jump_ready := false          # la animación existe y ya se midió
var _hang_jump_time := 0.0             # segundo de la animación por el que va
var _hang_jump_reach := 2.1            # altura de las manos (sobre los pies) en hang_jump_grab_time
var _hang_jump_takeoff := 0.0
var _hang_jump_from_y := 0.0
var _hang_from_jump := false           # colgado, pero todavía terminando la animación del salto

# Ajuste del modelo para que lo que se ve coincida con el cuerpo (manos en la barra)
var skeleton: Skeleton3D = null
var _hand_bones: Array[int] = []
var _foot_bones: Array[int] = []
var _hips_bone := -1
var _hips_prev := Vector3.ZERO
var _model_rest := Vector3.ZERO        # posición normal de Model
var _model_from := Vector3.ZERO        # posición de Model al cambiar de estado
var _model_blend := 1.0
var _standing_hips := 0.0              # altura normal de la cadera (en Idle)
var _dropping := false                 # cayendo después de soltarse del pasamanos
var _drop_landed := 0.0                # tiempo que lleva en el piso después de caer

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

	_setup_animation()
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
	return global_position + Vector3.UP * lerpf(camera_height, camera_hang_height, _camera_hang_blend)


## Coloca la cámara de golpe sobre el jugador (al empezar y al reaparecer)
func _snap_camera() -> void:
	_camera_hang_blend = 0.0
	spring_arm.rotation.x = deg_to_rad(camera_pitch_deg)
	camera_pivot.global_position = _camera_target()


func _update_camera(delta: float) -> void:
	# Colgada del pasamanos, pasa poco a poco a la vista desde abajo; al soltarse, regresa
	var hanging := 1.0 if state == State.HANG else 0.0
	_camera_hang_blend = lerpf(_camera_hang_blend, hanging, clampf(camera_hang_speed * delta, 0.0, 1.0))
	spring_arm.rotation.x = deg_to_rad(lerpf(camera_pitch_deg, camera_hang_pitch_deg, _camera_hang_blend))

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
		State.HANG_JUMP:
			_state_hang_jump(delta)

	_update_animation()
	_update_camera(delta)


func change_state(new_state: State) -> void:
	if new_state == state:
		return
	var old_state := state
	_dropping = false
	_exit_state(old_state)
	state = new_state
	_enter_state(new_state)
	_model_from = model.position
	_model_blend = 0.0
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
			_last_climb_anim = ""
			_mantle_warned = false
		State.HANG:
			velocity = Vector3.ZERO
			_snap_body_to_bar()
		State.HANG_JUMP:
			velocity = Vector3.ZERO
			_hang_jump_time = 0.0
			_hang_jump_from_y = global_position.y
			_hips_prev = _hips_offset()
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
			_hang_from_jump = false
			hang_cooldown_timer = 0.3
		State.ROPE:
			rope = null
			rope_cooldown_timer = 0.5


# ---------------------------------------------------------------------------
# ESTADO: MOVE (caminar / correr / saltar)
# ---------------------------------------------------------------------------

func _state_move(delta: float) -> void:
	# Saltar estando debajo de un pasamanos: salto especial con su propia animación
	if _try_start_hang_jump():
		return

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
		# Si sigue presionando rodar (y está en el piso), encadena otra rodada
		if Input.is_action_pressed("roll") and is_on_floor():
			roll_timer = roll_duration
			var dir := get_camera_direction()
			if dir.length() > 0.1:
				roll_direction = dir  # puede cambiar de dirección entre rodadas
			_restart_animation()
		elif _can_stand():
			change_state(State.MOVE)
			return
		else:
			speed = roll_speed * 0.5

	velocity.x = roll_direction.x * speed
	velocity.z = roll_direction.z * speed
	model.rotation.y = atan2(-roll_direction.x, -roll_direction.z)
	move_and_slide()


func _set_crouched(crouched: bool) -> void:
	if crouched:
		capsule.height = roll_height
		collision.position.y = roll_height / 2.0
		if animation_player == null:
			model.scale.y = 0.5  # sin animaciones, se aplasta la cápsula para que se note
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
	var boxes := get_tree().get_nodes_in_group("pushable")
	var nearest := INF
	for box in boxes:
		if not (box is CharacterBody3D):
			continue
		var to_box: Vector3 = box.global_position - global_position
		to_box.y = 0.0
		nearest = minf(nearest, to_box.length())
		if to_box.length() < 0.01:
			continue
		for dir: Vector3 in [to_box.normalized(), get_facing_direction()]:
			var result := KinematicCollision3D.new()
			if not test_move(global_transform, dir * push_reach, result, 0.001, true, 4):
				continue
			for i in result.get_collision_count():
				if result.get_collider(i) == box:
					var normal := result.get_normal(i)
					normal.y = 0.0
					if normal.length() > 0.5:
						return {"box": box, "axis": -normal.normalized()}

	if Input.is_action_just_pressed("action"):
		print("Empujar: cajas en el grupo pushable: %d, la más cercana a %.2f m del centro, ninguna tocable" % [boxes.size(), nearest])
	return {}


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
	if v > 0.1 and _wall_at(Vector3.UP * climb_top_check).is_empty():
		if _try_mantle():
			return
		# Si todavía no puede subirse al borde, sigue subiendo mientras el pecho tenga pared
		if _wall_at(Vector3.ZERO).is_empty():
			v = 0.0

	velocity = right * h * climb_speed + Vector3.UP * v * climb_speed
	move_and_slide()

	# Si al subir choca con la cabeza (por ejemplo, un piso que sobresale de la pared), intenta subirse al borde
	if v > 0.1 and get_real_velocity().y < climb_speed * 0.1:
		if _try_mantle():
			return

	# Abajo: al tocar el piso se suelta
	if v < -0.1 and is_on_floor():
		climb_cooldown_timer = 0.4
		change_state(State.MOVE)


func _try_mantle() -> bool:
	var space := get_world_3d().direct_space_state
	var info := ""

	# Busca la parte de arriba con rayos hacia abajo, a varias distancias dentro de la pared
	var top := {}
	for depth: float in [0.6, 0.8, 1.0, 1.3]:
		var base: Vector3 = global_position - climb_normal * depth
		var query := PhysicsRayQueryParameters3D.create(
			base + Vector3.UP * 3.0, base + Vector3.UP * 0.3, collision_mask, [get_rid()])
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			info += " [%.1f: nada]" % depth
		else:
			info += " [%.1f: %s normal %s]" % [depth, hit.collider.name, hit.normal]
			if hit.normal.y >= 0.7:
				top = hit
				break

	if top.is_empty():
		_mantle_debug("no encontré la parte de arriba." + info + " normal pared " + str(climb_normal))
		return _force_mantle()

	var top_pos: Vector3 = top.position
	var clear_query := PhysicsRayQueryParameters3D.create(
		top_pos + Vector3.UP * 0.1, top_pos + Vector3.UP * standing_height, collision_mask, [get_rid()])
	var blocker := space.intersect_ray(clear_query)
	if not blocker.is_empty():
		_mantle_debug("algo tapa el borde por encima: " + str(blocker.collider.name))
		return _force_mantle()

	ledge_target = top_pos
	ledge_normal = climb_normal
	climb_cooldown_timer = 1.0
	change_state(State.LEDGE_CLIMB)
	return true


## Plan B: sin rayos. Prueba con la cápsula real si cabe subiendo y avanzando hacia la pared.
func _force_mantle() -> bool:
	var step := -climb_normal * (climb_hang_distance + 0.6)
	for lift_h: float in [1.1, 1.5, 1.9, 2.3]:
		var lift: Vector3 = Vector3.UP * lift_h
		var t := global_transform
		if test_move(t, lift):
			continue  # la cabeza choca al subir tanto
		t.origin += lift
		if test_move(t, step):
			continue  # todavía hay pared delante a esa altura
		ledge_target = t.origin + step
		ledge_normal = climb_normal
		climb_cooldown_timer = 1.0
		change_state(State.LEDGE_CLIMB)
		return true
	return false


## Imprime una sola vez por trepada por qué no se pudo subir al borde
func _mantle_debug(msg: String) -> void:
	if not _mantle_warned:
		_mantle_warned = true
		print("Trepar borde: ", msg)


# ---------------------------------------------------------------------------
# ESTADO: HANG (colgarse de un pasamanos y avanzar)
# ---------------------------------------------------------------------------

func add_hang_zone(zone: Node3D) -> void:
	if not hang_zones.has(zone):
		hang_zones.append(zone)


func remove_hang_zone(_zone: Node3D) -> void:
	pass  # se conservan todas: si está al alcance se revisa con las manos, no con la cápsula


## Todos los pasamanos del nivel. No se espera a que la cápsula toque la zona, porque
## las manos llegan a la barra antes que la cápsula.
func _get_hang_zones() -> Array:
	if not _hang_zones_scanned:
		_hang_zones_scanned = true
		for area in get_tree().root.find_children("*", "Area3D", true, false):
			if area.has_method("get_bar_height") and area.has_method("clamp_to_footprint"):
				add_hang_zone(area)
	hang_zones = hang_zones.filter(func(z): return is_instance_valid(z))
	return hang_zones


## ¿El jugador está debajo (o encima) de la zona, visto desde arriba?
func _is_under_zone(zone: Node3D) -> bool:
	var offset: Vector3 = zone.clamp_to_footprint(global_position) - global_position
	offset.y = 0.0
	return offset.length() <= 0.3


## En un salto normal: con C presionada se agarra cuando las manos (brazos arriba) tocan la barra
func _try_start_hang() -> bool:
	if hang_cooldown_timer > 0.0 or is_on_floor() or not Input.is_action_pressed("action"):
		return false

	var hands_y := global_position.y + hang_hand_height
	for zone in _get_hang_zones():
		if absf(hands_y - zone.get_bar_height()) <= hang_grab_tolerance and _is_under_zone(zone):
			hang_zone = zone
			change_state(State.HANG)
			return true

	return false


# --- Salto desde abajo del pasamanos (HANG_JUMP) ---

func _try_start_hang_jump() -> bool:
	if not _hang_jump_ready or hang_cooldown_timer > 0.0:
		return false
	if not Input.is_action_just_pressed("jump") or not is_on_floor():
		return false

	for zone in _get_hang_zones():
		var bar_h: float = zone.get_bar_height() - global_position.y
		if bar_h < hang_hand_height or bar_h > _hang_jump_reach + hang_jump_max_rise:
			continue
		if _is_under_zone(zone):
			hang_zone = zone
			change_state(State.HANG_JUMP)
			return true

	return false


func _state_hang_jump(delta: float) -> void:
	if not is_instance_valid(hang_zone):
		change_state(State.MOVE)
		return

	_hang_jump_time += delta * float(anim_speeds.get(anim_hang_jump, 1.0))

	# El cuerpo avanza lo mismo que avanza la cadera en la animación
	var hips := _hips_offset()
	var advance := ((hips - _hips_prev) / delta).limit_length(4.0)
	_hips_prev = hips
	velocity.x = advance.x
	velocity.z = advance.z

	if _hang_jump_time < _hang_jump_takeoff:
		apply_gravity(delta)  # todavía está tomando impulso en el piso
		_hang_jump_from_y = global_position.y
	else:
		# Sube frenando, para que las manos lleguen a la barra justo en hang_jump_grab_time
		var u := clampf(inverse_lerp(_hang_jump_takeoff, hang_jump_grab_time, _hang_jump_time), 0.0, 1.0)
		var rise: float = maxf(hang_zone.get_bar_height() - _hang_jump_reach - _hang_jump_from_y, 0.0)
		var target_y := _hang_jump_from_y + rise * (1.0 - (1.0 - u) * (1.0 - u))
		velocity.y = (target_y - global_position.y) / delta
	move_and_slide()

	if _hang_jump_time < hang_jump_grab_time:
		return

	# Momento de decidir: con C presionada y las manos en la barra, se cuelga; si no, cae
	var reached: bool = global_position.y + _hang_jump_reach >= hang_zone.get_bar_height() - hang_grab_tolerance
	if reached and Input.is_action_pressed("action"):
		_hang_from_jump = true
		change_state(State.HANG)
		return

	velocity.y = 0.0
	hang_cooldown_timer = 0.3
	_drop_from_bar()


## Se suelta del pasamanos y cae derecho desde donde se ve, sin el brinco de la animación de salto
func _drop_from_bar() -> void:
	change_state(State.MOVE)
	if animation_player == null or _hips_bone < 0:
		return

	# El cuerpo se pone donde le toca según la altura a la que se ve la cadera
	var seen := model.global_position
	var feet_y := _bone_position(_hips_bone).y - _standing_hips
	move_and_collide(Vector3.UP * (feet_y - global_position.y))
	model.global_position = seen
	_model_from = model.position
	_dropping = true
	_drop_landed = 0.0

	_play(anim_hang_drop)
	var fall := _resolve_anim(anim_hang_drop)
	if fall != "" and anim_hang_drop == anim_jump:
		animation_player.seek(animation_player.get_animation(fall).length * 0.5)


## Pone el cuerpo en su lugar bajo la barra sin mover lo que se ve (el modelo se queda donde estaba)
func _snap_body_to_bar() -> void:
	var seen := model.global_position
	var target := global_position
	if _hang_from_jump and not _hand_bones.is_empty():
		target = _hands_position()
	target = hang_zone.clamp_to_footprint(target)
	target.y = hang_zone.get_bar_height() - hang_hand_height
	move_and_collide(target - global_position)
	model.global_position = seen


func _state_hang(delta: float) -> void:
	if not Input.is_action_pressed("action") or not is_instance_valid(hang_zone):
		_drop_from_bar()
		return

	# Primero termina la animación del salto; después ya puede avanzar
	if _hang_from_jump:
		_hang_jump_time += delta * float(anim_speeds.get(anim_hang_jump, 1.0))
		var length := animation_player.get_animation(_resolve_anim(anim_hang_jump)).length
		if _hang_jump_time < length - anim_blend:
			return
		_hang_from_jump = false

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


# ---------------------------------------------------------------------------
# ANIMACIONES
# ---------------------------------------------------------------------------

func _setup_animation() -> void:
	if animation_player == null:
		animation_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animation_player == null:
		push_warning("Player: no hay AnimationPlayer dentro de Model, el personaje no se animará.")
		return
	_setup_skeleton()


## Localiza los huesos de manos, pies y cadera, y mide la animación del salto al pasamanos
func _setup_skeleton() -> void:
	_model_rest = model.position
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		push_warning("Player: no hay Skeleton3D dentro de Model, no se usarán las manos reales.")
		return
	skeleton = found[0]
	for side in ["Left", "Right"]:
		var hand := _find_bone([side + "HandMiddle1", side + "Hand"])
		if hand >= 0:
			_hand_bones.append(hand)
		var foot := _find_bone([side + "ToeBase", side + "Foot"])
		if foot >= 0:
			_foot_bones.append(foot)
	_hips_bone = _find_bone(["Hips"])

	if _hand_bones.is_empty() or _hips_bone < 0:
		push_warning("Player: no encontré los huesos de manos o cadera, el salto al pasamanos será el normal.")
		return
	var idle := _resolve_anim(anim_idle)
	if idle != "":
		animation_player.play(idle, 0.0)
		animation_player.seek(0.0, true)
	_standing_hips = _bone_position(_hips_bone).y - global_position.y
	animation_player.stop()
	_measure_hang_jump()
	animation_player.mixer_applied.connect(_align_model)


## Acepta los nombres de Mixamo ("mixamorig_LeftHand", "mixamorig:LeftHand") y "LeftHand"
func _find_bone(names: Array) -> int:
	for bone_name: String in names:
		for prefix in ["mixamorig_", "mixamorig:", ""]:
			var idx := skeleton.find_bone(prefix + bone_name)
			if idx >= 0:
				return idx
	return -1


func _bone_position(bone: int) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin


## Punto medio entre las dos manos
func _hands_position() -> Vector3:
	var sum := Vector3.ZERO
	for bone in _hand_bones:
		sum += _bone_position(bone)
	return sum / _hand_bones.size()


## Cuánto se aleja la cadera del centro del modelo por la animación (en horizontal)
func _hips_offset() -> Vector3:
	if _hips_bone < 0:
		return Vector3.ZERO
	var offset := _bone_position(_hips_bone) - model.global_position
	offset.y = 0.0
	return offset


## Recorre la animación una vez al empezar para saber a qué altura llegan las manos
## y en qué momento se despegan los pies
func _measure_hang_jump() -> void:
	var real := _resolve_anim(anim_hang_jump)
	if real == "":
		return
	animation_player.play(real, 0.0)
	var takeoff := 0.0
	if not _foot_bones.is_empty():
		var ground := INF
		var t := 0.0
		while t < hang_jump_grab_time:
			animation_player.seek(t, true)
			var low := INF
			for bone in _foot_bones:
				low = minf(low, _bone_position(bone).y)
			if ground == INF:
				ground = low
			if low <= ground + 0.04:
				takeoff = t
			t += 0.02
	if hang_jump_takeoff > 0.0:
		takeoff = hang_jump_takeoff
	_hang_jump_takeoff = clampf(takeoff, 0.0, hang_jump_grab_time - 0.15)

	animation_player.seek(hang_jump_grab_time, true)
	_hang_jump_reach = _hands_position().y - global_position.y
	animation_player.stop()
	_current_anim = ""
	_hang_jump_ready = true
	print("Pasamanos: las manos llegan a %.2f m y despega en el segundo %.2f" % [_hang_jump_reach, _hang_jump_takeoff])


## Se llama justo después de que la animación mueve los huesos. Acomoda Model para que las manos
## queden exactamente en la barra (HANG) o la cadera sobre la cápsula (HANG_JUMP).
func _align_model() -> void:
	var target := _model_rest
	if state == State.HANG and is_instance_valid(hang_zone):
		var bar := Vector3(global_position.x, hang_zone.get_bar_height(), global_position.z)
		target = model.position + bar - _hands_position()
	elif state == State.HANG_JUMP:
		target = _model_rest - _hips_offset()
	_model_blend = minf(_model_blend + get_process_delta_time() / maxf(anim_blend, 0.01), 1.0)
	model.position = _model_from.lerp(target, _model_blend)

	# Al caer del pasamanos, la cadera baja con el cuerpo: se anula lo que la animación la suba
	if _dropping:
		model.position.y += global_position.y + _standing_hips - _bone_position(_hips_bone).y
		if is_on_floor():
			_drop_landed += get_process_delta_time()
		if _drop_landed > anim_blend * 2.0 or (_drop_landed > 0.0 and not is_on_floor()):
			_dropping = false
			_model_from = model.position
			_model_blend = 0.0


## Busca el nombre real de una animación (acepta "Walking" o "Walking/mixamo_com")
func _resolve_anim(anim_name: String) -> String:
	if _anim_cache.has(anim_name):
		return _anim_cache[anim_name]
	var found := ""
	for candidate in [anim_name, anim_name + "/mixamo_com", anim_name + "/mixamo.com"]:
		if animation_player.has_animation(candidate):
			found = candidate
			break
	if found == "":
		push_warning("Player: no encontré la animación '%s'." % anim_name)
	_anim_cache[anim_name] = found
	return found


## Reproduce una animación con mezcla. playing = false la deja congelada en su pose actual.
## fit_time > 0 ajusta la velocidad para que dure exactamente ese tiempo.
func _play(anim_name: String, playing := true, fit_time := 0.0) -> void:
	var real := _resolve_anim(anim_name)
	if real == "":
		return
	if real != _current_anim:
		_current_anim = real
		var speed: float = anim_speeds.get(anim_name, 1.0)
		if fit_time > 0.0:
			speed = animation_player.get_animation(real).length / fit_time
		# Si arranca congelada, sin mezcla (la mezcla también se congelaría a medias)
		animation_player.play(real, anim_blend if playing else 0.0, speed)
	animation_player.speed_scale = 1.0 if playing else 0.0


## Vuelve a empezar la animación actual desde el principio (por ejemplo, otra rodada)
func _restart_animation() -> void:
	if animation_player != null:
		animation_player.stop()  # la deja en el inicio
		_current_anim = ""       # así _update_animation la vuelve a reproducir este mismo frame


func _update_animation() -> void:
	if animation_player == null:
		return

	var flat_speed := Vector2(velocity.x, velocity.z).length()
	match state:
		State.MOVE:
			if not is_on_floor():
				_play(anim_hang_drop if _dropping and _drop_landed == 0.0 else anim_jump)
			elif flat_speed < 0.3:
				_play(anim_idle)
			elif Input.is_action_pressed("walk"):
				_play(anim_walk)  # con Shift: caminar lento
			else:
				_play(anim_run)
		State.ROLL:
			_play(anim_roll, true, roll_duration)
		State.LEDGE_CLIMB:
			_play(anim_ledge_climb, true, climb_up_time + climb_forward_time)
		State.PUSH_PULL:
			var along := get_camera_direction().dot(grab_axis)
			if along < -0.3:
				_play(anim_pull)
			elif along > 0.3:
				_play(anim_push)
			else:
				# Quieto agarrando la caja: se congela la pose de empujar
				var holding := anim_pull if _current_anim == _resolve_anim(anim_pull) else anim_push
				_play(holding, false)
		State.CLIMB:
			var right := (-climb_normal).cross(Vector3.UP).normalized()
			var up := velocity.y
			var side := velocity.dot(right)
			var moving := true
			if up > 0.1:
				_last_climb_anim = anim_climb_up
			elif up < -0.1:
				_last_climb_anim = anim_climb_down
			elif side > 0.1:
				_last_climb_anim = anim_climb_right
			elif side < -0.1:
				_last_climb_anim = anim_climb_left
			else:
				moving = false
			if _last_climb_anim == "":
				_last_climb_anim = anim_climb_up
			_play(_last_climb_anim, moving)
		State.HANG_JUMP:
			_play(anim_hang_jump)
		State.HANG:
			if _hang_from_jump:
				_play(anim_hang_jump)  # sigue la animación del salto hasta quedar colgada
			elif flat_speed > 0.2:
				_play(anim_hang_move)
			else:
				_play(anim_hang_idle)
		State.ROPE:
			_play(anim_rope)
