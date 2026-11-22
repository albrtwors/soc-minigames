extends Resource
class_name PathfinderVFSNodeData

@export_enum("directorio", "archivo", "enlace") var tipo: String = "directorio"
@export var ruta: String = "/"
@export_multiline var contenido: String = ""
@export var enlace: String = ""
@export var oculto: bool = false
@export var bloqueado: bool = false
@export_range(0, 7) var permiso: int = 4
