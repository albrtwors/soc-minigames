extends Node3D

signal minijuego_completado(puntos: int)

enum Modo { MANUAL, AUTOMATICO }

@export var card_scene: PackedScene
@export var modo: Modo = Modo.MANUAL

var grid_filas: int = 3
var grid_columnas: int = 4
var puntos_por_acierto: int = 100
var penalizacion_error: int = 25
var banco_herramientas: Array[Dictionary] = []

var cartas_reveladas: Array[Node] = []
var cartas_manuales: Array[Node] = []
var pares_encontrados: int = 0
var puntos_actuales: int = 0
var procesando_evaluacion: bool = false
var total_pares: int = 0

const ESCALA_CARTA: float = 0.8
const FACTOR_ESPACIADO: float = 1.25
const MARGEN_CAMARA: float = 1.15

func _ready() -> void:
	_cargar_banco_predeterminado()
	if not card_scene:
		return
	match modo:
		Modo.AUTOMATICO:
			_setup_camara_y_luz()
			generar_tablero()
		Modo.MANUAL:
			generar_tablero_manual()

func _setup_camara_y_luz() -> void:
	var cam = $Camera3D
	if cam:
		cam.position = Vector3(0, 0.3, 0.01)
		cam.rotation_degrees = Vector3(-90, 0, 0)
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 0.15
		cam.near = 0.0000000001
		cam.far = 100
	var luz = $DirectionalLight3D
	if luz:
		luz.position = Vector3(0, 5, 0)
		luz.rotation_degrees = Vector3(-90, 0, 0)

func inicializar_minijuego(data_nivel: NivelArcadeData) -> void:
	puntos_actuales = 0
	pares_encontrados = 0
	cartas_reveladas.clear()
	procesando_evaluacion = false

	if data_nivel is NivelCyberToolsData:
		puntos_por_acierto = data_nivel.puntos_por_acierto
		penalizacion_error = data_nivel.penalizacion_error
		grid_filas = data_nivel.grid_filas
		grid_columnas = data_nivel.grid_columnas
		banco_herramientas = data_nivel.banco_herramientas.duplicate(true)
	else:
		_cargar_banco_predeterminado()

	match modo:
		Modo.AUTOMATICO:
			_limpiar_tablero()
			generar_tablero()
		Modo.MANUAL:
			_limpiar_tablero_manual()
			generar_tablero_manual()

func get_assistant_state() -> Dictionary:
	return {
		"minijuego": "cyber_tools",
		"pares_encontrados": pares_encontrados,
		"total_pares": total_pares,
		"cartas_reveladas_ahora": cartas_reveladas.size(),
		"puntos": puntos_actuales,
	}


func generar_tablero() -> void:
	if not card_scene:
		return

	var contenedor = $GridSlots
	if not contenedor:
		contenedor = Node3D.new()
		contenedor.name = "GridSlots"
		add_child(contenedor)

	_limpiar_tablero()

	total_pares = (grid_filas * grid_columnas) / 2
	if banco_herramientas.is_empty():
		_cargar_banco_predeterminado()
	banco_herramientas.shuffle()

	var herramientas = banco_herramientas.slice(0, total_pares)

	var datos_nombres: Array[Dictionary] = []
	var datos_descripciones: Array[Dictionary] = []

	for tool in herramientas:
		datos_nombres.append({"id": tool.get("id", 0), "es_concepto": false, "texto": tool.get("nombre", "")})
		datos_descripciones.append({"id": tool.get("id", 0), "es_concepto": true, "texto": tool.get("descripcion", "")})

	datos_nombres.shuffle()
	datos_descripciones.shuffle()

	var tamano_carta := _medir_tamano_carta()
	var espaciado_x := tamano_carta.x * FACTOR_ESPACIADO
	var espaciado_z := tamano_carta.y * FACTOR_ESPACIADO
	var centro_x = (total_pares - 1) * espaciado_x * 0.5

	for i in total_pares:
		var x_pos = i * espaciado_x - centro_x
		_instanciar_carta(datos_nombres[i], Vector3(x_pos, 0.001, -espaciado_z * 0.5))
		_instanciar_carta(datos_descripciones[i], Vector3(x_pos, 0.001, espaciado_z * 0.5))

	_ajustar_camara_al_tablero()

func _medir_tamano_carta() -> Vector2:
	var card = card_scene.instantiate()
	card.scale = Vector3(ESCALA_CARTA, ESCALA_CARTA, ESCALA_CARTA)
	$GridSlots.add_child(card)
	var tamano := Vector2(0.5, 0.5)
	if card.has_method("obtener_tamano_mundo"):
		var t: Vector2 = card.obtener_tamano_mundo()
		if t.x > 0.0 and t.y > 0.0:
			tamano = t
	$GridSlots.remove_child(card)
	card.queue_free()
	return tamano

func _ajustar_camara_al_tablero() -> void:
	var cam = $Camera3D
	if not cam:
		return
	var contenedor = $GridSlots
	if contenedor == null or contenedor.get_child_count() == 0:
		return

	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	for card in contenedor.get_children():
		var pos: Vector3 = card.position
		var medio: Vector2 = card.obtener_tamano_mundo() * 0.5
		min_x = min(min_x, pos.x - medio.x)
		max_x = max(max_x, pos.x + medio.x)
		min_z = min(min_z, pos.z - medio.y)
		max_z = max(max_z, pos.z + medio.y)

	var centro := Vector3((min_x + max_x) * 0.5, cam.position.y, (min_z + max_z) * 0.5)
	var alto_necesario := max_z - min_z
	var ancho_necesario := max_x - min_x
	var aspecto := _ratio_aspecto_camara(cam)

	cam.position = centro
	cam.size = max(alto_necesario, ancho_necesario / aspecto) * MARGEN_CAMARA

func _ratio_aspecto_camara(cam: Camera3D) -> float:
	var viewport = cam.get_viewport()
	if viewport:
		var rect := viewport.get_visible_rect()
		if rect.size.x > 0.0 and rect.size.y > 0.0:
			return rect.size.x / rect.size.y
	return 16.0 / 9.0

func _instanciar_carta(data: Dictionary, pos: Vector3) -> Node:
	var card = card_scene.instantiate()
	$GridSlots.add_child(card)
	card.position = pos
	card.scale = Vector3(ESCALA_CARTA, ESCALA_CARTA, ESCALA_CARTA)
	card.rotation_degrees = Vector3(0.0, 0.0, 0.0)

	if card.has_method("setup"):
		card.setup(data["id"], data["es_concepto"], data["texto"])
	if card.has_signal("carta_levantada"):
		card.carta_levantada.connect(_on_carta_levantada)
	if card.has_signal("carta_bajada"):
		card.carta_bajada.connect(_on_carta_bajada)

	return card

func _limpiar_tablero() -> void:
	var contenedor = $GridSlots
	if not contenedor:
		return
	for child in contenedor.get_children():
		child.queue_free()

func generar_tablero_manual() -> void:
	if not card_scene:
		return
	var contenedor = get_node_or_null("GridSlotsImproved")
	if not contenedor:
		push_warning("Modo manual: no se encontro GridSlotsImproved")
		return

	_limpiar_tablero_manual()

	total_pares = (grid_filas * grid_columnas) / 2
	if banco_herramientas.is_empty():
		_cargar_banco_predeterminado()
	banco_herramientas.shuffle()

	var herramientas = banco_herramientas.slice(0, total_pares)

	var datos: Array[Dictionary] = []
	for tool in herramientas:
		datos.append({"id": tool.get("id", 0), "es_concepto": false, "texto": tool.get("nombre", "")})
		datos.append({"id": tool.get("id", 0), "es_concepto": true, "texto": tool.get("descripcion", "")})
	datos.shuffle()

	var markers: Array[Node] = []
	for child in contenedor.get_children():
		if child is Marker3D:
			markers.append(child)

	for i in datos.size():
		if i >= markers.size():
			break
		_instanciar_carta_en_marker(markers[i], datos[i])

func _instanciar_carta_en_marker(marker: Marker3D, data: Dictionary) -> Node:
	var card = card_scene.instantiate()
	$GridSlotsImproved.add_child(card)
	card.global_transform = marker.global_transform
	card.scale = Vector3(ESCALA_CARTA, ESCALA_CARTA, ESCALA_CARTA)

	if card.has_method("setup"):
		card.setup(data["id"], data["es_concepto"], data["texto"])
	if card.has_signal("carta_levantada"):
		card.carta_levantada.connect(_on_carta_levantada)
	if card.has_signal("carta_bajada"):
		card.carta_bajada.connect(_on_carta_bajada)

	cartas_manuales.append(card)
	return card

func _limpiar_tablero_manual() -> void:
	for card in cartas_manuales:
		if is_instance_valid(card):
			card.queue_free()
	cartas_manuales.clear()

func _on_carta_levantada(carta: Node) -> void:
	if procesando_evaluacion:
		return
	if not carta or carta in cartas_reveladas:
		return
	cartas_reveladas.append(carta)
	if cartas_reveladas.size() == 2:
		_evaluar_par()

func _on_carta_bajada(carta: Node) -> void:
	if procesando_evaluacion:
		return
	if carta:
		cartas_reveladas.erase(carta)

func _evaluar_par() -> void:
	procesando_evaluacion = true
	var c1 = cartas_reveladas[0]
	var c2 = cartas_reveladas[1]

	var c1_id = c1.get("id_par") if "id_par" in c1 else -1
	var c2_id = c2.get("id_par") if "id_par" in c2 else -2
	var c1_concepto = c1.get("es_tarjeta_concepto") if "es_tarjeta_concepto" in c1 else false
	var c2_concepto = c2.get("es_tarjeta_concepto") if "es_tarjeta_concepto" in c2 else false

	var es_par_valido = (c1_id == c2_id) and (c1_concepto != c2_concepto)

	if es_par_valido:
		puntos_actuales += puntos_por_acierto
		pares_encontrados += 1

		if c1.has_method("animar_resultado"):
			c1.animar_resultado(true)
		if c2.has_method("animar_resultado"):
			c2.animar_resultado(true)

		cartas_reveladas.clear()
		get_tree().create_timer(0.4).timeout.connect(func():
			procesando_evaluacion = false
		)

		_emitir_puntos()

		if pares_encontrados >= total_pares:
			minijuego_completado.emit(puntos_actuales)
	else:
		puntos_actuales = max(0, puntos_actuales - penalizacion_error)
		_emitir_puntos()

		get_tree().create_timer(0.7).timeout.connect(func():
			if c1.has_method("animar_resultado"):
				c1.animar_resultado(false)
			if c2.has_method("animar_resultado"):
				c2.animar_resultado(false)
			get_tree().create_timer(0.3).timeout.connect(func():
				cartas_reveladas.clear()
				procesando_evaluacion = false
			)
		)

func _emitir_puntos() -> void:
	if has_node("/root/EventBus"):
		var bus = get_node("/root/EventBus")
		if bus.has_signal("puntos_actualizados"):
			bus.puntos_actualizados.emit(puntos_actuales)

func _cargar_banco_predeterminado() -> void:
	var nivel_data = load("res://scripts/data/cyber_tools_levels/nivel_1.tres") as NivelCyberToolsData
	if nivel_data:
		puntos_por_acierto = nivel_data.puntos_por_acierto
		penalizacion_error = nivel_data.penalizacion_error
		grid_filas = nivel_data.grid_filas
		grid_columnas = nivel_data.grid_columnas
		banco_herramientas = nivel_data.banco_herramientas.duplicate(true)
	else:
		banco_herramientas = [
			{"id": 0, "nombre": "Wireshark", "descripcion": "Analizador de tráfico de red."},
			{"id": 1, "nombre": "Nmap", "descripcion": "Escáner de puertos y servicios."},
			{"id": 2, "nombre": "Metasploit", "descripcion": "Framework para pruebas de exploits."},
			{"id": 3, "nombre": "Burp Suite", "descripcion": "Auditoría de seguridad web."},
			{"id": 4, "nombre": "Snort", "descripcion": "IDS/IPS basado en reglas."},
			{"id": 5, "nombre": "Hashcat", "descripcion": "Descifrado de hashes."}
		]
