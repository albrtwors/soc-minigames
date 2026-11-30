# res://scripts/minigames/log_stream_defender/log_item_2d.gd
extends Panel

## Log individual que cae por un carril (versión 2D).
## Lo instancia y configura LogStreamDefender2D.

signal log_perdido(log_item: Control)

var texto: String = ""
var carril_asignado: int = 0
var respuesta_correcta: int = 0
var velocidad_caida: float = 0.0
var limite_y: float = 0.0
var esta_procesado: bool = false

var _tween: Tween

@onready var lbl_texto: Label = $MarginContainer/Label

func setup(texto_log: String, respuesta: int, velocidad: float, limite: float, mostrar_pista: bool = true) -> void:
	texto = texto_log
	respuesta_correcta = respuesta
	velocidad_caida = velocidad
	limite_y = limite
	pivot_offset = size / 2.0
	if lbl_texto:
		lbl_texto.text = texto_log
	_aplicar_estilo(mostrar_pista)

func _aplicar_estilo(mostrar_pista: bool) -> void:
	var sb := get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	var border := Color(0.45, 0.55, 0.65, 1.0)
	var bg := Color(0.1, 0.13, 0.17, 1.0)
	if mostrar_pista:
		if respuesta_correcta == 1:
			border = Color(1.0, 0.72, 0.2, 1.0)
			bg = Color(0.2, 0.14, 0.08, 1.0)
			if lbl_texto:
				lbl_texto.add_theme_color_override("font_color", Color(1.0, 0.95, 0.8, 1.0))
		elif respuesta_correcta == 2:
			border = Color(1.0, 0.32, 0.32, 1.0)
			bg = Color(0.22, 0.1, 0.1, 1.0)
			if lbl_texto:
				lbl_texto.add_theme_color_override("font_color", Color(1.0, 0.88, 0.88, 1.0))
		elif respuesta_correcta == 0:
			border = Color(0.2, 0.85, 0.45, 1.0)
			bg = Color(0.08, 0.18, 0.12, 1.0)
			if lbl_texto:
				lbl_texto.add_theme_color_override("font_color", Color(0.88, 1.0, 0.92, 1.0))
	else:
		if lbl_texto:
			lbl_texto.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 1.0))
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	add_theme_stylebox_override("panel", sb)

func _process(delta: float) -> void:
	if esta_procesado:
		return
	position.y += velocidad_caida * delta
	if position.y > limite_y:
		esta_procesado = true
		log_perdido.emit(self)

## Congela el log donde esté. Se llama al terminar la partida para
## detener el flujo de datos (ningún log sigue cayendo ni emite log_perdido).
func detener() -> void:
	if esta_procesado:
		return
	esta_procesado = true
	set_process(false)

func destruir_con_exito() -> void:
	_animar_resultado(Color(0.1, 0.4, 0.18), Color(0.15, 0.9, 0.3, 1), true)

func destruir_con_error() -> void:
	esta_procesado = true
	set_process(false)
	if _tween:
		_tween.kill()
	var sb := get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	sb.bg_color = Color(0.45, 0.1, 0.1)
	sb.border_color = Color(1.0, 0.2, 0.2, 1)
	add_theme_stylebox_override("panel", sb)
	var base_x := position.x
	_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(self, "position:x", base_x + 8.0, 0.05)
	_tween.tween_property(self, "position:x", base_x - 8.0, 0.1)
	_tween.tween_property(self, "position:x", base_x, 0.05)
	_tween.tween_property(self, "scale", Vector2.ZERO, 0.25)
	_tween.tween_callback(queue_free)

func _animar_resultado(bg_color: Color, border_color: Color, exito: bool) -> void:
	if esta_procesado:
		return
	esta_procesado = true
	set_process(false)

	if _tween:
		_tween.kill()

	var sb := get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	sb.bg_color = bg_color
	sb.border_color = border_color
	add_theme_stylebox_override("panel", sb)

	_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.set_parallel(true)
	if exito:
		_tween.tween_property(self, "scale", Vector2(1.4, 1.4), 0.1)
	_tween.chain().tween_property(self, "scale", Vector2.ZERO, 0.3)
	_tween.chain().tween_callback(queue_free)
