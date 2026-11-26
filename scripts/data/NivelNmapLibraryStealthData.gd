extends NivelArcadeData
class_name NivelNmapLibraryStealthData

@export var fase: int = 1
@export var nombre_fase: String = "RECONOCIMIENTO"
@export_multiline var briefing: String = ""
@export_multiline var objetivo: String = ""
@export var pistas: Array[String] = []

@export_group("Librería")
@export var ancho_mundo: int = 1600
@export var alto_mundo: int = 1000
@export var velocidad_jugador: float = 240.0
@export var inicio_x: float = 0.0
@export var inicio_y: float = 0.0
@export var obstaculos: Array[Dictionary] = []
@export var zonas: Array[Dictionary] = []
@export var sensores: Array[Dictionary] = []
@export var hosts: Array[Dictionary] = []

@export_group("Misión")
@export var objetivos: Array[Dictionary] = []
@export_group("Visuales")
@export var duracion_movimiento_min: float = 0.5
@export var duracion_movimiento_max: float = 1.2
@export var radio_onda: float = 230.0
@export_group("Detección")
@export var deteccion_por_segundo: float = 18.0
@export var reduccion_deteccion: float = 12.0
@export var alerta_umbral: float = 100.0
@export var flag_final: String = ""
