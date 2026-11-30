extends Node2D

const COLOR_FONDO := Color(0.035, 0.05, 0.08)
const COLOR_TARJETA := Color(0.055, 0.075, 0.115, 0.97)
const COLOR_TEXTO := Color(0.9, 0.95, 1.0)
const COLOR_TEXTO_DIM := Color(0.62, 0.72, 0.82)
const COLOR_EVENTOS := Color(0.1, 0.85, 1.0)
const COLOR_DATOS := Color(0.72, 0.48, 1.0)
const COLOR_CONTENEDOR := Color(1.0, 0.76, 0.22)
const COLOR_MINIJUEGO := Color(0.28, 0.92, 0.62)
const COLOR_COMPOSICION := Color(1.0, 0.78, 0.28, 0.95)
const COLOR_SENAL := Color(0.56, 0.64, 0.74, 0.8)
const TITLE_SIZE := 18
const BODY_SIZE := 12
const LABEL_SIZE := 11

var cards: Array = []
var edges: Array = []
var card_index: Dictionary = {}
var offset := Vector2.ZERO
var zoom := 1.0
var hover_index := -1
var drag_index := -1
var panning := false
var drag_start_screen := Vector2.ZERO
var drag_start_card := Vector2.ZERO
var pan_start_screen := Vector2.ZERO
var pan_start_offset := Vector2.ZERO
var hud_layer: CanvasLayer
var hud_panel: Control
var hide_button: Button
var show_hud := true

func _ready() -> void:
	_construir_grafo()
	_crear_hud()
	_ajustar_vista()
	queue_redraw()

func _construir_grafo() -> void:
	_agregar_tarjeta("sonido", "Sonido", "NÚCLEO / EVENTOS", COLOR_EVENTOS, Vector2(40, 80), Vector2(300, 190), ["ruta_cancion", "ruta_sonido"], ["reproducir()", "detener()", "fade_in()", "fade_out()"])
	_agregar_tarjeta("bus", "BusDeEventos", "NÚCLEO / EVENTOS", COLOR_EVENTOS, Vector2(390, 80), Vector2(320, 220), [], ["cargar_juego()", "minijuego_completado()", "guardar()", "minijuego_seleccionado()", "cambiar_menu()", "salir()"])
	_agregar_tarjeta("menu", "Menú", "NAVEGACIÓN / DATOS", COLOR_DATOS, Vector2(760, 80), Vector2(320, 210), ["vista_actual", "slot_de_partida", "vistas"], ["cambiar_vista()", "seleccionar_minijuego()", "completar_minijuego()", "comenzar_secuencia_de_juego()"])
	_agregar_tarjeta("datos", "DatosGuardados", "NAVEGACIÓN / DATOS", COLOR_DATOS, Vector2(760, 350), Vector2(320, 210), ["nombre_del_jugador", "apellido_del_jugador", "pnf", "rol", "progreso"], ["guardar_partida()", "cargar_partida()"])
	_agregar_tarjeta("frame", "FrameDeMinijuego", "CONTENEDOR", COLOR_CONTENEDOR, Vector2(390, 350), Vector2(330, 245), ["escenas_minijuego", "informacion_niveles", "partida_activa", "puntuacion_actual"], ["abrir_minijuego()", "mostrar_grid_niveles()", "cargar_nivel()", "iniciar_partida()", "detener_partida()", "pausar_juego()", "reanudar_juego()", "salir()"])
	_agregar_tarjeta("admin", "AdministracionDeEntidades", "MINIJUEGOS", COLOR_MINIJUEGO, Vector2(40, 670), Vector2(320, 215), ["puntos_por_acierto", "penalizacion_error", "puntos_actuales", "reglas_activas"], ["inicializar_minijuego()", "validar_usuario()", "procesar_siguiente_usuario()", "evaluar_decision()", "finalizar_minijuego()"])
	_agregar_tarjeta("infra", "InfraestructuraTecnológica", "MINIJUEGOS", COLOR_MINIJUEGO, Vector2(390, 670), Vector2(320, 215), ["fase", "puntos_actuales", "intentos_en_la_red"], ["inicializar_minijuego()", "intentar_conexion()", "enfocar_dispositivo()", "lanzar_test()", "finalizar_minijuego()"])
	_agregar_tarjeta("trafico", "TráficoDeRed", "MINIJUEGOS", COLOR_MINIJUEGO, Vector2(740, 670), Vector2(320, 215), ["cantidad_carriles", "velocidad", "puntos_actuales", "carril_seleccionado"], ["inicializar_minijuego()", "detener_partida()", "procesar_accion()", "aparecer_log()", "cambiar_carril()", "finalizar_minijuego()"])
	_agregar_tarjeta("motor", "MotorDeAmenazas", "MINIJUEGOS", COLOR_MINIJUEGO, Vector2(1090, 670), Vector2(320, 215), ["presupuesto", "puntos_actuales", "partida_activa"], ["inicializar_minijuego()", "detener_partida()", "colocar_defensa()", "aparecer_amenaza()", "finalizar_minijuego()"])
	_agregar_tarjeta("transacciones", "SistemaDeTransacciones", "MINIJUEGOS", COLOR_MINIJUEGO, Vector2(1440, 670), Vector2(320, 190), ["puntos_acumulados", "indice_item_actual"], ["inicializar_minijuego()", "cargar_item_actual()", "evaluar_decision()"])

	_agregar_arista("sonido", "bus", "estructura", "extiende")
	_agregar_arista("bus", "admin", "estructura", "enlace estructural")
	_agregar_arista("menu", "datos", "composicion", "+1", "+1", true)
	_agregar_arista("menu", "frame", "composicion", "+1")
	for id in ["admin", "infra", "trafico", "motor", "transacciones"]:
		_agregar_arista("frame", String(id), "composicion", "contiene")
	_agregar_arista("menu", "bus", "senal", "señal", "", false, -12.0)
	var offsets := [-16.0, -8.0, 0.0, 8.0, 16.0]
	var minijuegos := ["admin", "infra", "trafico", "motor", "transacciones"]
	for i in minijuegos.size():
		_agregar_arista(String(minijuegos[i]), "bus", "senal", "señal", "", false, float(offsets[i]))

func _agregar_tarjeta(id: String, titulo: String, categoria: String, color: Color, pos: Vector2, size: Vector2, atributos: Array, metodos: Array) -> void:
	card_index[id] = cards.size()
	cards.append({"id": id, "titulo": titulo, "categoria": categoria, "color": color, "pos": pos, "size": size, "atributos": atributos, "metodos": metodos})

func _agregar_arista(desde: String, hasta: String, tipo: String, etiqueta: String = "", etiqueta_derecha: String = "", bidireccional: bool = false, desplazamiento: float = 0.0) -> void:
	edges.append({"desde": desde, "hasta": hasta, "tipo": tipo, "etiqueta": etiqueta, "etiqueta_derecha": etiqueta_derecha, "bidireccional": bidireccional, "desplazamiento": desplazamiento})

func _crear_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.name = "HUD"
	add_child(hud_layer)
	hud_panel = PanelContainer.new()
	hud_panel.position = Vector2(16, 16)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.015, 0.025, 0.045, 0.9)
	panel_style.border_color = Color(0.12, 0.5, 0.62, 0.9)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.set_content_margin_all(10)
	hud_panel.add_theme_stylebox_override("panel", panel_style)
	hud_layer.add_child(hud_panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	hud_panel.add_child(vbox)
	var titulo := Label.new()
	titulo.text = "VISTA AISLADA - NO CONECTADA AL JUEGO"
	titulo.add_theme_color_override("font_color", COLOR_EVENTOS)
	vbox.add_child(titulo)
	var ayuda := Label.new()
	ayuda.text = "Arrastra tarjetas  |  Fondo o botón medio: pan  |  Rueda: zoom  |  H: ocultar HUD"
	ayuda.custom_minimum_size = Vector2(470, 0)
	ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ayuda.add_theme_color_override("font_color", COLOR_TEXTO_DIM)
	vbox.add_child(ayuda)
	var botones := HBoxContainer.new()
	botones.add_theme_constant_override("separation", 8)
	vbox.add_child(botones)
	hide_button = Button.new()
	hide_button.text = "Ocultar HUD (H)"
	hide_button.pressed.connect(_alternar_hud)
	botones.add_child(hide_button)
	var reset_button := Button.new()
	reset_button.text = "Restablecer vista"
	reset_button.pressed.connect(_ajustar_vista)
	botones.add_child(reset_button)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_H:
			_alternar_hud()
			return
	if event is InputEventMouseButton:
		var mouse_pos: Vector2 = event.position
		if show_hud and hud_panel != null and Rect2(hud_panel.position, hud_panel.size).has_point(mouse_pos):
			return
		if event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_zoom_en(mouse_pos, 1.1)
				return
			if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_zoom_en(mouse_pos, 1.0 / 1.1)
				return
			if event.button_index == MOUSE_BUTTON_MIDDLE:
				panning = true
				pan_start_screen = mouse_pos
				pan_start_offset = offset
				return
			if event.button_index == MOUSE_BUTTON_LEFT:
				var hit := _tarjeta_en(mouse_pos)
				if hit >= 0:
					drag_index = hit
					hover_index = hit
					drag_start_screen = mouse_pos
					drag_start_card = cards[hit]["pos"]
				else:
					panning = true
					pan_start_screen = mouse_pos
					pan_start_offset = offset
				queue_redraw()
				return
		else:
			if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_MIDDLE:
				drag_index = -1
				panning = false
				queue_redraw()
				return
	elif event is InputEventMouseMotion:
		var mouse_pos: Vector2 = event.position
		if drag_index >= 0:
			cards[drag_index]["pos"] = drag_start_card + (mouse_pos - drag_start_screen) / zoom
			queue_redraw()
		elif panning:
			offset = pan_start_offset + (mouse_pos - pan_start_screen)
			queue_redraw()
		else:
			var hit := _tarjeta_en(mouse_pos)
			if hit != hover_index:
				hover_index = hit
				queue_redraw()

func _tarjeta_en(mouse_pos: Vector2) -> int:
	var world_pos := (mouse_pos - offset) / zoom
	for i in range(cards.size() - 1, -1, -1):
		var card: Dictionary = cards[i]
		if Rect2(card["pos"], card["size"]).has_point(world_pos):
			return i
	return -1

func _zoom_en(mouse_pos: Vector2, factor: float) -> void:
	var anterior := zoom
	zoom = clamp(zoom * factor, 0.35, 2.5)
	offset = mouse_pos - (mouse_pos - offset) * (zoom / anterior)
	queue_redraw()

func _alternar_hud() -> void:
	show_hud = not show_hud
	if hud_layer != null:
		hud_layer.visible = show_hud
	if hide_button != null:
		hide_button.text = "Ocultar HUD (H)" if show_hud else "Mostrar HUD (H)"
	queue_redraw()

func _ajustar_vista() -> void:
	var min_pos := Vector2(INF, INF)
	var max_pos := Vector2(-INF, -INF)
	for card in cards:
		var p: Vector2 = card["pos"]
		var s: Vector2 = card["size"]
		min_pos = Vector2(min(min_pos.x, p.x), min(min_pos.y, p.y))
		max_pos = Vector2(max(max_pos.x, p.x + s.x), max(max_pos.y, p.y + s.y))
	var size_world := max_pos - min_pos
	var viewport_size := get_viewport_rect().size
	var margin := 90.0
	zoom = clamp(min((viewport_size.x - margin * 2.0) / size_world.x, (viewport_size.y - margin * 2.0) / size_world.y), 0.35, 1.0)
	offset = Vector2((viewport_size.x - size_world.x * zoom) * 0.5 - min_pos.x * zoom, (viewport_size.y - size_world.y * zoom) * 0.5 - min_pos.y * zoom)
	queue_redraw()

func _draw() -> void:
	var viewport_size := get_viewport_rect().size
	_dibujar_fondo(viewport_size)
	draw_set_transform(offset, 0.0, Vector2(zoom, zoom))
	for edge in edges:
		_dibujar_arista(edge)
	for i in cards.size():
		_dibujar_tarjeta(i)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_dibujar_titulo_y_leyenda(viewport_size)

func _dibujar_fondo(viewport_size: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, viewport_size), COLOR_FONDO)
	_dibujar_grilla(viewport_size, 48.0 * zoom, Color(0.14, 0.24, 0.32, 0.3), 1.0)
	_dibujar_grilla(viewport_size, 240.0 * zoom, Color(0.18, 0.34, 0.42, 0.5), 1.4)

func _dibujar_grilla(viewport_size: Vector2, paso: float, color: Color, grosor: float) -> void:
	var x: float = fposmod(offset.x, paso)
	while x < viewport_size.x:
		draw_line(Vector2(x, 0), Vector2(x, viewport_size.y), color, grosor, true)
		x += paso
	var y: float = fposmod(offset.y, paso)
	while y < viewport_size.y:
		draw_line(Vector2(0, y), Vector2(viewport_size.x, y), color, grosor, true)
		y += paso

func _dibujar_arista(edge: Dictionary) -> void:
	var a: Dictionary = cards[card_index[edge["desde"]]]
	var b: Dictionary = cards[card_index[edge["hasta"]]]
	var puntos := _puntos_anclaje(a, b, edge["desplazamiento"])
	var desde: Vector2 = puntos[0]
	var hasta: Vector2 = puntos[1]
	var direccion := (hasta - desde).normalized()
	var color: Color = COLOR_EVENTOS if edge["tipo"] == "estructura" else COLOR_COMPOSICION if edge["tipo"] == "composicion" else COLOR_SENAL
	var grosor := 2.6 / zoom
	if edge["tipo"] == "senal":
		_dibujar_linea_punteada(desde, hasta, color, grosor)
	else:
		draw_line(desde, hasta, color, grosor, true)
	_dibujar_punta(hasta, direccion, color, grosor)
	if edge["bidireccional"]:
		_dibujar_punta(desde, -direccion, color, grosor)
	if edge["etiqueta_derecha"] != "":
		_dibujar_etiqueta(desde.lerp(hasta, 0.18) + Vector2(0, -10), edge["etiqueta"], color)
		_dibujar_etiqueta(desde.lerp(hasta, 0.82) + Vector2(0, -10), edge["etiqueta_derecha"], color)
	elif edge["etiqueta"] != "":
		_dibujar_etiqueta((desde + hasta) * 0.5 + Vector2(0, -10), edge["etiqueta"], color)

func _puntos_anclaje(a: Dictionary, b: Dictionary, desplazamiento: float) -> Array:
	var centro_a: Vector2 = a["pos"] + a["size"] * 0.5
	var centro_b: Vector2 = b["pos"] + b["size"] * 0.5
	var delta := centro_b - centro_a
	var desde: Vector2
	var hasta: Vector2
	if abs(delta.x) > abs(delta.y):
		if delta.x > 0:
			desde = Vector2(a["pos"].x + a["size"].x, centro_a.y)
			hasta = Vector2(b["pos"].x, centro_b.y)
		else:
			desde = Vector2(a["pos"].x, centro_a.y)
			hasta = Vector2(b["pos"].x + b["size"].x, centro_b.y)
	else:
		if delta.y > 0:
			desde = Vector2(centro_a.x, a["pos"].y + a["size"].y)
			hasta = Vector2(centro_b.x, b["pos"].y)
		else:
			desde = Vector2(centro_a.x, a["pos"].y)
			hasta = Vector2(centro_b.x, b["pos"].y + b["size"].y)
	var perpendicular := Vector2(-(hasta - desde).y, (hasta - desde).x).normalized()
	return [desde + perpendicular * desplazamiento, hasta + perpendicular * desplazamiento]

func _dibujar_linea_punteada(desde: Vector2, hasta: Vector2, color: Color, grosor: float) -> void:
	var direccion := (hasta - desde).normalized()
	var longitud := desde.distance_to(hasta)
	var distancia := 0.0
	while distancia < longitud:
		var fin: float = min(distancia + 12.0, longitud)
		draw_line(desde + direccion * distancia, desde + direccion * fin, color, grosor, true)
		distancia += 20.0

func _dibujar_punta(punto: Vector2, direccion: Vector2, color: Color, grosor: float) -> void:
	var atras := -direccion
	var normal := Vector2(-direccion.y, direccion.x)
	var p1 := punto + atras * 12.0 + normal * 6.0
	var p2 := punto + atras * 12.0 - normal * 6.0
	draw_line(punto, p1, color, grosor, true)
	draw_line(punto, p2, color, grosor, true)

func _dibujar_etiqueta(pos: Vector2, texto: String, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var tamano := font.get_string_size(texto, HORIZONTAL_ALIGNMENT_CENTER, -1, LABEL_SIZE)
	var fondo := StyleBoxFlat.new()
	fondo.bg_color = Color(0.01, 0.02, 0.04, 0.94)
	fondo.set_corner_radius_all(4)
	fondo.set_content_margin_all(0)
	draw_style_box(fondo, Rect2(pos.x - tamano.x * 0.5 - 7.0, pos.y - tamano.y * 0.5 - 4.0, tamano.x + 14.0, tamano.y + 8.0))
	draw_string(font, Vector2(pos.x - tamano.x * 0.5, pos.y + tamano.y * 0.5 - 2.0), texto, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, color)

func _dibujar_tarjeta(index: int) -> void:
	var card: Dictionary = cards[index]
	var card_pos: Vector2 = card["pos"]
	var card_size: Vector2 = card["size"]
	var titulo: String = card["titulo"]
	var categoria: String = card["categoria"]
	var atributos: Array = card["atributos"]
	var metodos: Array = card["metodos"]
	var color: Color = card["color"]
	var rect := Rect2(card_pos, card_size)
	var resaltada := index == hover_index or index == drag_index
	var borde: Color = color if resaltada else Color(color.r * 0.5, color.g * 0.5, color.b * 0.5, 0.95)
	var tarjeta := StyleBoxFlat.new()
	tarjeta.bg_color = COLOR_TARJETA
	tarjeta.border_color = borde
	tarjeta.set_border_width_all(3 if resaltada else 2)
	tarjeta.set_corner_radius_all(10)
	tarjeta.set_content_margin_all(0)
	draw_style_box(tarjeta, rect)
	draw_rect(Rect2(card_pos, Vector2(card_size.x, 36)), Color(color.r, color.g, color.b, 0.92))
	var font := ThemeDB.fallback_font
	var x: float = card_pos.x + 12.0
	draw_string(font, Vector2(x, card_pos.y + 25), titulo, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE, Color.WHITE)
	var y: float = card_pos.y + 50.0
	draw_string(font, Vector2(x, y), categoria, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)
	y += 18.0
	var lines_atributos := _unir_lineas(atributos, "- ")
	draw_string(font, Vector2(x, y), "ATRIBUTOS", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COLOR_TEXTO_DIM)
	y += 15.0
	_dibujar_texto(font, lines_atributos, Vector2(x, y), card_size.x - 24.0, BODY_SIZE, COLOR_TEXTO)
	y += _altura_texto(lines_atributos) + 10.0
	var lines_metodos := _unir_lineas(metodos, "- ")
	draw_string(font, Vector2(x, y), "MÉTODOS", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COLOR_TEXTO_DIM)
	y += 15.0
	_dibujar_texto(font, lines_metodos, Vector2(x, y), card_size.x - 24.0, BODY_SIZE, COLOR_TEXTO)

func _dibujar_texto(font: Font, texto: String, pos: Vector2, ancho: float, size: int, color: Color) -> void:
	var y: float = pos.y
	for linea in texto.split("\n"):
		draw_string(font, Vector2(pos.x, y), linea, HORIZONTAL_ALIGNMENT_LEFT, ancho, size, color)
		y += float(size) * 1.35

func _unir_lineas(elementos: Array, prefijo: String) -> String:
	if elementos.is_empty():
		return "—"
	var resultado := ""
	for elemento in elementos:
		if resultado != "":
			resultado += "\n"
		resultado += prefijo + str(elemento)
	return resultado

func _altura_texto(texto: String) -> float:
	return float(texto.split("\n").size()) * float(BODY_SIZE) * 1.35

func _dibujar_titulo_y_leyenda(viewport_size: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var titulo := "ESQUEMA LÓGICO Y ARQUITECTURA - CIBERSEGURIDAD"
	var tamano := font.get_string_size(titulo, HORIZONTAL_ALIGNMENT_CENTER, -1, TITLE_SIZE)
	var x := (viewport_size.x - tamano.x) * 0.5
	draw_rect(Rect2(x - 18.0, 10.0, tamano.x + 36.0, 30.0), Color(0.0, 0.0, 0.0, 0.55))
	draw_string(font, Vector2(x, 31.0), titulo, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE, Color.WHITE)
	var leyenda := [
		["NÚCLEO / EVENTOS", COLOR_EVENTOS],
		["NAVEGACIÓN / DATOS", COLOR_DATOS],
		["CONTENEDOR", COLOR_CONTENEDOR],
		["MINIJUEGOS", COLOR_MINIJUEGO]
	]
	var y: float = viewport_size.y - 18.0 - float(leyenda.size()) * 18.0
	for entrada in leyenda:
		var texto_entrada: String = entrada[0]
		var color_entrada: Color = entrada[1]
		draw_rect(Rect2(16.0, y + 4.0, 10.0, 10.0), color_entrada)
		draw_string(font, Vector2(32.0, y + 13.0), texto_entrada, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COLOR_TEXTO_DIM)
		y += 18.0
