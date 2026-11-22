extends NivelArcadeData
class_name PathfinderLevelData

@export_group("Identidad")
@export var fase: int = 1
@export var nombre_fase: String = "LABERINTO BASICO"
@export var inicio_ruta: String = "/home/agent"
@export var objetivo_ruta: String = "/var/escape"
@export_multiline var briefing: String = ""
@export_multiline var objetivo: String = ""
@export var pistas: Array[String] = []
@export var flag_ruta: String = "/var/escape/flag.txt"

@export_group("Mapa")
@export var mapa_escena: PackedScene
@export var nodo_inicio: NodePath = ^"Spawn"

@export_group("Sistema de Archivos")
@export var vfs_nodos: Array[PathfinderVFSNodeData] = []

@export_group("Vinculos de Escena")
@export var mapa_bindings: Array[PathfinderMapBinding] = []
@export var revelaciones: Array[PathfinderVFSReveal] = []
