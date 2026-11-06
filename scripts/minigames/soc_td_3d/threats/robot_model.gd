# res://scripts/minigames/soc_td_3d/threats/robot_model.gd
# ============================================================
# MODELO DEL ROBOT DE AMENAZA — hereda de ModelSlot3D
# ============================================================
# Mantiene la API anterior (reproducir / cambiar_color) pero ahora
# se basa en ModelSlot3D, por lo que:
#   - `model_scene` es exportado: cámbialo para usar otro modelo 3D.
#   - Se espera un AnimationPlayer en el modelo con clips del convenio:
#     "walking", "punching", "idle", "destroy", "spawn", "build".
#
# API de compatibilidad (igual que antes):
#   reproducir(nombre, en_bucle)   -> animación
#   cambiar_color(color)           -> pinta el cuerpo
#   get_mundo_aabb()               -> AABB en coordenadas globales
extends "res://scripts/minigames/soc_td_3d/model_slot_3d.gd"
class_name RobotModel

## Nombre del nodo que contiene el cuerpo del robot en el GLB.
@export var nombre_cuerpo: String = "Object_7"


func _ready() -> void:
	_cuerpo_nombre = nombre_cuerpo
	if not model_root:
		# Sin model_scene: el nodo base_robot YA contiene el GLB animado.
		# Localizamos su AnimationPlayer para conservar las animaciones.
		_buscar_animator(self)
	# Animación por defecto al entrar.
	reproducir_animacion("walking")


func _mapeo_animaciones() -> Dictionary:
	return {
		"walking": "walking",
		"punching": "punching",
		"idle": "idle",
		"destroy": "destroy",
		"spawn": "spawn",
		"build": "build",
	}


## API de compatibilidad con el antiguo RobotModel.
func reproducir(nombre: String, en_bucle: bool = true) -> void:
	reproducir_animacion(nombre, en_bucle)


## Devuelve el AABB del modelo en coordenadas globales.
func get_mundo_aabb() -> AABB:
	if not model_root:
		return AABB()
	return model_root.global_transform * model_root.get_aabb()
