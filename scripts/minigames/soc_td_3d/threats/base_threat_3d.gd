# res://scripts/minigames/soc_td_3d/threats/base_threat_3d.gd
# ============================================================
# AMENAZA BASE — "threats/base_threat_3d.tscn"
# ============================================================
# Clase padre de TODAS las amenazas. Maneja: vida, movimiento, ataque
# frontal, cuarentena (lento) y el modelo 3D.
#
# MODELO 3D (convención para cambiar el modelo fácilmente):
#   - Exporta `model_scene: PackedScene`. Asígnalo en el inspector al
#     .tscn de tu modelo (res://scenes/models/robots/robot_with_attack.tscn).
#   - Si existe un nodo hijo llamado "base_robot" con script RobotModel,
#     se usa ese (compatibilidad). Si no, se crea un ModelSlot3D con
#     `model_scene` recargado directamente en "ModelSlot".
#   - Convenio de animaciones (clips del AnimationPlayer del modelo):
#       * "walking"  -> avanza / se desplaza
#       * "punching" -> ataca / golpea
#       * "idle"     -> reposo
#       * "destroy"  -> muerte / destrucción
#       * "spawn"    -> aparición
#   - Para cambiar el modelo de una amenaza concreta, sobreescribe
#     `model_scene` en la escena hija (o en su script en _ready).
extends Area3D
class_name BaseThreat3D

const EXPLOSION_SCENE: PackedScene = preload("res://scenes/minigames/soc_td_3d/explosion_balls_3d.tscn")

signal amenaza_muerta(amenaza: Node3D)
signal cruzo_perimetro(amenaza: Node3D)

@export var id_amenaza: String = "base"
@export var hp_max: float = 50.0
var hp: float = 50.0

@export var lane: int = 0
@export var velocidad: float = 1.0
@export var puntos: int = 10
@export var sigilosa: bool = false
@export var dano_ataque: float = 8.0
@export var intervalo_ataque: float = 1.0

## Color del cuerpo del robot. Se aplica al modelo en _ready (cada
## amenaza hija lo sobreescribe para distinguirse).
@export var color_cuerpo: Color = Color(0.2236, 0.0, 0.9098)

## Escena del modelo 3D de la amenaza. Cámbiala para usar otro modelo
## sin tocar lógica.
@export var model_scene: PackedScene

## Nodo del modelo. Puede ser el RobotModel legacy (base_robot) o un
## ModelSlot3D creado al vuelo (ModelSlot).
var model: Node3D
var model_slot: ModelSlot3D
var _factor_velocidad: float = 1.0
var _timer_lento: Timer
var _puede_moverse: bool = true
var _atacando: bool = false
var _destruida: bool = false

# Lógica de RayCast y temporizador de ataque
var _raycast_frontal: RayCast3D
var _timer_ataque: float = 0.0


func _ready() -> void:
	hp = hp_max
	_setup_modelo()
	_cambiar_animacion("walking")
	_cambiar_color()
	collision_layer = 2   # Capa 2: Amenazas
	collision_mask = 1    # Capa 1: Defensas / Nodos construidos

	_configurar_raycast()


## Configura el modelo 3D de la amenaza, priorizando la convención.
func _setup_modelo() -> void:
	# Prioridad 1: si el usuario asignó model_scene (convención), se usa ese
	# modelo, cargándolo en un ModelSlot3D.
	if model_scene:
		model_slot = get_node_or_null("ModelSlot") as ModelSlot3D
		if model_slot == null:
			model_slot = ModelSlot3D.new()
			model_slot.name = "ModelSlot"
			add_child(model_slot)
		model_slot.setup_modelo(model_scene)
		model = model_slot
		return

	# Prioridad 2: compatibilidad con "base_robot" (RobotModel legacy).
	if has_node("base_robot"):
		var legacy := $base_robot
		if legacy is RobotModel or legacy is Node3D:
			model = legacy
			model_slot = legacy as ModelSlot3D
			return

	# Prioridad 3: si ya existe un ModelSlot (p. ej. con model_scene puesto
	# desde el editor directamente en el nodo ModelSlot), se reutiliza.
	model_slot = get_node_or_null("ModelSlot") as ModelSlot3D
	if model_slot == null:
		model_slot = ModelSlot3D.new()
		model_slot.name = "ModelSlot"
		add_child(model_slot)
	model = model_slot
	if model_slot.model_scene:
		model_slot.setup_modelo()


func _configurar_raycast() -> void:
	if has_node("RayCast3D"):
		_raycast_frontal = $RayCast3D
	else:
		_raycast_frontal = RayCast3D.new()
		_raycast_frontal.name = "RayCast3D"
		add_child(_raycast_frontal)

	_raycast_frontal.target_position = Vector3(-0.8, 0.0, 0.0)
	_raycast_frontal.collision_mask = 1
	_raycast_frontal.collide_with_areas = true
	_raycast_frontal.collide_with_bodies = true
	_raycast_frontal.enabled = true


func _physics_process(delta: float) -> void:
	if hp <= 0.0:
		return

	# Chequeo de colisión frontal
	var atacando := false
	if _raycast_frontal and _raycast_frontal.is_colliding():
		var colisionador = _raycast_frontal.get_collider()
		var defensa := _obtener_instancia_defensa(colisionador)

		if defensa and is_instance_valid(defensa):
			atacando = true
			if not _atacando:
				_atacando = true
				_cambiar_animacion("punching")
			_procesar_ataque(defensa, delta)

	if not atacando:
		if _atacando:
			_atacando = false
			_cambiar_animacion("walking")
		_timer_ataque = 0.0

		# Movimiento regular en -X
		if _puede_moverse:
			position.x -= velocidad * _factor_velocidad * delta


func _cambiar_animacion(nombre: String) -> void:
	if model_slot and model_slot.has_method("reproducir_animacion"):
		model_slot.reproducir_animacion(nombre)
	elif model and model.has_method("reproducir"):
		model.reproducir(nombre)


func _cambiar_color() -> void:
	if model_slot and model_slot.has_method("cambiar_color"):
		model_slot.cambiar_color(color_cuerpo)
	elif model and model.has_method("cambiar_color"):
		model.cambiar_color(color_cuerpo)


func _obtener_instancia_defensa(colisionador: Object) -> Node:
	if not colisionador:
		return null
	if colisionador is BaseDefense3D:
		return colisionador
	if colisionador is Node and colisionador.get_parent() is BaseDefense3D:
		return colisionador.get_parent()
	return null


func _procesar_ataque(defensa: Node, delta: float) -> void:
	_timer_ataque += delta
	if _timer_ataque >= intervalo_ataque:
		_timer_ataque = 0.0
		if defensa.has_method("tomar_dano"):
			defensa.tomar_dano(dano_ataque)


func set_puede_moverse(b: bool) -> void:
	_puede_moverse = b


func get_spawn_token_position() -> Vector3:
	if has_node("SpawnTokenPoint"):
		return $SpawnTokenPoint.global_position

	var max_y: float = global_position.y
	var meshes := find_children("*", "MeshInstance3D", true, false)

	for m in meshes:
		var mesh_node := m as MeshInstance3D
		if mesh_node and mesh_node.visible:
			var aabb := mesh_node.get_aabb()
			var tope_local := aabb.position + Vector3(0.0, aabb.size.y, 0.0)
			var tope_global := mesh_node.global_transform * tope_local
			if tope_global.y > max_y:
				max_y = tope_global.y

	if max_y == global_position.y:
		max_y += 1.2

	return Vector3(global_position.x, max_y + 0.3, global_position.z)


func set_lento(factor: float, duracion: float) -> void:
	_factor_velocidad = minf(_factor_velocidad, factor)
	if _timer_lento:
		_timer_lento.stop()
		_timer_lento.start(duracion)
	else:
		_timer_lento = Timer.new()
		_timer_lento.one_shot = true
		_timer_lento.wait_time = duracion
		_timer_lento.timeout.connect(func(): _factor_velocidad = 1.0)
		add_child(_timer_lento)
		_timer_lento.start()


func set_detectable(detectable: bool) -> void:
	sigilosa = not detectable


func puede_ser_detectado() -> bool:
	return not sigilosa


func tomar_dano(cant: float) -> bool:
	if hp <= 0.0:
		return false
	hp = maxf(0.0, hp - cant)
	if hp <= 0.0:
		amenaza_muerta.emit(self)
		destruir()
		return true
	return false


func cruzar_perimetro() -> void:
	cruzo_perimetro.emit(self)


func destruir() -> void:
	if _destruida or not is_inside_tree():
		return
	_destruida = true
	set_physics_process(false)
	_generar_explosion()

	if model_slot and model_slot.has_method("tiene_animacion") and model_slot.tiene_animacion("destroy"):
		model_slot.reproducir_animacion("destroy", false)
		var timer := get_tree().create_timer(0.4)
		timer.timeout.connect(queue_free)
	else:
		queue_free()


func _generar_explosion() -> void:
	var explosion = EXPLOSION_SCENE.instantiate()
	if not explosion or not get_tree().current_scene:
		return
	get_tree().current_scene.add_child(explosion)
	explosion.global_position = global_position + Vector3(0.0, 0.55, 0.0)
	explosion.empezar(color_cuerpo, 18)
