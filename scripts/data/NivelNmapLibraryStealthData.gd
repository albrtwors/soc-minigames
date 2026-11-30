extends NivelArcadeData
class_name NivelNmapLibraryStealthData

@export_group("Misión Radar")
@export var fase: int = 1
@export var nombre_fase: String = "RECONOCIMIENTO"
@export_multiline var briefing: String = ""
@export_multiline var descripcion_objetivo: String = ""
@export var subred: String = "192.168.10.0/28"
@export var umbral_ruido_max: int = 100
@export var flag_objetivo: String = ""

@export_group("Hosts")
## Cada host: {id, ip, activo, so, x, y, puertos:[{puerto, protocolo, estado, servicio, version, es_objetivo}]}
@export var hosts: Array[Dictionary] = []

@export_group("Compatibilidad")
@export_multiline var objetivo: String = ""
@export var pistas: Array[String] = []
@export var ancho_mundo: int = 1600
@export var alto_mundo: int = 1000
@export var velocidad_jugador: float = 240.0
@export var inicio_x: float = 0.0
@export var inicio_y: float = 0.0
@export var obstaculos: Array[Dictionary] = []
@export var zonas: Array[Dictionary] = []
@export var sensores: Array[Dictionary] = []
@export var objetivos: Array[Dictionary] = []
@export var duracion_movimiento_min: float = 0.5
@export var duracion_movimiento_max: float = 1.2
@export var radio_onda: float = 230.0
@export var deteccion_por_segundo: float = 18.0
@export var reduccion_deteccion: float = 12.0
@export var alerta_umbral: float = 100.0
@export var flag_final: String = ""
