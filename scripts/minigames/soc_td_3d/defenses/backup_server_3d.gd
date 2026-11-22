extends Node3D
class_name BackupServer3D

signal destruido(servidor: Node)

const EXPLOSION_SCENE: PackedScene = preload("res://scenes/minigames/soc_td_3d/explosion_balls_3d.tscn")

@export var lane: int = 0
@export var color_servidor: Color = Color(0.06, 0.12, 0.20, 1.0)
@export var color_explosion: Color = Color(1.0, 0.45, 0.12, 1.0)
@export var descripcion: String = "Servidor de respaldo: absorbe una brecha del perímetro y permite reiniciar la defensa del carril."

@onready var model_slot: ModelSlot3D = $ModelSlot

var consumido: bool = false

func _ready() -> void:
	model_slot.setup_modelo()
	_aplicar_color()

func _aplicar_color() -> void:
	if not model_slot or not model_slot.model_root:
		return

	var material := StandardMaterial3D.new()
	material.albedo_color = color_servidor
	material.emission_enabled = true
	material.emission = color_servidor
	material.emission_energy_multiplier = 0.8
	material.metallic = 0.5
	material.roughness = 0.6

	for nodo in model_slot.model_root.find_children("*", "MeshInstance3D", true, false):
		var malla := nodo as MeshInstance3D
		if not malla:
			continue
		malla.material_override = material
		if malla.mesh:
			for indice in range(malla.mesh.get_surface_count()):
				malla.set_surface_override_material(indice, material)

func destruir() -> void:
	if consumido:
		return
	consumido = true

	var explosion = EXPLOSION_SCENE.instantiate()
	if explosion:
		var padre := get_tree().current_scene
		if not padre:
			padre = get_parent()
		if padre:
			padre.add_child(explosion)
			explosion.global_position = _punto_explosion() + Vector3(0.0, 0.15, 0.0)
			explosion.radio = 1.2
			explosion.empezar(color_explosion, 24)

	destruido.emit(self)
	queue_free()


func _punto_explosion() -> Vector3:
	if not model_slot or not model_slot.model_root:
		return global_position + Vector3(0.0, 0.6, 0.0)

	var aabb := AABB()
	var primero := true
	for nodo in model_slot.model_root.find_children("*", "MeshInstance3D", true, false):
		var malla := nodo as MeshInstance3D
		if not malla or not malla.visible or not malla.mesh:
			continue
		var malla_aabb := malla.global_transform * malla.get_aabb()
		if primero:
			aabb = malla_aabb
			primero = false
		else:
			aabb = aabb.merge(malla_aabb)

	if primero:
		return global_position + Vector3(0.0, 0.6, 0.0)

	return Vector3(
		aabb.position.x + aabb.size.x * 0.5,
		aabb.position.y + aabb.size.y,
		aabb.position.z + aabb.size.z * 0.5
	)
