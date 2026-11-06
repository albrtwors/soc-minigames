# res://scripts/minigames/soc_td_3d/model_slot_3d.gd
# ============================================================
# MODEL SLOT 3D — convención para intercambiar modelos 3D
# ============================================================
# Cualquier defensa / amenaza hereda de esta clase (o la usa como
# nodo hijo) para poder cargar un modelo 3D externo sin tocar lógica.
#
# CONVENCIÓN DE CAMBIO DE MODELO:
#   - Exporta `model_scene: PackedScene`. Asígnalo en el inspector al
#     .tscn de tu modelo (p. ej. res://scenes/models/server/server.tscn).
#   - El modelo instanciado DEBE tener un AnimationPlayer con clips cuyo
#     nombre siga el convenio del minigame:
#       * "walking"  -> camina / desplazamiento normal
#       * "punching" -> ataca / combate
#       * "idle"     -> reposo / colocada
#       * "destroy"  -> destrucción / muerte
#       * "spawn"    -> aparición
#       * "build"    -> construcción / despliegue
#   - `reproducir_animacion(nombre)` busca esas animaciones. Si el modelo
#     trae nombres distintos, sobreescribe `mapear_animacion()` en la
#     subclase para traducirlos.
#   - `cambiar_color(color)` busca un nodo marcador llamado "Body" o
#     "Object_*" y le pinta el material (opcional, puede no hacer nada).
#
# ESTRUCTURA TÍPICA DEL NODO:
#   MiEntidad (base_defense_3d.tscn / base_threat_3d.tscn)
#   └── ModelSlot (Node3D)          <- nodo exportado, aquí se instancia el modelo
#
# Para cambiar el modelo de una defensa/amenaza concreta, basta con
# sobreescribir `model_scene` en la escena que extiende la base.
extends Node3D
class_name ModelSlot3D

## Escena del modelo 3D a instanciar. Cámbiala en el inspector para
## sustituir el modelo sin tocar nada más.
@export var model_scene: PackedScene

## Nodo donde se instancia el modelo (se crea automáticamente).
var model_root: Node3D

## AnimationPlayer del modelo instanciado.
var _anim: AnimationPlayer

## Mapa de animaciones: nombre convenio -> nombre real en el modelo.
## Sobreescribe en la subclase si tu modelo usa otros nombres.
func _mapeo_animaciones() -> Dictionary:
	return {
		"walking": "walking",
		"punching": "punching",
		"idle": "idle",
		"destroy": "destroy",
		"spawn": "spawn",
		"build": "build",
	}

## Nodo que se considera el "cuerpo" del modelo para colorear.
var _cuerpo_nombre: String = "Body"


func setup_modelo(p_model_scene: PackedScene = null, cuerpo_nombre: String = "") -> void:
	if p_model_scene:
		model_scene = p_model_scene
	if cuerpo_nombre != "":
		_cuerpo_nombre = cuerpo_nombre
	_cargar_modelo()


func _cargar_modelo() -> void:
	if model_root:
		model_root.queue_free()

	if not model_scene:
		return

	model_root = model_scene.instantiate() as Node3D
	if not model_root:
		return

	add_child(model_root)
	model_root.name = "Model"
	_buscar_animator(model_root)
	_afirmar_a_y0()

	# Invoca el build/spawn de entrada si existe en el modelo.
	reproducir_animacion("build")


## Ajusta el modelo para que quede apoyado en Y=0 relativo al nodo.
func _afirmar_a_y0() -> void:
	if not model_root:
		return
	var aabb := _calcular_aabb(model_root)
	if aabb.size.y <= 0.0:
		return
	# El suelo del modelo es su punto mínimo; lo desplazamos a 0.
	var offset := aabb.position.y
	if absf(offset) > 0.001:
		model_root.position.y = -offset


## Recorre el árbol del modelo en busca del AnimationPlayer.
func _buscar_animator(nodo: Node) -> void:
	if nodo is AnimationPlayer:
		_anim = nodo as AnimationPlayer
		return
	for child in nodo.get_children():
		_buscar_animator(child)


func _calcular_aabb(nodo: Node) -> AABB:
	var aabb := AABB()
	var primero := true
	for m in nodo.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := m as MeshInstance3D
		if not mesh_node or not mesh_node.visible:
			continue
		var local_aabb := mesh_node.get_aabb()
		if local_aabb.size == Vector3.ZERO:
			continue
		var global_aabb := mesh_node.global_transform * local_aabb
		if primero:
			aabb = global_aabb
			primero = false
		else:
			aabb = aabb.merge(global_aabb)
	return aabb


## Reproduce una animación del modelo usando el convenio.
## Si el modelo no tiene esa animación, no hace nada (sin errores).
func reproducir_animacion(nombre: String, en_bucle: bool = true) -> void:
	if not _anim:
		return
	var nombre_real: String = _mapeo_animaciones().get(nombre, "")
	if nombre_real == "":
		nombre_real = nombre
	if not _anim.has_animation(nombre_real):
		return
	var clip: Animation = _anim.get_animation(nombre_real)
	if clip:
		clip.loop_mode = Animation.LOOP_LINEAR if en_bucle else Animation.LOOP_NONE
	_anim.play(nombre_real)


## ¿Tiene el modelo una animación concreta del convenio?
func tiene_animacion(nombre: String) -> bool:
	if not _anim:
		return false
	var nombre_real: String = _mapeo_animaciones().get(nombre, "")
	if nombre_real == "":
		nombre_real = nombre
	return _anim.has_animation(nombre_real)


## Pinta el cuerpo del modelo (nodo "Body" o el marcado). Opcional.
func cambiar_color(color: Color) -> void:
	if not model_root:
		return
	var cuerpo := _encontrar_cuerpo(model_root)
	if not cuerpo or not cuerpo.mesh:
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.5
	for idx in range(cuerpo.mesh.get_surface_count()):
		cuerpo.set_surface_override_material(idx, material)


func _encontrar_cuerpo(nodo: Node) -> MeshInstance3D:
	# Primero busca por nombre exportado.
	var by_name := nodo.find_child(_cuerpo_nombre, true, false)
	if by_name is MeshInstance3D:
		return by_name as MeshInstance3D
	# Luego por convenio Object_N.
	var objs := nodo.find_children("Object_*", "MeshInstance3D", true, false)
	if objs.size() > 0:
		return objs[0] as MeshInstance3D
	# Último recurso: primera MeshInstance3D visible.
	var meshes := nodo.find_children("*", "MeshInstance3D", true, false)
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi and mi.visible:
			return mi
	return null
