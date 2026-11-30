# MinigameMenu.gd
extends Control

signal exit_requested
signal score_button_pressed

@onready var back_button: Button = $MainPanel/VBoxContainer/HBoxContainer5/BackButton
@onready var score_button: Button = $HeaderBar/ScoreButtonPanel/VBox/ScoreButton
@onready var lbl_nombre: Label = $HeaderBar/PlayerInfoPanel/HBoxContainer/InfoVBox/LblNombre
@onready var lbl_pnf: Label = $HeaderBar/PlayerInfoPanel/HBoxContainer/InfoVBox/LblPNF
@onready var lbl_rol: Label = $HeaderBar/PlayerInfoPanel/HBoxContainer/InfoVBox/LblRol
@onready var lbl_score_value: Label = $HeaderBar/ScoreButtonPanel/VBox/LblScoreValue
@onready var avatar_label: Label = $HeaderBar/PlayerInfoPanel/HBoxContainer/AvatarPlaceholder/AvatarLabel
@onready var avatar_texture: TextureRect = $HeaderBar/PlayerInfoPanel/HBoxContainer/AvatarPlaceholder/AvatarTexture

var _menu_search_input: LineEdit
var _menu_count_label: Label
var _menu_grid: GridContainer
var _menu_cards: Array[Control] = []

func _ready() -> void:
	back_button.pressed.connect(_on_back_button_pressed)
	score_button.pressed.connect(_on_score_button_pressed)
	EventBus.game_loaded.connect(_on_game_loaded)
	_configurar_buscador_y_scroll()
	_actualizar_ui()

func _on_game_loaded(_save_data: SaveData, _slot_id: int) -> void:
	_actualizar_ui()

func _actualizar_ui() -> void:
	lbl_nombre.text = GameManager.get_player_full_name().to_upper()
	lbl_pnf.text = "PNF: " + GameManager.get_player_pnf()
	lbl_rol.text = "ROL: " + GameManager.get_player_role().to_upper()
	lbl_score_value.text = str(GameManager.get_total_score())
	_actualizar_avatar()

func _actualizar_avatar() -> void:
	if GameManager.save_data and GameManager.save_data.player_avatar_path != "":
		var tex := _cargar_textura_ruta(GameManager.save_data.player_avatar_path)
		if tex:
			avatar_texture.texture = tex
			avatar_texture.visible = true
			avatar_label.visible = false
			return
	avatar_texture.visible = false
	avatar_label.visible = true
	var iniciales := ""
	for part in GameManager.get_player_name().split(" "):
		if part.length() > 0:
			iniciales += part[0].to_upper()
	if iniciales.is_empty():
		iniciales = "AGT"
	avatar_label.text = iniciales

func _on_back_button_pressed() -> void:
	exit_requested.emit()
	EventBus.user_exit.emit()

func _on_score_button_pressed() -> void:
	score_button_pressed.emit()

func _cargar_textura_ruta(path: String) -> Texture2D:
	if path.begins_with("res://") or path.begins_with("user://"):
		var tex = load(path)
		if tex is Texture2D:
			return tex
	else:
		var img = Image.load_from_file(path)
		if img:
			return ImageTexture.create_from_image(img)
	return null

func actualizar_progreso_visual(_save_data: SaveData) -> void:
	_actualizar_ui()

func _configurar_buscador_y_scroll() -> void:
	var main_panel := get_node_or_null("MainPanel") as Control
	var header_bar := get_node_or_null("HeaderBar") as Control
	var main_vbox := $MainPanel/VBoxContainer as VBoxContainer
	if main_vbox == null:
		return

	# Ajusta MainPanel para que empiece bajo HeaderBar y no se salga por abajo
	if main_panel != null:
		var top_margin := 96.0
		if header_bar != null and header_bar.size.y > 0:
			top_margin = header_bar.position.y + header_bar.size.y + 8.0

		main_panel.anchor_left = 0.0
		main_panel.anchor_right = 1.0
		main_panel.anchor_top = 0.0
		main_panel.anchor_bottom = 1.0

		main_panel.offset_left = 24.0
		main_panel.offset_right = -24.0
		main_panel.offset_top = top_margin
		main_panel.offset_bottom = -18.0

	main_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_theme_constant_override("separation", 8)

	var back_row := main_vbox.get_node_or_null("HBoxContainer5") as Control

	_menu_grid = GridContainer.new()
	_menu_grid.name = "GridMinijuegos"
	_menu_grid.columns = 2
	_menu_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu_grid.add_theme_constant_override("h_separation", 12)
	_menu_grid.add_theme_constant_override("v_separation", 8)

	var scroll := ScrollContainer.new()
	scroll.name = "ScrollMinijuegos"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 120)
	scroll.add_child(_menu_grid)

	var filas: Array[Node] = []
	for child in main_vbox.get_children():
		if child is HBoxContainer and child != back_row and child.name.begins_with("HBoxContainer"):
			filas.append(child)

	for fila in filas:
		for card in fila.get_children():
			if card is Control and card.get("minigame_id") != null:
				var ctrl := card as Control
				ctrl.reparent(_menu_grid)
				ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				if ctrl.custom_minimum_size.y > 96:
					ctrl.custom_minimum_size.y = 96
				_menu_cards.append(ctrl)
		main_vbox.remove_child(fila)
		fila.queue_free()

	var barra := _crear_barra_busqueda_menu()
	barra.custom_minimum_size = Vector2(0, 34)
	main_vbox.add_child(barra)
	main_vbox.move_child(barra, 1)

	main_vbox.add_child(scroll)
	if back_row != null:
		main_vbox.move_child(scroll, back_row.get_index())

	_filtrar_minijuegos("")

func _crear_barra_busqueda_menu() -> Control:
	var barra := PanelContainer.new()
	barra.name = "BusquedaMinijuegos"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.075, 0.1, 0.95)
	sb.border_color = Color(0.12, 0.32, 0.4)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	barra.add_theme_stylebox_override("panel", sb)

	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 10)
	barra.add_child(fila)

	var icono := Label.new()
	icono.text = "⌕"
	icono.add_theme_font_size_override("font_size", 18)
	icono.add_theme_color_override("font_color", Color("#27e0c8"))
	fila.add_child(icono)

	_menu_search_input = LineEdit.new()
	_menu_search_input.placeholder_text = "Buscar minijuego por nombre, descripción o ID..."
	_menu_search_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_search_input.clear_button_enabled = true
	_menu_search_input.add_theme_color_override("font_color", Color("#c7d5e0"))
	_menu_search_input.add_theme_color_override("font_placeholder_color", Color("#6b8199"))
	_menu_search_input.add_theme_stylebox_override("normal", _estilo_input_menu(false))
	_menu_search_input.add_theme_stylebox_override("focus", _estilo_input_menu(true))
	var titulo := $MainPanel/VBoxContainer/Label as Label
	if titulo != null:
		_menu_search_input.add_theme_font_override("font", titulo.get_theme_font("font"))
	_menu_search_input.text_changed.connect(_filtrar_minijuegos)
	fila.add_child(_menu_search_input)

	_menu_count_label = Label.new()
	_menu_count_label.add_theme_font_size_override("font_size", 11)
	_menu_count_label.add_theme_color_override("font_color", Color("#6b8199"))
	_menu_count_label.text = "0 módulos"
	fila.add_child(_menu_count_label)
	return barra

func _estilo_input_menu(enfocado: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.05, 0.07, 0.9)
	sb.border_color = Color("#27e0c8") if enfocado else Color("#1f3b4d")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

func _filtrar_minijuegos(texto: String) -> void:
	var consulta := texto.to_lower().strip_edges()
	var visibles := 0
	for card in _menu_cards:
		if not is_instance_valid(card):
			continue
		var titulo := str(card.get("titulo")).to_lower()
		var descripcion := str(card.get("descripcion")).to_lower()
		var id := str(card.get("minigame_id")).to_lower()
		var coincide := consulta.is_empty() or titulo.contains(consulta) or descripcion.contains(consulta) or id.contains(consulta)
		card.visible = coincide
		if coincide:
			visibles += 1
	if is_instance_valid(_menu_count_label):
		_menu_count_label.text = "%d módulo%s" % [visibles, "" if visibles == 1 else "s"]
