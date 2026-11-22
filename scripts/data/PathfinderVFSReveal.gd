extends Resource
class_name PathfinderVFSReveal

@export_enum("leer_archivo", "ejecutar_comando", "ruta_actual", "permiso") var tipo_disparo: String = "leer_archivo"
@export var valor_disparo: String = ""
@export var ruta_objetivo: String = ""
@export var nodo_escena: NodePath
