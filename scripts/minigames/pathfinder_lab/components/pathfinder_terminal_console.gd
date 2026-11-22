extends CanvasLayer
class_name PathfinderTerminalConsole

signal comando_ingresado(texto: String)
signal terminal_abierta
signal terminal_cerrada

@onready var _objective_label: Label = $Root/Objective
@onready var _hint_label: Label = $Root/Hint
@onready var _terminal_panel: PanelContainer = $Root/Terminal
@onready var _title_label: Label = $Root/Terminal/Margin/VBox/Title
@onready var _output: RichTextLabel = $Root/Terminal/Margin/VBox/Output
@onready var _prompt_label: Label = $Root/Terminal/Margin/VBox/InputRow/Prompt
@onready var _input: LineEdit = $Root/Terminal/Margin/VBox/InputRow/Input

var _enfocada: bool = false
var capturar_mouse_al_cerrar: bool = true

func _ready() -> void:
	_input.text_submitted.connect(_on_text_submitted)
	_input.editable = false
	_input.release_focus()
	_terminal_panel.visible = false
	_hint_label.text = "WASD: mover | CLIC: capturar | TAB: terminal | ENTER: ejecutar | ESC: salir"
	_title_label.text = "PATHFINDER LAB // TERMINAL — TAB: escribir"
	actualizar_prompt("/")

func configurar(nombre_fase: String, objetivo: String) -> void:
	_objective_label.text = "%s — %s" % [nombre_fase, objetivo]

func actualizar_prompt(ruta: String) -> void:
	_prompt_label.text = "agent@pathfinder:%s$" % ruta

func escribir(texto: String, color: Color = Color.WHITE) -> void:
	if texto.is_empty():
		_output.append_text("\n")
		return
	_output.append_text("[color=#%s]%s[/color]\n" % [color.to_html(false), texto])

func limpiar() -> void:
	_output.clear()

func abrir() -> void:
	if _enfocada:
		return
	_enfocada = true
	_terminal_panel.visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_input.editable = true
	_input.grab_focus()
	_title_label.text = "PATHFINDER LAB // TERMINAL — TAB: volver al juego"
	terminal_abierta.emit()

func cerrar() -> void:
	_enfocada = false
	_terminal_panel.visible = false
	_input.release_focus()
	_input.editable = false
	_title_label.text = "PATHFINDER LAB // TERMINAL — TAB: escribir"
	if capturar_mouse_al_cerrar:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	terminal_cerrada.emit()

func alternar() -> void:
	if _enfocada:
		cerrar()
	else:
		abrir()

func esta_enfocada() -> bool:
	return _enfocada

func _on_text_submitted(texto: String) -> void:
	var comando := texto.strip_edges()
	_input.text = ""
	if not comando.is_empty():
		comando_ingresado.emit(comando)
	call_deferred("_refocus_input")

func _refocus_input() -> void:
	if not _enfocada:
		return
	_terminal_panel.visible = true
	_input.editable = true
	_input.grab_focus()
	_input.set_caret_column(_input.text.length())
