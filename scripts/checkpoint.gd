extends Area3D
## Checkpoint: al pasar por aquí, el jugador guarda este punto como su reaparición.
## Estructura: Area3D (este script) -> CollisionShape3D (BoxShape3D, ej. 3 x 3 x 3)
## Opcional: agrega un MeshInstance3D como indicador visual (un poste, una bandera, etc.)

signal activated

@export var spawn_offset := Vector3(0.0, 1.0, 0.0)  # para que no reaparezca incrustado en el piso

var is_active := false


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	#print("CHECKPOINT LISTO: ", name, " | monitoring = ", monitoring)
	
func _physics_process(_delta: float) -> void:
	var cuerpos := get_overlapping_bodies()
	#if cuerpos.size() > 0:
		#print("Solapando con: ", cuerpos)

func _on_body_entered(body: Node3D) -> void:
	#print("Checkpoint tocado por: ", body.name)
	if body.has_method("set_checkpoint"):
		body.set_checkpoint(global_position + spawn_offset)
		if not is_active:
			is_active = true
			activated.emit()
	#else:
	#	push_warning("El cuerpo no tiene set_checkpoint()")
