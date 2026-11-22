extends Node3D
class_name DirectoryRoom3D

@export var ruta_vfs: String = "/"
@export var nodo_piso: NodePath = ^"Piso"
@export var nodo_bordes: NodePath = ^"Bordes"
@export var nodo_luz: NodePath = ^"Luz"
@export var nodo_etiqueta: NodePath = ^"Etiqueta"
@export var color_activo: Color = Color(0.0, 0.9, 1.0)
@export var color_inactivo: Color = Color(0.08, 0.16, 0.24)
@export var energia_activa: float = 2.5
@export var energia_inactiva: float = 0.4
@export var nodos_revelables: Array[NodePath] = []

var _bordes: Array[MeshInstance3D] = []
var _borde_materiales: Array[StandardMaterial3D] = []
var _luz: OmniLight3D
var _etiqueta: Label3D
var _activa: bool = false

func _ready() -> void:
	_luz = get_node_or_null(nodo_luz) as OmniLight3D
	_etiqueta = get_node_or_null(nodo_etiqueta) as Label3D
	var contenedor_bordes := get_node_or_null(nodo_bordes)
	if contenedor_bordes != null:
		for hijo in contenedor_bordes.get_children():
			if hijo is MeshInstance3D:
				var borde := hijo as MeshInstance3D
				var material := borde.get_active_material(0)
				if material is StandardMaterial3D:
					var copia := material.duplicate() as StandardMaterial3D
					borde.set_surface_override_material(0, copia)
					_bordes.append(borde)
					_borde_materiales.append(copia)
	if _etiqueta != null:
		_etiqueta.text = ruta_vfs
	_aplicar_estado()
	revelar(false)

func configurar_ruta(ruta: String) -> void:
	ruta_vfs = ruta
	if _etiqueta != null:
		_etiqueta.text = ruta

func establecer_activa(activa: bool) -> void:
	_activa = activa
	_aplicar_estado()

func esta_activa() -> bool:
	return _activa

func revelar(esta_visible: bool = true) -> void:
	for ruta in nodos_revelables:
		var nodo := get_node_or_null(ruta)
		if nodo is Node3D:
			nodo.visible = esta_visible

func _aplicar_estado() -> void:
	var color := color_activo if _activa else color_inactivo
	var energia := energia_activa if _activa else energia_inactiva
	if _luz != null:
		_luz.light_color = color
		_luz.light_energy = energia
	for material in _borde_materiales:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = energia
	if _etiqueta != null:
		_etiqueta.modulate = color if _activa else Color(0.5, 0.7, 0.8)
