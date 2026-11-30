extends Node3D
signal minijuego_completado(puntos: int)

@export var nivel_inicial: PathfinderLevelData
@export var mapa_raiz: NodePath = ^"MapRoot"
@export var nodo_jugador: NodePath = ^"Player"
@export var nodo_terminal: NodePath = ^"TerminalConsole"

var data_nivel: PathfinderLevelData
var vfs: PathfinderVFS
var parser: PathfinderCommandParser
var partida_activa: bool = false
var puntos_actuales: int = 0
var puntos_por_acierto: int = 100
var penalizacion_error: int = 25
var tiempo_limite: float = 0.0

@onready var _mapa_raiz: Node3D = get_node_or_null(mapa_raiz) as Node3D
@onready var _jugador: PathfinderPlayer = get_node_or_null(nodo_jugador) as PathfinderPlayer
@onready var _terminal: PathfinderTerminalConsole = get_node_or_null(nodo_terminal) as PathfinderTerminalConsole

var _mapa_actual: Node3D
var _puertas: Array[InteractiveDoor3D] = []
var _habitaciones: Array[DirectoryRoom3D] = []
var _bindings: Dictionary = {}

func _ready() -> void:
	vfs = PathfinderVFS.new()
	parser = PathfinderCommandParser.new()
	parser.comando_ejecutado.connect(_on_comando_ejecutado)
	parser.directorio_cambiado.connect(_on_directorio_cambiado)
	parser.archivo_leido.connect(_on_archivo_leido)
	parser.permiso_cambiado.connect(_on_permiso_cambiado)
	parser.flag_leida.connect(_on_flag_leida)
	parser.salida.connect(_on_salida)
	parser.limpiar_solicitado.connect(_on_limpiar_solicitado)
	if _terminal != null:
		_terminal.comando_ingresado.connect(_on_comando_ingresado)
		_terminal.terminal_abierta.connect(_on_terminal_abierta)
		_terminal.terminal_cerrada.connect(_on_terminal_cerrada)
		_terminal.capturar_mouse_al_cerrar = false
		_terminal.actualizar_prompt("/")
	if nivel_inicial != null:
		inicializar_minijuego(nivel_inicial)
	else:
		_escribir("No hay nivel inicial configurado.", Color(1.0, 0.69, 0.13))

func inicializar_minijuego(data: NivelArcadeData) -> void:
	if not data is PathfinderLevelData:
		push_error("PathfinderMain requiere PathfinderLevelData")
		return
	data_nivel = data as PathfinderLevelData
	partida_activa = true
	puntos_actuales = 0
	puntos_por_acierto = data_nivel.puntos_por_acierto
	penalizacion_error = data_nivel.penalizacion_error
	tiempo_limite = data_nivel.tiempo_limite
	_cargar_mapa(data_nivel)
	vfs.inicializar(data_nivel)
	parser.configurar(vfs, data_nivel, Callable(self, "_validar_acceso_cd"))
	if _terminal != null:
		_terminal.capturar_mouse_al_cerrar = true
		_terminal.configurar(data_nivel.nombre_fase, data_nivel.objetivo)
		_terminal.limpiar()
		_terminal.actualizar_prompt(vfs.actual)
		_terminal.escribir("PATHFINDER LAB INICIADO", Color(0.15, 0.88, 0.78))
		_terminal.escribir("Escribe help para ver los comandos disponibles.", Color(0.42, 0.51, 0.6))
		_terminal.cerrar()
	if _jugador != null:
		_jugador.configurar_control(true, false)
		_posicionar_jugador()
	_actualizar_habitaciones()
	parser.ejecutar("pwd")

func detener_partida() -> void:
	partida_activa = false
	if _terminal != null:
		_terminal.capturar_mouse_al_cerrar = false
		_terminal.cerrar()
	if _jugador != null:
		_jugador.configurar_control(false, false)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func get_assistant_state() -> Dictionary:
	var directorio := vfs.actual if vfs != null else "/"
	var contenido: Array = vfs.listar(directorio) if vfs != null else []
	var habitaciones: Array[String] = []
	for habitacion in _habitaciones:
		habitaciones.append(habitacion.ruta_vfs)
	var puertas: Array[Dictionary] = []
	for puerta in _puertas:
		puertas.append({
			"ruta": puerta.ruta_vfs if "ruta_vfs" in puerta else "",
			"bloqueada": puerta.bloquea_ruta(directorio) if puerta.has_method("bloquea_ruta") else false,
			"motivo": puerta.motivo_bloqueo(directorio) if puerta.has_method("motivo_bloqueo") else "",
		})
	return {
		"minijuego": "pathfinder_lab",
		"estado": "completada" if puntos_actuales > 0 and not partida_activa else ("en_curso" if partida_activa else "detenida"),
		"fase": data_nivel.fase if data_nivel != null else 0,
		"nombre_fase": data_nivel.nombre_fase if data_nivel != null else "",
		"objetivo": data_nivel.objetivo if data_nivel != null else "",
		"puntos": puntos_actuales,
		"directorio_actual": directorio,
		"contenido_visible": contenido,
		"ruta_objetivo": data_nivel.objetivo_ruta if data_nivel != null else "",
		"ruta_flag": data_nivel.flag_ruta if data_nivel != null else "",
		"habitaciones": habitaciones,
		"puertas": puertas,
	}

func _cargar_mapa(data: PathfinderLevelData) -> void:
	if _mapa_raiz == null:
		return
	if _mapa_actual != null:
		_mapa_raiz.remove_child(_mapa_actual)
		_mapa_actual.queue_free()
		_mapa_actual = null
	_puertas.clear()
	_habitaciones.clear()
	_bindings.clear()
	if data.mapa_escena == null:
		return
	_mapa_actual = data.mapa_escena.instantiate() as Node3D
	if _mapa_actual == null:
		return
	_mapa_raiz.add_child(_mapa_actual)
	_aplicar_bindings(data)
	_recolectar_componentes()
	for puerta in _puertas:
		puerta.conectar_parser(parser)

func _aplicar_bindings(data: PathfinderLevelData) -> void:
	if _mapa_actual == null:
		return
	for binding in data.mapa_bindings:
		if binding == null:
			continue
		var nodo := _mapa_actual.get_node_or_null(binding.nodo_escena)
		if nodo == null:
			continue
		_bindings[binding.ruta_vfs] = nodo
		if binding.tipo == "habitacion" and nodo is DirectoryRoom3D:
			(nodo as DirectoryRoom3D).configurar_ruta(binding.ruta_vfs)

func _recolectar_componentes() -> void:
	_puertas.clear()
	_habitaciones.clear()
	if _mapa_actual != null:
		_recolectar_nodo(_mapa_actual)

func _recolectar_nodo(nodo: Node) -> void:
	if nodo is DirectoryRoom3D:
		_habitaciones.append(nodo as DirectoryRoom3D)
	elif nodo is InteractiveDoor3D:
		_puertas.append(nodo as InteractiveDoor3D)
	for hijo in nodo.get_children():
		_recolectar_nodo(hijo)

func _posicionar_jugador() -> void:
	if _jugador == null or _mapa_actual == null or data_nivel == null:
		return
	var inicio := _mapa_actual.get_node_or_null(data_nivel.nodo_inicio)
	if inicio is Node3D:
		_jugador.reiniciar_en((inicio as Node3D).global_position, (inicio as Node3D).global_rotation.y)
	else:
		_jugador.reiniciar_en(Vector3(0.0, 0.0, 6.0), 0.0)

func _actualizar_habitaciones() -> void:
	for habitacion in _habitaciones:
		habitacion.establecer_activa(habitacion.ruta_vfs == vfs.actual)

func _validar_acceso_cd(ruta: String) -> String:
	for puerta in _puertas:
		if puerta.bloquea_ruta(ruta):
			return puerta.motivo_bloqueo(ruta)
	return ""

func _aplicar_revelaciones(tipo: String, valor: String) -> void:
	if data_nivel == null:
		return
	for revelacion in data_nivel.revelaciones:
		if revelacion == null or revelacion.tipo_disparo != tipo:
			continue
		if not _coincide(valor, revelacion.valor_disparo):
			continue
		if not revelacion.ruta_objetivo.is_empty():
			vfs.revelar(revelacion.ruta_objetivo, true)
		if _mapa_actual != null and not revelacion.nodo_escena.is_empty():
			var nodo := _mapa_actual.get_node_or_null(revelacion.nodo_escena)
			if nodo is Node3D:
				(nodo as Node3D).visible = true
			elif nodo is CanvasItem:
				(nodo as CanvasItem).visible = true

func _coincide(valor: String, esperado: String) -> bool:
	if esperado.is_empty():
		return true
	return valor == esperado or valor.begins_with(esperado + " ")

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB:
			if partida_activa and _terminal != null:
				_terminal.alternar()
				get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE:
			if _terminal != null and _terminal.esta_enfocada():
				_terminal.cerrar()
			elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			elif partida_activa:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			get_viewport().set_input_as_handled()

func _on_comando_ingresado(texto: String) -> void:
	parser.ejecutar(texto)

func _on_comando_ejecutado(texto: String, nombre: String, argumento: String) -> void:
	_aplicar_revelaciones("ejecutar_comando", texto)
	_aplicar_revelaciones("ejecutar_comando", "%s %s" % [nombre, argumento])

func _on_directorio_cambiado(ruta: String) -> void:
	if _terminal != null:
		_terminal.actualizar_prompt(ruta)
	_actualizar_habitaciones()
	_aplicar_revelaciones("ruta_actual", ruta)

func _on_archivo_leido(ruta: String, _contenido: String) -> void:
	_aplicar_revelaciones("leer_archivo", ruta)

func _on_permiso_cambiado(ruta: String, lectura: bool) -> void:
	if lectura:
		_aplicar_revelaciones("permiso", ruta)

func _on_flag_leida(_ruta: String) -> void:
	_completar()

func _on_salida(texto: String, color: Color) -> void:
	_escribir(texto, color)

func _on_limpiar_solicitado() -> void:
	if _terminal != null:
		_terminal.limpiar()

func _on_terminal_abierta() -> void:
	if _jugador != null:
		_jugador.configurar_control(partida_activa, true)

func _on_terminal_cerrada() -> void:
	if _jugador != null:
		_jugador.configurar_control(partida_activa, false)

func _escribir(texto: String, color: Color = Color.WHITE) -> void:
	if _terminal != null:
		_terminal.escribir(texto, color)

func _completar() -> void:
	detener_partida()
	puntos_actuales += puntos_por_acierto
	minijuego_completado.emit(puntos_actuales)
