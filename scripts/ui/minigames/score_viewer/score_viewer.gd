# ScoreViewer.gd
extends Control

signal back_pressed

const MINIGAME_DISPLAY_NAMES: Dictionary = {
	"configuracion_cables": "CONFIGURACIÓN DE CABLES",
	"bullet_dodge": "ESQUIVA DE PROYECTILES",
	"infrastructure_rush": "INFRAESTRUCTURA TECNOLOGICA",
	"phishing": "MAILGUARD: AUDITORÍA DE CORREO",
	"nmap_library_stealth": "RADAR SWEEPER: SOC SWEEP",
	"access_control": "CONTROL DE INTERFACES",
	"log_stream": "TRAFICO DE RED",
	"soc_td_3d": "SISTEMA DE AMENAZAS",
	"web_audit_lab": "LABORATORIO DE AUDITORÍA WEB",
	"pathfinder_lab": "PATHFINDER LAB"
}

const MINIGAME_LEVEL_NAMES: Dictionary = {
	
	"phishing": ["Tutorial Phishing", "Nivel 1 - Bandeja inicial", "Nivel 2 - Cabeceras y engaños", "Nivel 3 - Suplantación avanzada"],
	"nmap_library_stealth": [
		"Nivel Tutorial - Pulso en la subred",
		"Nivel 1 - Puertos bajo sospecha",
		"Nivel 2 - Huella del atacante",
		"Nivel 3 - Fantasma UDP",
		"Nivel 4 - Silencio en el perimetro"
	],
	"access_control": ["Tutorial Access Control", "Nivel 1", "Nivel 2", "Nivel 3"],
	"log_stream": ["Tutorial Log Stream", "Nivel 1"],
	"infrastructure_rush": [
		"Tutorial",
		"Nivel 1 - SOHO Enlace Seguro",
		"Nivel 2 - DMZ y Segmentación",
		"Nivel 3 - Campus Multiswitch",
		"Nivel 4 - App y Base de Datos",
		"Nivel 5 - Identidad, Logs y Backup",
		"Nivel 6 - Infraestructura Crítica"
	],
	"soc_td_3d": ["Tutorial SOC TD", "Nivel 1"],
	"web_audit_lab": [
		"Tutorial Web Audit",
		"Nivel 1 - Doble SQLi",
		"Nivel 2 - XSS SVG y Cookie",
		"Nivel 3 - SUID y Root"
	],
	"pathfinder_lab": [
		"Nivel 1 — Laberinto Basico",
		"Nivel 2 — Restricciones Y Ocultos",
		"Nivel 3 — Enlaces Y Rutas"
	]
}

const CYAN := Color(0.0809, 0.8983, 1.0, 1.0)
const CYAN_DIM := Color(0.0809, 0.8983, 1.0, 0.6)
const GOLD := Color(1.0, 0.75, 0.0, 1.0)
const GOLD_DIM := Color(1.0, 0.75, 0.0, 0.6)
const GREEN := Color(0.2, 0.9, 0.4, 1.0)
const WHITE := Color.WHITE
const GRAY := Color(0.5, 0.55, 0.57, 0.8)

var font_bold: FontFile
var font_display: FontFile

@onready var containerPrincipal: VBoxContainer = $PanelContainer/VBoxContainer
@onready var lbl_titulo: Label = $PanelContainer/VBoxContainer/LblTitulo
@onready var scroll_container: ScrollContainer = $PanelContainer/VBoxContainer/ScrollContainer
@onready var container_contenido: VBoxContainer = $PanelContainer/VBoxContainer/ScrollContainer/ContainerContenido
@onready var btn_volver: Button = $PanelContainer/VBoxContainer/HBoxBotones/BtnVolver

var vista_actual: String = "lista" # "lista" o "detalle"
var minigame_seleccionado: String = ""

func _ready() -> void:
	font_bold = load("res://assets/fonts/RobotoMono-Bold.ttf")
	font_display = load("res://assets/fonts/Orbitron-Black.ttf")
	btn_volver.pressed.connect(_on_volver_pressed)
	visibility_changed.connect(_on_visibility_changed)

func _on_visibility_changed() -> void:
	if not visible:
		return
	vista_actual = "lista"
	minigame_seleccionado = ""
	_actualizar_ui()

func _actualizar_ui() -> void:
	if vista_actual == "lista":
		_mostrar_lista_minijuegos()
	else:
		_mostrar_detalle_minijuego(minigame_seleccionado)

func _mostrar_lista_minijuegos() -> void:
	lbl_titulo.text = "PUNTUACIONES"
	lbl_titulo.add_theme_font_override("font", font_display)
	lbl_titulo.add_theme_font_size_override("font_size", 28)
	lbl_titulo.add_theme_color_override("font_color", CYAN)
	lbl_titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	btn_volver.text = "Volver"

	_limpiar_contenido()

	for minigame_id in GameManager.LEVEL_PATHS:
		var card = _crear_card_minijuego(minigame_id)
		container_contenido.add_child(card)

func _crear_card_minijuego(minigame_id: String) -> PanelContainer:
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 70)

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.01, 0.04, 0.10, 0.7)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = CYAN_DIM
	style.set_corner_radius_all(8)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)

	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var hbox = HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(hbox)

	var lbl_nombre = Label.new()
	lbl_nombre.text = MINIGAME_DISPLAY_NAMES.get(minigame_id, minigame_id.replace("_", " ").to_upper())
	lbl_nombre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_nombre.add_theme_font_override("font", font_bold)
	lbl_nombre.add_theme_font_size_override("font_size", 14)
	lbl_nombre.add_theme_color_override("font_color", WHITE)
	hbox.add_child(lbl_nombre)

	var lbl_score = Label.new()
	var best_score = GameManager.get_high_score(minigame_id)
	lbl_score.text = str(best_score) + " PTS"
	lbl_score.add_theme_font_override("font", font_display)
	lbl_score.add_theme_font_size_override("font_size", 16)
	lbl_score.add_theme_color_override("font_color", GOLD if best_score > 0 else GRAY)
	hbox.add_child(lbl_score)

	var lbl_flecha = Label.new()
	lbl_flecha.text = " >"
	lbl_flecha.add_theme_font_override("font", font_bold)
	lbl_flecha.add_theme_font_size_override("font_size", 16)
	lbl_flecha.add_theme_color_override("font_color", CYAN_DIM)
	hbox.add_child(lbl_flecha)

	panel.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			vista_actual = "detalle"
			minigame_seleccionado = minigame_id
			_actualizar_ui()
	)

	panel.mouse_entered.connect(func():
		style.border_color = CYAN
		style.bg_color = Color(0.02, 0.06, 0.14, 0.8)
	)
	panel.mouse_exited.connect(func():
		style.border_color = CYAN_DIM
		style.bg_color = Color(0.01, 0.04, 0.10, 0.7)
	)

	return panel

func _mostrar_detalle_minijuego(minigame_id: String) -> void:
	var display_name = MINIGAME_DISPLAY_NAMES.get(minigame_id, minigame_id)
	lbl_titulo.text = display_name
	lbl_titulo.add_theme_font_override("font", font_display)
	lbl_titulo.add_theme_font_size_override("font_size", 22)
	lbl_titulo.add_theme_color_override("font_color", CYAN)
	lbl_titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	btn_volver.text = "< Atras"

	_limpiar_contenido()

	var progreso = GameManager.get_progreso_minijuego(minigame_id)
	var max_level = int(progreso.get("max_level_unlocked", 1))
	var rutas = GameManager.get_level_paths(minigame_id)

	for i in range(rutas.size()):
		var id_nivel = GameManager.get_level_id(minigame_id, i)
		var level_name = GameManager.get_level_display_name(minigame_id, i)
		var score = GameManager.get_level_best_score(minigame_id, id_nivel, i)
		var completado = GameManager.is_level_completed(minigame_id, id_nivel, i)
		var is_unlocked = (i + 1) <= max_level or score > 0 or completado

		var row = _crear_row_nivel(level_name, score, is_unlocked, i + 1, completado)
		container_contenido.add_child(row)

	var total_score = GameManager.get_minigame_total(minigame_id)
	var mejor_nivel = GameManager.get_high_score(minigame_id)
	var total_label = Label.new()
	total_label.text = "TOTAL: %d PTS | MEJOR NIVEL: %d PTS" % [total_score, mejor_nivel]
	total_label.add_theme_font_override("font", font_display)
	total_label.add_theme_font_size_override("font_size", 18)
	total_label.add_theme_color_override("font_color", GOLD if total_score > 0 else GRAY)
	total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	total_label.custom_minimum_size = Vector2(0, 40)
	container_contenido.add_child(total_label)

func _crear_row_nivel(level_name: String, score: int, is_unlocked: bool, level_num: int, completado: bool = false) -> PanelContainer:
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 50)

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.01, 0.04, 0.10, 0.5) if is_unlocked else Color(0.01, 0.02, 0.05, 0.3)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = CYAN_DIM if is_unlocked else Color(0.2, 0.25, 0.27, 0.3)
	style.set_corner_radius_all(5)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)

	var hbox = HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(hbox)

	var lbl_nivel = Label.new()
	lbl_nivel.text = "Nivel " + str(level_num)
	lbl_nivel.custom_minimum_size = Vector2(90, 0)
	lbl_nivel.add_theme_font_override("font", font_bold)
	lbl_nivel.add_theme_font_size_override("font_size", 13)
	lbl_nivel.add_theme_color_override("font_color", CYAN if is_unlocked else GRAY)
	hbox.add_child(lbl_nivel)

	var lbl_nombre = Label.new()
	lbl_nombre.text = level_name + (" [COMPLETADO]" if completado else "")
	lbl_nombre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_nombre.add_theme_font_override("font", font_bold)
	lbl_nombre.add_theme_font_size_override("font_size", 13)
	lbl_nombre.add_theme_color_override("font_color", WHITE if is_unlocked else GRAY)
	hbox.add_child(lbl_nombre)

	var lbl_puntos = Label.new()
	if is_unlocked:
		lbl_puntos.text = str(score) + " PTS"
		lbl_puntos.add_theme_color_override("font_color", GOLD if score > 0 else GRAY)
	else:
		lbl_puntos.text = "BLOQUEADO"
		lbl_puntos.add_theme_color_override("font_color", Color(0.4, 0.15, 0.15, 0.8))
	lbl_puntos.add_theme_font_override("font", font_display)
	lbl_puntos.add_theme_font_size_override("font_size", 14)
	hbox.add_child(lbl_puntos)

	return panel

func _limpiar_contenido() -> void:
	for child in container_contenido.get_children():
		child.queue_free()

func _on_volver_pressed() -> void:
	if vista_actual == "detalle":
		vista_actual = "lista"
		minigame_seleccionado = ""
		_actualizar_ui()
	else:
		back_pressed.emit()
