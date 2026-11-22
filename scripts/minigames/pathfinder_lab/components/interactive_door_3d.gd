extends Node3D
class_name InteractiveDoor3D

signal puerta_abierta(id_puerta: String)

@export var id_puerta: String = "puerta"
@export var rutas_bloqueadas: Array[String] = []
@export var reglas: Array[PathfinderDoorRule] = []
@export var nodo_puerta: NodePath = ^"Puerta"
@export var nodo_colision: NodePath = ^"CollisionShape3D"
@export var color_abierta: Color = Color(0.1, 1.0, 0.3)
@export var color_cerrada: Color = Color(1.0, 0.2, 0.15)
@export var altura_apertura: float = 3.0
@export var abierta: bool = false

var _puerta: MeshInstance3D
var _colision: CollisionShape3D
var _posicion_cerrada: Vector3
var _tween: Tween

func _ready() -> void:
	_puerta = get_node_or_null(nodo_puerta) as MeshInstance3D
	_colision = get_node_or_null(nodo_colision) as CollisionShape3D
	if _puerta != null:
		_posicion_cerrada = _puerta.position
	_aplicar_estado()

func conectar_parser(parser: PathfinderCommandParser) -> void:
	parser.archivo_leido.connect(_on_archivo_leido)
	parser.comando_ejecutado.connect(_on_comando_ejecutado)
	parser.directorio_cambiado.connect(_on_directorio_cambiado)
	parser.permiso_cambiado.connect(_on_permiso_cambiado)

func bloquea_ruta(ruta: String) -> bool:
	if abierta:
		return false
	for bloqueada in rutas_bloqueadas:
		if _coincide_ruta(ruta, bloqueada):
			return true
	return false

func motivo_bloqueo(_ruta: String) -> String:
	return "cd: acceso bloqueado por puerta de seguridad: %s" % id_puerta

func abrir() -> void:
	if abierta:
		return
	abierta = true
	if _colision != null:
		_colision.disabled = true
	_aplicar_estado()
	if _puerta != null:
		if _tween != null:
			_tween.kill()
		_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween.tween_property(_puerta, "position", _posicion_cerrada + Vector3(0, altura_apertura, 0), 0.6)
	puerta_abierta.emit(id_puerta)

func cerrar() -> void:
	abierta = false
	if _colision != null:
		_colision.disabled = false
	if _puerta != null:
		if _tween != null:
			_tween.kill()
		_puerta.position = _posicion_cerrada
	_aplicar_estado()

func _coincide_ruta(ruta: String, base: String) -> bool:
	var limpia := base.rstrip("/")
	if limpia.is_empty():
		return false
	return ruta == limpia or ruta.begins_with(limpia + "/")

func _aplicar_estado() -> void:
	if _puerta == null:
		return
	var material := _puerta.get_active_material(0)
	if material is StandardMaterial3D:
		var copia := material.duplicate() as StandardMaterial3D
		var color := color_abierta if abierta else color_cerrada
		copia.albedo_color = color
		copia.emission_enabled = true
		copia.emission = color
		copia.emission_energy_multiplier = 3.0 if abierta else 1.2
		_puerta.set_surface_override_material(0, copia)

func _evaluar(tipo: String, valor: String) -> void:
	if abierta:
		return
	for regla in reglas:
		if regla == null or regla.tipo != tipo:
			continue
		if _regla_cumple(regla.valor, valor):
			abrir()
			return

func _regla_cumple(esperado: String, valor: String) -> bool:
	if esperado.is_empty():
		return true
	return valor == esperado or valor.begins_with(esperado + " ") or valor.ends_with(esperado)

func _on_archivo_leido(ruta: String, _contenido: String) -> void:
	_evaluar("leer_archivo", ruta)

func _on_comando_ejecutado(texto: String, nombre: String, argumento: String) -> void:
	_evaluar("ejecutar_comando", texto)
	_evaluar("ejecutar_comando", "%s %s" % [nombre, argumento])

func _on_directorio_cambiado(ruta: String) -> void:
	_evaluar("ruta_actual", ruta)

func _on_permiso_cambiado(ruta: String, lectura: bool) -> void:
	if lectura:
		_evaluar("permiso", ruta)
