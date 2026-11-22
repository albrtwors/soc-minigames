# res://scripts/minigames/web_audit_lab/WebAuditOS.gd
extends Control

signal minijuego_completado(puntos: int)

@export var datos_nivel: NivelWebAuditData # El Resource solo pasa datos

var puntos_actuales: int = 150
var partida_activa: bool = false
var _controlado_por_frame: bool = false

# Referencias a los contenedores del OS
@onready var workspace: Control = $Desktop/Workspace
@onready var lbl_hostname: Label = $Desktop/TopBar/HostLabel
@onready var lbl_timer: Label = $Desktop/TopBar/TimerLabel
@onready var lbl_score: Label = $Desktop/TopBar/ScoreLabel

# Diccionario para instanciar apps dinámicamente
const APP_SCENES = {
	"browser": preload("res://scenes/minigames/web_audit_lab_own/apps/BrowserApp.tscn"),
	"proxy": preload("res://scenes/minigames/web_audit_lab_own/apps/ProxyApp.tscn"),
	"terminal": preload("res://scenes/minigames/web_audit_lab_own/apps/TerminalApp.tscn")
}

var app_activa: Node = null

func _ready() -> void:
	# Conectar botones de la barra de tareas inferior del OS
	$Desktop/TaskBar/BtnBrowser.pressed.connect(func(): abrir_app("browser"))
	$Desktop/TaskBar/BtnProxy.pressed.connect(func(): abrir_app("proxy"))
	$Desktop/TaskBar/BtnTerminal.pressed.connect(func(): abrir_app("terminal"))

# Contrato con tu minigame_frame.gd
func inicializar_minijuego(data: Resource) -> void:
	_controlado_por_frame = true
	partida_activa = true
	if data is NivelWebAuditData:
		datos_nivel = data
	
	_iniciar_sistema()

func _iniciar_sistema() -> void:
	if datos_nivel:
		lbl_hostname.text = "%s@%s" % [datos_nivel.usuario_inicial, datos_nivel.host_objetivo]
	
	# Abrir app por defecto según la fase (Ej: si es PrivEsc, abre la terminal de golpe)
	if datos_nivel and datos_nivel.fase == NivelWebAuditData.Fase.PRIVESC_SUID:
		abrir_app("terminal")
	else:
		abrir_app("browser") # Por defecto arranca el navegador

func abrir_app(id_app: String) -> void:
	# Destruir app anterior si existe en el workspace
	if is_instance_valid(app_activa):
		app_activa.queue_free()
	
	if not APP_SCENES.has(id_app):
		return
		
	var escena_app = APP_SCENES[id_app].instantiate()
	workspace.add_child(escena_app)
	escena_app.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	# Inyectar los datos del Resource a la aplicación activa
	if escena_app.has_method("inicializar_app"):
		escena_app.inicializar_app(datos_nivel, self)
		
	app_activa = escena_app

# Método global para que cualquier app le comunique éxito al OS
func reportar_exito_mision(puntos_extra: int = 0) -> void:
	if not partida_activa: return
	partida_activa = false
	puntos_actuales += puntos_extra
	
	# Efecto visual o sonido de victoria y cierre
	get_tree().create_timer(1.5).timeout.connect(func():
		minijuego_completado.emit(puntos_actuales)
	)

func detener_partida() -> void:
	partida_activa = false
