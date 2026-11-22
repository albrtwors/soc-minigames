# res://scripts/minigames/soc_td_3d/hud_soc_td.gd
# ============================================================
# HUD DEL SOC DEFENDER — "ui/hud_soc_td.tscn"
# ============================================================
# UI en CanvasLayer: cartas de servidores (selección de defensa), presupuesto
# y botón de velocidad (1x/2x).
#
# ESTRUCTURA ESPERADA (ui/hud_soc_td.tscn):
#   hud_soc_td (CanvasLayer)
#   ├── PanelToolbar (HBoxContainer)      <- cartas dinámicas de defensas
#   ├── LblPresupuesto (Label)            <- texto "$ 150"
#   ├── LblTiempo (Label)                 <- texto "01:30" (cuenta atrás)
#   └── BtnVelocidad (Button)             <- "1x" / "2x"
#
# CÓMO SE USA:
#   - El controlador llama a `construir_cartas(costos: Dictionary)`.
#   - El usuario pulsa una carta -> señal `defensa_seleccionada(id_defensa)`.
#   - El controlador llama a `set_presupuesto($)` y `set_velocidad(n)`.
extends CanvasLayer
class_name HudSocTd

## Señales hacia el controlador.
signal defensa_seleccionada(id: String)
signal velocidad_cambiada(n: int)

@onready var panel_toolbar: HBoxContainer = $PanelToolbar
@onready var lbl_presupuesto: Label = $LblPresupuesto
@onready var lbl_tiempo: Label = $LblTiempo
@onready var btn_velocidad: Button = $BtnVelocidad
@onready var cyber_log: CyberLog = $PanelLog

var _costos: Dictionary = {}
var _id_seleccionado: String = ""
var _velocidad: int = 1

var _tooltip: PanelContainer
var _tooltip_titulo: Label
var _tooltip_descripcion: Label


func _ready() -> void:
	if btn_velocidad:
		btn_velocidad.pressed.connect(_alternar_velocidad)
	_asegurar_tooltip()


## Arranca el log de sistema al iniciar una partida.
func iniciar_logs(tiempo: float = 0.0) -> void:
	if cyber_log:
		cyber_log.iniciar(tiempo)


## Convenio público: escribe una línea en el log cyber.
##   tipos: amenaza | defensa | ataque | muerte | sistema | puntos | info
func loguear(tipo: String, mensaje: String) -> void:
	if cyber_log:
		cyber_log.loguear(tipo, mensaje)


## Construye una carta por cada defensa del diccionario {id: costo}.
func construir_cartas(costos: Dictionary) -> void:
	_costos = costos
	if not panel_toolbar:
		return
	for child in panel_toolbar.get_children():
		child.queue_free()

	for id_def in _costos:
		var btn := Button.new()
		btn.text = "%s\n$%d" % [_nombre_defensa(id_def), _costos[id_def]]
		btn.custom_minimum_size = Vector2(110, 54)
		btn.pressed.connect(func(): _seleccionar(id_def))
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		panel_toolbar.add_child(btn)


func _seleccionar(id: String) -> void:
	_id_seleccionado = id
	defensa_seleccionada.emit(id)


## Actualiza el label de presupuesto. `disponible` para saber si la carta
## seleccionada se puede pagar (por ahora solo mostramos el número).
func set_presupuesto(cant: int) -> void:
	if lbl_presupuesto:
		lbl_presupuesto.text = "$ %d" % cant


func set_velocidad(n: int) -> void:
	_velocidad = n
	if btn_velocidad:
		btn_velocidad.text = "%dx" % n


## Muestra el tiempo restante en formato MM:SS (redondeado hacia arriba).
func set_tiempo(seg: float) -> void:
	if lbl_tiempo:
		var total := maxi(0, int(ceil(seg)))
		lbl_tiempo.text = "%02d:%02d" % [total / 60, total % 60]


func _alternar_velocidad() -> void:
	_velocidad = 2 if _velocidad == 1 else 1
	set_velocidad(_velocidad)
	velocidad_cambiada.emit(_velocidad)


func mostrar_tooltip(titulo: String, descripcion: String, screen_pos: Vector2) -> void:
	if descripcion.strip_edges().is_empty():
		return
	_asegurar_tooltip()
	_tooltip_titulo.text = titulo
	_tooltip_descripcion.text = descripcion
	_tooltip.visible = true
	_tooltip.move_to_front()
	mover_tooltip(screen_pos)


func mover_tooltip(screen_pos: Vector2) -> void:
	if not _tooltip or not _tooltip.visible:
		return
	var viewport_size: Vector2 = get_viewport().size
	var tooltip_size := _tooltip.get_combined_minimum_size()
	var x := clampf(screen_pos.x + 18.0, 8.0, maxf(8.0, viewport_size.x - tooltip_size.x - 8.0))
	var y := clampf(screen_pos.y + 18.0, 8.0, maxf(8.0, viewport_size.y - tooltip_size.y - 8.0))
	_tooltip.position = Vector2(x, y)


func ocultar_tooltip() -> void:
	if _tooltip:
		_tooltip.visible = false


func _asegurar_tooltip() -> void:
	if _tooltip and is_instance_valid(_tooltip):
		return

	_tooltip = PanelContainer.new()
	_tooltip.name = "TooltipDefensa"
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.custom_minimum_size = Vector2(320, 0)
	_tooltip.visible = false

	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.02, 0.05, 0.09, 0.94)
	estilo.border_color = Color(0.41, 0.85, 0.87, 0.9)
	estilo.set_border_width_all(1)
	estilo.set_corner_radius_all(8)
	estilo.set_content_margin_all(12)
	_tooltip.add_theme_stylebox_override("panel", estilo)

	var contenedor := VBoxContainer.new()
	contenedor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contenedor.add_theme_constant_override("separation", 6)
	_tooltip.add_child(contenedor)

	_tooltip_titulo = Label.new()
	_tooltip_titulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_titulo.text = ""
	_tooltip_titulo.add_theme_color_override("font_color", Color(0.41, 0.85, 0.87, 1.0))
	_tooltip_titulo.add_theme_font_size_override("font_size", 16)
	contenedor.add_child(_tooltip_titulo)

	_tooltip_descripcion = Label.new()
	_tooltip_descripcion.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_descripcion.custom_minimum_size = Vector2(280, 0)
	_tooltip_descripcion.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tooltip_descripcion.add_theme_color_override("font_color", Color(0.78, 0.86, 0.92, 1.0))
	_tooltip_descripcion.add_theme_font_size_override("font_size", 13)
	contenedor.add_child(_tooltip_descripcion)

	add_child(_tooltip)


func _nombre_defensa(id: String) -> String:
	match id:
		"server_pdu": return "PDU"
		"firewall": return "FW"
		"wall_ids": return "IDS"
		"antivirus": return "AV"
		"honeypot": return "TRAMP"
		"ips": return "IPS"
		_: return id.to_upper()
