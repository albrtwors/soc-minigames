extends PanelContainer
class_name LabAppWindow

signal closed
signal minimized
signal maximized_changed(maximizada: bool)
signal focused

const FONT_MAIN := preload("res://assets/fonts/RobotoMono-Regular.ttf")
const FONT_BOLD := preload("res://assets/fonts/RobotoMono-Bold.ttf")
const FONT_TERM := preload("res://assets/fonts/VT323-Regular.ttf")

const COLOR_PANEL := Color("#0d151d")
const COLOR_PANEL_ALT := Color("#111c26")
const COLOR_BORDER := Color("#1f3b4d")
const COLOR_TEXT := Color("#c7d5e0")
const COLOR_MUTED := Color("#6b8199")
const COLOR_ACCENT := Color("#27e0c8")
const COLOR_GREEN := Color("#39ff88")
const COLOR_RED := Color("#ff4d5e")
const COLOR_AMBER := Color("#ffb020")
const COLOR_CYAN := Color("#38b6ff")

const TITLEBAR_ALTO := 36
const TAMANO_MINIMO := Vector2(680, 400)
const BORDE_RESIZE := 5
const ESQUINA_RESIZE := 11

var accent_color: Color = COLOR_ACCENT
var _content: VBoxContainer
var _title_bar: PanelContainer
var _title_label: Label
var _btn_maximizar: Button
var _drag_offset: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _maximizada: bool = false
var _rect_restauracion := Rect2()
var _resize_dir := Vector2i.ZERO
var _resize_inicio_pos := Vector2.ZERO
var _resize_inicio_size := Vector2.ZERO
var _resize_inicio_mouse := Vector2.ZERO
var _parent_resize_conectado: bool = false
var _activa: bool = false
var _handles_overlay: Control

func configurar_ventana(titulo: String, color: Color, tamano: Vector2) -> void:
	accent_color = color
	custom_minimum_size = TAMANO_MINIMO
	size = tamano.max(TAMANO_MINIMO)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	_title_bar = PanelContainer.new()
	_title_bar.custom_minimum_size.y = TITLEBAR_ALTO
	_title_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_title_bar.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_title_bar.gui_input.connect(_on_title_gui_input)
	root.add_child(_title_bar)

	var bar_margin := MarginContainer.new()
	bar_margin.add_theme_constant_override("margin_left", 10)
	bar_margin.add_theme_constant_override("margin_right", 4)
	bar_margin.add_theme_constant_override("margin_top", 3)
	bar_margin.add_theme_constant_override("margin_bottom", 3)
	_title_bar.add_child(bar_margin)

	var bar_hb := HBoxContainer.new()
	bar_hb.add_theme_constant_override("separation", 8)
	bar_margin.add_child(bar_hb)

	var dot := Label.new()
	dot.text = "●"
	dot.add_theme_font_override("font", FONT_BOLD)
	dot.add_theme_font_size_override("font_size", 11)
	dot.add_theme_color_override("font_color", color)
	bar_hb.add_child(dot)

	_title_label = Label.new()
	_title_label.text = titulo
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.add_theme_font_override("font", FONT_BOLD)
	_title_label.add_theme_font_size_override("font_size", 12)
	_title_label.add_theme_color_override("font_color", COLOR_TEXT)
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar_hb.add_child(_title_label)

	var min_btn := _boton_titulo("—", "Minimizar")
	min_btn.pressed.connect(minimizar)
	bar_hb.add_child(min_btn)

	_btn_maximizar = _boton_titulo("□", "Maximizar")
	_btn_maximizar.pressed.connect(alternar_maximizado)
	bar_hb.add_child(_btn_maximizar)

	var close_btn := _boton_titulo("✕", "Cerrar", COLOR_RED)
	close_btn.pressed.connect(func(): closed.emit())
	bar_hb.add_child(close_btn)

	var body_margin := MarginContainer.new()
	body_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 10)
	body_margin.add_theme_constant_override("margin_top", 8)
	body_margin.add_theme_constant_override("margin_right", 10)
	body_margin.add_theme_constant_override("margin_bottom", 10)
	root.add_child(body_margin)

	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	body_margin.add_child(_content)

	_crear_handles_redimension()
	_actualizar_estilo_panel()
	if get_parent() is Control and not _parent_resize_conectado:
		get_parent().resized.connect(_on_parent_resized)
		_parent_resize_conectado = true

func get_content() -> VBoxContainer:
	return _content

func maximizar() -> void:
	if _maximizada or not (get_parent() is Control):
		return
	_rect_restauracion = Rect2(position, size)
	_maximizada = true
	_ajustar_a_padre()
	_establecer_handles_visibles(false)
	_actualizar_boton_maximizar()
	maximized_changed.emit(true)

func restaurar() -> void:
	if not _maximizada:
		return
	_maximizada = false
	position = _rect_restauracion.position
	size = _rect_restauracion.size.max(TAMANO_MINIMO)
	_establecer_handles_visibles(true)
	_limitar_al_padre()
	_actualizar_boton_maximizar()
	maximized_changed.emit(false)

func alternar_maximizado() -> void:
	if _maximizada:
		restaurar()
	else:
		maximizar()

func minimizar() -> void:
	hide()
	minimized.emit()

func enfocar_ventana() -> void:
	show()
	move_to_front()
	grab_focus()
	marcar_activa(true)
	focused.emit()

func marcar_activa(activa: bool) -> void:
	if _activa == activa:
		return
	_activa = activa
	_actualizar_estilo_panel()

func esta_maximizada() -> bool:
	return _maximizada

func _ajustar_a_padre() -> void:
	var padre := get_parent() as Control
	if padre == null:
		return
	position = Vector2.ZERO
	size = padre.size.max(TAMANO_MINIMO)

func _limitar_al_padre() -> void:
	var padre := get_parent() as Control
	if padre == null:
		return
	var rect := Rect2(position, size)
	rect.size = rect.size.min(padre.size).max(TAMANO_MINIMO)
	rect.position.x = clamp(rect.position.x, 0.0, max(0.0, padre.size.x - rect.size.x))
	rect.position.y = clamp(rect.position.y, 0.0, max(0.0, padre.size.y - rect.size.y))
	position = rect.position
	size = rect.size

func _actualizar_boton_maximizar() -> void:
	if is_instance_valid(_btn_maximizar):
		_btn_maximizar.text = "❐" if _maximizada else "□"
		_btn_maximizar.tooltip_text = "Restaurar" if _maximizada else "Maximizar"

func _actualizar_estilo_panel() -> void:
	var borde := accent_color if _activa else COLOR_BORDER
	var panel_sb := ui_stylebox(Color("#0a131b"), borde, 1, 10, 0)
	panel_sb.shadow_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.24 if _activa else 0.14)
	panel_sb.shadow_size = 16 if _activa else 12
	panel_sb.shadow_offset = Vector2(0, 6)
	add_theme_stylebox_override("panel", panel_sb)
	if is_instance_valid(_title_bar):
		var bar_sb := ui_stylebox(Color("#101d28") if _activa else Color("#0c1720"), borde, 1, 0, 0)
		bar_sb.border_width_bottom = 1
		bar_sb.border_width_left = 0
		bar_sb.border_width_top = 0
		bar_sb.border_width_right = 0
		bar_sb.corner_radius_top_left = 10
		bar_sb.corner_radius_top_right = 10
		_title_bar.add_theme_stylebox_override("panel", bar_sb)

func _boton_titulo(texto: String, tooltip: String, hover_color: Color = COLOR_TEXT) -> Button:
	var btn := Button.new()
	btn.text = texto
	btn.tooltip_text = tooltip
	btn.flat = true
	btn.custom_minimum_size = Vector2(30, 26)
	btn.add_theme_font_override("font", FONT_BOLD)
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color", COLOR_MUTED)
	btn.add_theme_color_override("font_hover_color", hover_color)
	btn.add_theme_color_override("font_pressed_color", hover_color)
	btn.add_theme_stylebox_override("hover", ui_stylebox(Color("#172635"), hover_color, 1, 4, 0))
	btn.add_theme_stylebox_override("pressed", ui_stylebox(Color("#0a1117"), hover_color, 1, 4, 0))
	return btn

func _crear_handles_redimension() -> void:
	_handles_overlay = Control.new()
	_handles_overlay.name = "ResizeHandles"
	_handles_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_handles_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_handles_overlay.z_index = 20
	add_child(_handles_overlay)
	_crear_handle(Vector2i(-1, 0), Control.PRESET_LEFT_WIDE, 0, 0, BORDE_RESIZE, 0, Control.CURSOR_HSIZE)
	_crear_handle(Vector2i(1, 0), Control.PRESET_RIGHT_WIDE, -BORDE_RESIZE, 0, 0, 0, Control.CURSOR_HSIZE)
	_crear_handle(Vector2i(0, -1), Control.PRESET_TOP_WIDE, 0, 0, 0, BORDE_RESIZE, Control.CURSOR_VSIZE)
	_crear_handle(Vector2i(0, 1), Control.PRESET_BOTTOM_WIDE, 0, -BORDE_RESIZE, 0, 0, Control.CURSOR_VSIZE)
	_crear_handle(Vector2i(-1, -1), Control.PRESET_TOP_LEFT, 0, 0, ESQUINA_RESIZE, ESQUINA_RESIZE, Control.CURSOR_FDIAGSIZE)
	_crear_handle(Vector2i(1, -1), Control.PRESET_TOP_RIGHT, -ESQUINA_RESIZE, 0, 0, ESQUINA_RESIZE, Control.CURSOR_BDIAGSIZE)
	_crear_handle(Vector2i(-1, 1), Control.PRESET_BOTTOM_LEFT, 0, -ESQUINA_RESIZE, ESQUINA_RESIZE, 0, Control.CURSOR_BDIAGSIZE)
	_crear_handle(Vector2i(1, 1), Control.PRESET_BOTTOM_RIGHT, -ESQUINA_RESIZE, -ESQUINA_RESIZE, 0, 0, Control.CURSOR_FDIAGSIZE)

func _crear_handle(dir: Vector2i, preset: Control.LayoutPreset, left: float, top: float, right: float, bottom: float, cursor: Control.CursorShape) -> void:
	var handle := Control.new()
	handle.set_anchors_preset(preset)
	handle.offset_left = left
	handle.offset_top = top
	handle.offset_right = right
	handle.offset_bottom = bottom
	handle.mouse_filter = Control.MOUSE_FILTER_STOP
	handle.mouse_default_cursor_shape = cursor
	handle.z_index = 20
	handle.gui_input.connect(_on_resize_gui_input.bind(dir, handle))
	_handles_overlay.add_child(handle)

func _establecer_handles_visibles(visibles: bool) -> void:
	if is_instance_valid(_handles_overlay):
		_handles_overlay.visible = visibles

func _on_resize_gui_input(event: InputEvent, dir: Vector2i, _handle: Control) -> void:
	if _maximizada:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_resize_dir = dir
			_resize_inicio_pos = position
			_resize_inicio_size = size
			_resize_inicio_mouse = get_global_mouse_position()
			move_to_front()
			marcar_activa(true)
			focused.emit()
			get_viewport().set_input_as_handled()
		else:
			_resize_dir = Vector2i.ZERO
	elif event is InputEventMouseMotion and _resize_dir != Vector2i.ZERO:
		_aplicar_redimensionado()
		get_viewport().set_input_as_handled()

func _aplicar_redimensionado() -> void:
	var delta := get_global_mouse_position() - _resize_inicio_mouse
	var pos := _resize_inicio_pos
	var tam := _resize_inicio_size
	var limite := size
	if get_parent() is Control:
		limite = (get_parent() as Control).size

	if _resize_dir.x < 0:
		var derecha := _resize_inicio_pos.x + _resize_inicio_size.x
		var nueva_x: float = clampf(_resize_inicio_pos.x + delta.x, 0.0, derecha - TAMANO_MINIMO.x)
		tam.x = derecha - nueva_x
		pos.x = nueva_x
	elif _resize_dir.x > 0:
		tam.x = clamp(_resize_inicio_size.x + delta.x, TAMANO_MINIMO.x, limite.x - _resize_inicio_pos.x)

	if _resize_dir.y < 0:
		var abajo := _resize_inicio_pos.y + _resize_inicio_size.y
		var nueva_y: float = clampf(_resize_inicio_pos.y + delta.y, 0.0, abajo - TAMANO_MINIMO.y)
		tam.y = abajo - nueva_y
		pos.y = nueva_y
	elif _resize_dir.y > 0:
		tam.y = clamp(_resize_inicio_size.y + delta.y, TAMANO_MINIMO.y, limite.y - _resize_inicio_pos.y)

	position = pos
	size = tam

func _on_title_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			_dragging = false
			alternar_maximizado()
			return
		if event.pressed:
			if _maximizada:
				var proporcion: float = (get_global_mouse_position().x - global_position.x) / maxf(1.0, size.x)
				var restaurado := _rect_restauracion
				restaurado.position = get_global_mouse_position() - Vector2(restaurado.size.x * proporcion, 18.0)
				_rect_restauracion = restaurado
				restaurar()
			_dragging = true
			_drag_offset = get_global_mouse_position() - global_position
			move_to_front()
			grab_focus()
			marcar_activa(true)
			focused.emit()
		else:
			_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		var target := get_global_mouse_position() - _drag_offset
		if get_parent() is Control:
			var padre := get_parent() as Control
			target.x = clamp(target.x, -size.x + 140.0, padre.size.x - 140.0)
			target.y = clamp(target.y, 0.0, padre.size.y - TITLEBAR_ALTO)
		global_position = target

func _on_parent_resized() -> void:
	if _maximizada:
		_ajustar_a_padre()
	else:
		_limitar_al_padre()

func ui_label(texto: String, tamano: int = 12, color: Color = COLOR_TEXT, bold: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = texto
	lbl.add_theme_font_override("font", FONT_BOLD if bold else FONT_MAIN)
	lbl.add_theme_font_size_override("font_size", tamano)
	lbl.add_theme_color_override("font_color", color)
	return lbl

func ui_button(texto: String, color: Color = COLOR_ACCENT, alto: int = 30) -> Button:
	var btn := Button.new()
	btn.text = texto
	btn.custom_minimum_size.y = alto
	btn.add_theme_font_override("font", FONT_BOLD)
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_color_override("font_color", color)
	btn.add_theme_color_override("font_hover_color", color.lightened(0.18))
	btn.add_theme_color_override("font_pressed_color", color)
	btn.add_theme_stylebox_override("normal", ui_stylebox(COLOR_PANEL_ALT, COLOR_BORDER, 1, 5, 7))
	btn.add_theme_stylebox_override("hover", ui_stylebox(COLOR_BORDER.darkened(0.55), color, 1, 5, 7))
	btn.add_theme_stylebox_override("pressed", ui_stylebox(COLOR_BORDER.darkened(0.7), color, 1, 5, 7))
	btn.add_theme_stylebox_override("disabled", ui_stylebox(Color("#0a1117"), Color("#243442"), 1, 5, 7))
	return btn

func ui_line_edit(placeholder: String = "") -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.add_theme_font_override("font", FONT_MAIN)
	le.add_theme_font_size_override("font_size", 13)
	le.add_theme_color_override("font_color", COLOR_TEXT)
	le.add_theme_color_override("font_placeholder_color", COLOR_MUTED)
	le.add_theme_color_override("caret_color", COLOR_ACCENT)
	le.add_theme_stylebox_override("normal", ui_stylebox(Color("#071017"), COLOR_BORDER, 1, 4, 7))
	le.add_theme_stylebox_override("focus", ui_stylebox(Color("#0a1c25"), COLOR_ACCENT, 1, 4, 7))
	return le

func ui_text_edit(alto: int = 120) -> TextEdit:
	var te := TextEdit.new()
	te.custom_minimum_size.y = alto
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.add_theme_font_override("font", FONT_MAIN)
	te.add_theme_font_size_override("font_size", 12)
	te.add_theme_color_override("font_color", COLOR_TEXT)
	te.add_theme_color_override("caret_color", COLOR_ACCENT)
	te.add_theme_stylebox_override("normal", ui_stylebox(Color("#071017"), COLOR_BORDER, 1, 4, 8))
	te.add_theme_stylebox_override("focus", ui_stylebox(Color("#0a1c25"), COLOR_ACCENT, 1, 4, 8))
	return te

func ui_rich(tamano: int = 12, alto: int = 0) -> RichTextLabel:
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = alto <= 0
	rt.scroll_active = alto > 0
	rt.scroll_following = true
	rt.add_theme_font_override("normal_font", FONT_MAIN)
	rt.add_theme_font_size_override("normal_font_size", tamano)
	rt.add_theme_color_override("default_color", COLOR_TEXT)
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if alto > 0:
		rt.custom_minimum_size.y = alto
		rt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return rt

func ui_panel(pad: int = 10) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", ui_stylebox(COLOR_PANEL, COLOR_BORDER, 1, 6, 0))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", pad)
	margin.add_theme_constant_override("margin_top", pad)
	margin.add_theme_constant_override("margin_right", pad)
	margin.add_theme_constant_override("margin_bottom", pad)
	panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 7)
	margin.add_child(vb)
	return vb

func ui_panel_root(vb: VBoxContainer) -> Control:
	if vb == null:
		return null
	var margin := vb.get_parent()
	if margin == null:
		return null
	return margin.get_parent() as Control

func ui_separator() -> HSeparator:
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 8)
	return sep

func ui_stylebox(bg: Color, border: Color, width: int = 1, radius: int = 6, pad: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	if pad > 0:
		sb.content_margin_left = pad
		sb.content_margin_right = pad
		sb.content_margin_top = max(2, pad - 3)
		sb.content_margin_bottom = max(2, pad - 3)
	return sb

func escapar_bbcode(texto: String) -> String:
	return texto.replace("[", "[lb]")
