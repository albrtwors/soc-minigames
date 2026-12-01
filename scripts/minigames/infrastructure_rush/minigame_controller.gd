# res://scripts/minigames/infrastructure_rush/minigame_controller.gd
extends Node3D

## Minijuego 3D "Infrastructure Hardening & Topology Rush".
## El jugador cablea la topología requerida y/o bastiona los nodos antes de
## lanzar una auditoría (TEST). Tres fases configurables desde el recurso.
## Contrato del marco: signal minijuego_completado(puntos), inicializar_minijuego(),
## detener_partida(). Emite EventBus.puntos_actualizados.

signal minijuego_completado(puntos: int)

enum EstadoCamara { MACRO, MICRO }

const FASE_TOPOLOGIA: int = 0
const FASE_BASTIONADO: int = 1
const FASE_INTEGRADO: int = 2

const FONT_ORBITRON: String = "res://assets/fonts/Orbitron-Black.ttf"
const DEFAULT_NIVEL_PATH: String = "res://scripts/data/topologia_levels/nivel_1_soho_topologia.tres"

const AYUDA_NIVELES := {
	"infra_topologia_1": "Backbone: ISP→ROUTER→SWITCH. Desde el SWITCH reparte LAN a PC, impresora, AP y NAS.",
	"infra_topologia_2": "Primero WAN→FW. Luego saca DMZ y LAN desde el firewall; WEB y MAIL cuelgan del switch DMZ.",
	"infra_topologia_3": "Orden: BORDE→CORE, CORE→DIST-A/B y después cada distribución a sus equipos finales.",
	"infra_integrado_4": "Cablea FW→DMZ→WEB y FW→LAN→APP→DB. Corrige RDP en WAN, TLS, parches, SMBv1, root remoto y MFA.",
	"infra_integrado_5": "CORE conecta con IAM, SIEM, BACKUP y OPS; bastiona MFA, rotación, logs cifrados, jump host y backup.",
	"infra_integrado_6": "Jerarquía WAN→FW→CORE; DMZ separada, APP→DB y MGMT por jump. Prioriza IPS, WAF, TDE, MFA y backups."
}

const CameraControllerScript := preload("res://scripts/minigames/infrastructure_rush/camera_controller.gd")
const TopologyManagerScript := preload("res://scripts/minigames/infrastructure_rush/topology_manager.gd")
const TrafficSimulatorScript := preload("res://scripts/minigames/infrastructure_rush/traffic_simulator.gd")

const COLOR_CABLE_OK := Color(0.2, 0.9, 0.4)
const COLOR_CABLE_PENDIENTE := Color(0.95, 0.65, 0.2)
const COLOR_CABLE_ERROR := Color(1.0, 0.2, 0.2)
const COLOR_OK := Color(0.2, 0.95, 0.4)
const COLOR_FAIL := Color(1.0, 0.3, 0.3)
const COLOR_ACTIVO := Color(0.0, 1.0, 0.7)

var fase: int = FASE_INTEGRADO
var dispositivos_data: Array[Dictionary] = []
var conexiones_requeridas: Array[Dictionary] = []
var tiempo_limite: float = 120.0
var puntos_por_acierto: int = 100
var penalizacion_error: int = 25
var intentos_test: int = 3
var intentos_total: int = 3
var puntos_cable_correcto: int = 200
var puntos_nodo_perfecto: int = 150
var puntos_bonus_por_segundo: int = 10
var penalizacion_segmentacion: int = 100
var penalizacion_test: int = 150
var velocidad_test: float = 2.0

var estado_camara: EstadoCamara = EstadoCamara.MACRO
var puntos_actuales: int = 0
var partida_activa: bool = false
var partida_terminada: bool = false
var _controlado_por_frame: bool = false
var _test_en_curso: bool = false
var _tiempo_restante: float = 0.0
var _seleccion_actual: String = ""
var _panel_device_actual: String = ""
var _pendientes_ok: int = 0
var _pendientes_fail: int = 0
var _dispositivos_runtime: Dictionary = {}
var _cables: Array = []
var _conexiones_logradas: Dictionary = {}
var _data_runtime: NivelTopologiaData = null
var _hover_actual: String = ""
var _mouse_world: Vector3 = Vector3.ZERO
var _last_click_device: String = ""
var _last_click_time: float = -10.0
var _feedback_tween: Tween
var _ayuda_minimizada: bool = true

@onready var _camara_system: CameraControllerScript = $CameraSystem
@onready var _camara: Camera3D = $CameraSystem/MainCamera3D
@onready var _topology: TopologyManagerScript = $TopologyManager
@onready var _traffic: TrafficSimulatorScript = $TrafficSimulator
@onready var _game_timer: Timer = $GameTimer

@onready var _lbl_fase: Label = $CanvasHUD/HUDMain/LblFase
@onready var _lbl_tiempo: Label = $CanvasHUD/HUDMain/LblTiempo
@onready var _lbl_puntos: Label = $CanvasHUD/HUDMain/LblPuntos
@onready var _lbl_intentos: Label = $CanvasHUD/HUDMain/LblIntentos
@onready var _lbl_progreso: Label = $CanvasHUD/HUDMain/LblProgreso
@onready var _lbl_estado: Label = $CanvasHUD/HUDMain/LblEstado
@onready var _panel_ayuda: PanelContainer = $CanvasHUD/HUDMain/PanelAyuda
@onready var _btn_toggle_ayuda: Button = $CanvasHUD/HUDMain/PanelAyuda/VBoxAyuda/BtnToggleAyuda
@onready var _rich_ayuda: RichTextLabel = $CanvasHUD/HUDMain/PanelAyuda/VBoxAyuda/RichTextAyuda
@onready var _lbl_feedback: Label = $CanvasHUD/HUDMain/LblFeedback
@onready var _btn_test: Button = $CanvasHUD/HUDMain/BtnLanzarTest
@onready var _panel_hardening: PanelContainer = $CanvasHUD/HUDMain/PanelHardening
@onready var _lbl_device_name: Label = $CanvasHUD/HUDMain/PanelHardening/VBox/LblDeviceName
@onready var _lbl_device_hint: Label = $CanvasHUD/HUDMain/PanelHardening/VBox/LblDeviceHint
@onready var _vbox_directivas: VBoxContainer = $CanvasHUD/HUDMain/PanelHardening/VBox/VBoxDirectivas
@onready var _modal_resultado: Control = $CanvasHUD/HUDMain/ModalResultado
@onready var _lbl_resultado: Label = $CanvasHUD/HUDMain/ModalResultado/Center/VBox/LblResultado
@onready var _btn_zoom_out: Button = $CanvasHUD/HUDMain/PanelCamara/VBoxCamara/HBoxZoom/BtnZoomOut
@onready var _btn_zoom_in: Button = $CanvasHUD/HUDMain/PanelCamara/VBoxCamara/HBoxZoom/BtnZoomIn
@onready var _btn_freecam: Button = $CanvasHUD/HUDMain/PanelCamara/VBoxCamara/BtnFreecam
@onready var _btn_vista_default: Button = $CanvasHUD/HUDMain/PanelCamara/VBoxCamara/BtnVistaDefault

func _ready() -> void:
	_camara_system.configurar_vista_macro()
	_configurar_ayuda()
	_configurar_camara_ui()

	get_tree().create_timer(0.15).timeout.connect(func():
		if _controlado_por_frame:
			return
		_cargar_nivel_predeterminado()
		_cargar_escena_nivel()
		partida_activa = true
		_tiempo_restante = tiempo_limite
		_game_timer.start(tiempo_limite)
		_actualizar_hud()
		_mostrar_feedback(_texto_fase(), Color(0.4, 0.85, 1.0))
		_btn_test.disabled = false
	)

func _process(_delta: float) -> void:
	if partida_activa and _game_timer and not partida_terminada:
		_tiempo_restante = _game_timer.time_left
	if not _seleccion_actual.is_empty():
		_topology.actualizar_preview(_seleccion_actual, _mouse_world, COLOR_ACTIVO)
	_actualizar_hud()

# --- HIDRATACIÓN ---

## PUNTO DE ENTRADA: llamado por MinigameFrame al iniciar la partida.
func inicializar_minijuego(data_nivel: NivelArcadeData) -> void:
	_controlado_por_frame = true
	_reset_estado_partida()

	if data_nivel is NivelTopologiaData:
		_aplicar_data(data_nivel as NivelTopologiaData)
	else:
		_cargar_nivel_predeterminado()

	_cargar_escena_nivel()
	partida_activa = true
	_tiempo_restante = tiempo_limite
	_game_timer.start(tiempo_limite)
	_actualizar_hud()
	_mostrar_feedback(_texto_fase(), Color(0.4, 0.85, 1.0))
	if _btn_test:
		_btn_test.disabled = false

## El marco llama esto al salir o agotar el tiempo: congela la partida.
func detener_partida() -> void:
	partida_activa = false
	partida_terminada = true
	_test_en_curso = false
	_pendientes_ok = 0
	_pendientes_fail = 0
	if _game_timer:
		_game_timer.stop()
	if _btn_test:
		_btn_test.disabled = true
	if _traffic:
		_traffic.limpiar()
	_cancelar_seleccion()
	if _topology:
		_topology.limpiar_hover()
	if _camara_system:
		_camara_system.restablecer_vista_default()

func get_assistant_state() -> Dictionary:
	var logradas: Array[Dictionary] = []
	var pendientes: Array[Dictionary] = []
	for req in conexiones_requeridas:
		var estado := _estado_conexion(req)
		var entrada := {
			"origen": estado["origen"],
			"destino": estado["destino"],
			"etiqueta": estado["etiqueta"],
			"rol": estado["rol"],
			"cable_ok": estado["cable_ok"],
			"direccion_ok": estado["direccion_ok"],
			"hardening_ok": estado["hardening_ok"],
		}
		if estado["completa"]:
			logradas.append(entrada)
		else:
			pendientes.append(entrada)

	var dispositivos: Array[Dictionary] = []
	for id in _dispositivos_runtime:
		var def: Dictionary = _dispositivos_runtime[id]["def"]
		var directivas: Array[Dictionary] = []
		for dir in def.get("directivas", []):
			directivas.append({
				"etiqueta": dir.get("etiqueta", ""),
				"estado_actual": bool(dir.get("estado", false)),
				"estado_correcto": bool(dir.get("correcta", false)),
			})
		dispositivos.append({
			"id": id,
			"nombre": def.get("nombre", id),
			"tipo": def.get("tipo", ""),
			"rol": def.get("rol", ""),
			"bastionado_correcto": _es_nodo_perfecto(id),
			"directivas": directivas,
		})

	return {
		"minijuego": "infrastructure_rush",
		"fase": fase,
		"puntos": puntos_actuales,
		"tiempo_restante_segundos": int(maxf(0.0, ceil(_game_timer.time_left))) if _game_timer else int(_tiempo_restante),
		"auditorias_restantes": intentos_test,
		"hardening_requerido": _requiere_hardening(),
		"test_en_curso": _test_en_curso,
		"conexiones_logradas": logradas,
		"conexiones_pendientes": pendientes,
		"dispositivos": dispositivos,
		"dispositivo_seleccionado": _panel_device_actual if not _panel_device_actual.is_empty() else _seleccion_actual,
		"camara": {
			"modo": "FREECAM" if _camara_system and _camara_system.freecam_activa else ("MICRO" if estado_camara == EstadoCamara.MICRO else "MACRO"),
			"freecam_activa": _camara_system.freecam_activa if _camara_system else false,
			"fov": _camara.fov if _camara else 0.0,
		},
	}


func _reset_estado_partida() -> void:
	puntos_actuales = 0
	partida_activa = false
	partida_terminada = false
	_test_en_curso = false
	_pendientes_ok = 0
	_pendientes_fail = 0
	_seleccion_actual = ""
	_panel_device_actual = ""
	_hover_actual = ""
	_mouse_world = Vector3.ZERO
	_last_click_device = ""
	_last_click_time = -10.0
	_cables.clear()
	_conexiones_logradas.clear()
	_dispositivos_runtime.clear()
	if _feedback_tween:
		_feedback_tween.kill()
	_feedback_tween = null
	if _topology:
		_topology.ocultar_preview()
		_topology.limpiar_hover()
	if _camara_system:
		_camara_system.detener_transiciones()
		_camara_system.configurar_vista_macro()
	if _traffic:
		_traffic.limpiar()
	if _modal_resultado:
		_modal_resultado.hide()
	if _panel_hardening:
		_panel_hardening.hide()
	if _lbl_feedback:
		_lbl_feedback.text = ""
		_lbl_feedback.modulate.a = 1.0
	if _lbl_estado:
		_lbl_estado.text = ""

func _aplicar_data(nd: NivelTopologiaData) -> void:
	_data_runtime = nd.duplicate(true) as NivelTopologiaData
	fase = clampi(_data_runtime.fase, 0, 2)
	tiempo_limite = _data_runtime.tiempo_limite
	puntos_por_acierto = _data_runtime.puntos_por_acierto
	penalizacion_error = _data_runtime.penalizacion_error
	puntos_cable_correcto = _data_runtime.puntos_cable_correcto
	puntos_nodo_perfecto = _data_runtime.puntos_nodo_perfecto
	puntos_bonus_por_segundo = _data_runtime.puntos_bonus_por_segundo
	penalizacion_segmentacion = _data_runtime.penalizacion_segmentacion
	penalizacion_test = _data_runtime.penalizacion_test
	intentos_test = maxi(1, _data_runtime.intentos_test)
	intentos_total = intentos_test
	velocidad_test = maxf(0.5, _data_runtime.velocidad_test)
	dispositivos_data = _data_runtime.dispositivos.duplicate(true)
	conexiones_requeridas = _data_runtime.conexiones_requeridas.duplicate(true)
	_data_runtime.fase = fase
	_data_runtime.dispositivos = dispositivos_data
	_data_runtime.conexiones_requeridas = conexiones_requeridas

func _cargar_nivel_predeterminado() -> void:
	var data := load(DEFAULT_NIVEL_PATH) as NivelTopologiaData
	if data:
		_aplicar_data(data)
		return
	fase = FASE_INTEGRADO
	tiempo_limite = 120.0
	intentos_test = 3
	intentos_total = 3
	velocidad_test = 2.0
	dispositivos_data = [
		{"id": "router_edge", "nombre": "ROUTER EDGE", "tipo": "router", "x": -4.0, "z": -2.0,
			"directivas": [
				{"id": "https", "etiqueta": "HTTPS habilitado (443)", "correcta": true, "estado": false},
				{"id": "ssh_root", "etiqueta": "SSH root deshabilitado", "correcta": true, "estado": true}
			]},
		{"id": "firewall", "nombre": "FIREWALL", "tipo": "firewall", "x": 0.0, "z": -2.5,
			"directivas": [
				{"id": "drop", "etiqueta": "Regla default DROP", "correcta": true, "estado": true},
				{"id": "icmp", "etiqueta": "ICMP desde WAN permitido", "correcta": false, "estado": false}
			]},
		{"id": "web", "nombre": "SERV. WEB", "tipo": "servidor", "x": 4.0, "z": -2.0,
			"directivas": [
				{"id": "patch", "etiqueta": "Parche CVE-2026-3142", "correcta": true, "estado": false}
			]},
		{"id": "db", "nombre": "SERV. DB", "tipo": "servidor", "x": 0.0, "z": 2.2,
			"directivas": [
				{"id": "cifrado", "etiqueta": "Cifrado en reposo", "correcta": true, "estado": true},
				{"id": "root", "etiqueta": "Conexiones root remotas", "correcta": false, "estado": true}
			]}
	]
	conexiones_requeridas = [
		{"origen": "router_edge", "destino": "firewall", "etiqueta": "EDGE→FW"},
		{"origen": "firewall", "destino": "web", "etiqueta": "FW→WEB"},
		{"origen": "firewall", "destino": "db", "etiqueta": "FW→DB"}
	]
	_sincronizar_data_runtime()

func _sincronizar_data_runtime() -> void:
	_data_runtime = NivelTopologiaData.new()
	_data_runtime.fase = fase
	_data_runtime.dispositivos = dispositivos_data.duplicate(true)
	_data_runtime.conexiones_requeridas = conexiones_requeridas.duplicate(true)

func _cargar_escena_nivel() -> void:
	if _data_runtime == null:
		_sincronizar_data_runtime()
	_cables.clear()
	_conexiones_logradas.clear()
	_dispositivos_runtime.clear()
	_topology.construir_dispositivos(dispositivos_data)

	for def in dispositivos_data:
		var id: String = str(def.get("id", ""))
		if id.is_empty():
			continue
		var perfecto := _es_nodo_perfecto(id)
		_dispositivos_runtime[id] = {
			"def": def,
			"hardened": perfecto,
			"hardened_inicial": perfecto,
			"perfecto_awarded": false
		}

	if fase == FASE_BASTIONADO:
		for req in conexiones_requeridas:
			var o: String = str(req.get("origen", ""))
			var d: String = str(req.get("destino", ""))
			var info := _info_para_requerimiento(req, o, d)
			var cable := _topology.crear_cable(str(info["origen"]), str(info["destino"]), COLOR_CABLE_OK, info)
			if cable:
				_cables.append({"origen": str(info["origen"]), "destino": str(info["destino"]), "node": cable, "correcto": true, "info": info})

	_seleccion_actual = ""
	_panel_device_actual = ""
	_hover_actual = ""
	if _panel_hardening:
		_panel_hardening.hide()
	estado_camara = EstadoCamara.MACRO
	_camara_system.detener_transiciones()
	_camara_system.configurar_vista_macro()
	_actualizar_estado_cables_visuales()
	_actualizar_progreso()
	_actualizar_texto_ayuda()

# --- INPUT ---

func _unhandled_input(event: InputEvent) -> void:
	if _es_atajo_camara(event, KEY_F):
		_toggle_freecam()
		get_viewport().set_input_as_handled()
		return
	if _es_atajo_camara(event, KEY_R):
		_restablecer_vista()
		get_viewport().set_input_as_handled()
		return

	if _camara_system and _camara_system.freecam_activa:
		if event.is_action_pressed("ui_cancel"):
			_camara_system.desactivar_freecam()
			_mostrar_feedback("FREECAM DESACTIVADA · VISTA ANTERIOR", Color(0.6, 0.9, 1.0))
			get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H:
		_toggle_ayuda()
		return

	if event is InputEventMouseButton and event.pressed and not _test_en_curso:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_camara_system.zoom_in()
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_camara_system.zoom_out()
			return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_PLUS or event.keycode == KEY_EQUAL or event.keycode == KEY_KP_ADD:
			_camara_system.zoom_in()
			return
		if event.keycode == KEY_MINUS or event.keycode == KEY_KP_SUBTRACT:
			_camara_system.zoom_out()
			return

	if not partida_activa or partida_terminada:
		return

	if event is InputEventMouseMotion and estado_camara == EstadoCamara.MACRO and not _test_en_curso:
		_procesar_movimiento(event)

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_procesar_clic(event.position)

	var es_escape_mouse: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed
	if es_escape_mouse and not _seleccion_actual.is_empty():
		_cancelar_seleccion()
		_mostrar_feedback("SELECCIÓN CANCELADA", Color(0.8, 0.9, 1.0))
		return

	var es_escape_tecla: bool = event.is_action_pressed("ui_cancel")
	if (es_escape_mouse or es_escape_tecla) and estado_camara == EstadoCamara.MICRO:
		_volver_macro()
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			_lanzar_test()
		elif event.keycode >= KEY_1 and event.keycode <= KEY_9:
			var ids: Array = _topology.get_device_ids()
			var idx: int = event.keycode - KEY_1
			if idx < ids.size():
				_tecla_dispositivo(str(ids[idx]))

func _procesar_movimiento(event: InputEventMouseMotion) -> void:
	if _camara:
		var plano := Plane(Vector3.UP, 0.15)
		var punto = plano.intersects_ray(
			_camara.project_ray_origin(event.position),
			_camara.project_ray_normal(event.position)
		)
		if punto != null:
			_mouse_world = punto

	var result := _raycast(event.position)
	var id := _buscar_dispositivo(result.get("collider")) if not result.is_empty() else ""
	if id != _hover_actual:
		if not _hover_actual.is_empty():
			_topology.marcar_hover(_hover_actual, false)
		_hover_actual = id
		if not id.is_empty():
			_topology.marcar_hover(id, true)
	_actualizar_linea_estado()

func _procesar_clic(screen_pos: Vector2) -> void:
	var result := _raycast(screen_pos)
	if result.is_empty():
		if not _seleccion_actual.is_empty():
			_cancelar_seleccion()
		return
	var device_id := _buscar_dispositivo(result.get("collider"))
	if not device_id.is_empty():
		_on_dispositivo_clic(device_id)

func _raycast(screen_pos: Vector2) -> Dictionary:
	if not _camara:
		return {}
	var origin := _camara.project_ray_origin(screen_pos)
	var normal := _camara.project_ray_normal(screen_pos)
	var end := origin + normal * 100.0
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	return space.intersect_ray(query)

func _buscar_dispositivo(obj: Object) -> String:
	var node := obj as Node
	while node:
		if node is Node3D and _dispositivos_runtime.has(str(node.name)):
			return str(node.name)
		node = node.get_parent()
	return ""

func _tecla_dispositivo(id: String) -> void:
	if _test_en_curso or not partida_activa:
		return
	if estado_camara == EstadoCamara.MICRO:
		_volver_macro()
		return
	if not _puede_cablear() and not _puede_bastionar():
		return
	if not _puede_cablear():
		_enfocar_dispositivo(id)
		return
	if _seleccion_actual == id:
		_cancelar_seleccion()
		if _puede_bastionar():
			_enfocar_dispositivo(id)
		else:
			_mostrar_feedback("FASE TOPOLOGÍA · NODOS YA BASELINEADOS", Color(0.7, 0.9, 1.0))
		return
	_seleccionar_origen(id)

func _on_dispositivo_clic(id: String) -> void:
	if _test_en_curso or not partida_activa:
		return
	if estado_camara == EstadoCamara.MICRO:
		_volver_macro()
		return
	if not _puede_cablear():
		_enfocar_dispositivo(id)
		return

	var ahora := Time.get_ticks_msec()
	var es_doble_clic: bool = id == _last_click_device and ahora - _last_click_time <= 450
	if es_doble_clic and _puede_bastionar():
		_last_click_device = ""
		_cancelar_seleccion()
		_enfocar_dispositivo(id)
		return
	if es_doble_clic and not _puede_bastionar():
		_last_click_device = ""
		_cancelar_seleccion()
		_mostrar_feedback("FASE TOPOLOGÍA · NODOS YA BASELINEADOS", Color(0.7, 0.9, 1.0))
		return
	_last_click_device = id
	_last_click_time = ahora

	if _seleccion_actual.is_empty():
		_seleccionar_origen(id)
	elif _seleccion_actual == id:
		_cancelar_seleccion()
	else:
		var a: String = _seleccion_actual
		_cancelar_seleccion()
		_intentar_conexion(a, id)

func _seleccionar_origen(id: String) -> void:
	_seleccion_actual = id
	_topology.destacar(id, true)
	_mouse_world = _topology.get_posicion(id) + Vector3(0, 0, 1.0)
	_topology.mostrar_preview(id, _mouse_world, COLOR_ACTIVO)
	_actualizar_linea_estado()
	_mostrar_feedback("ORIGEN %s · ELIGE DESTINO" % _nombre_dispositivo(id), COLOR_ACTIVO)

func _cancelar_seleccion() -> void:
	if not _seleccion_actual.is_empty():
		_topology.destacar(_seleccion_actual, false)
	_seleccion_actual = ""
	_topology.ocultar_preview()
	_actualizar_linea_estado()

func _actualizar_linea_estado() -> void:
	if not _lbl_estado:
		return
	if not _seleccion_actual.is_empty():
		_lbl_estado.text = "ORIGEN: %s · %s · CLIC DERECHO CANCELA" % [
			_nombre_dispositivo(_seleccion_actual),
			_texto_info_dispositivo(_seleccion_actual)
		]
	elif not _hover_actual.is_empty():
		_lbl_estado.text = _texto_info_dispositivo(_hover_actual)
	else:
		_lbl_estado.text = ""

func _texto_info_dispositivo(id: String) -> String:
	if not _dispositivos_runtime.has(id):
		return ""
	var def: Dictionary = _dispositivos_runtime[id]["def"]
	var partes: Array[String] = [_nombre_dispositivo(id)]
	var rol := str(def.get("rol", ""))
	if not rol.is_empty():
		partes.append("ROL %s" % rol)
	var enlaces: Array[String] = []
	for cable in _cables:
		if not bool(cable.get("correcto", false)):
			continue
		var o := str(cable.get("origen", ""))
		var d := str(cable.get("destino", ""))
		if o != id and d != id:
			continue
		var info: Dictionary = cable.get("info", {})
		var texto := str(info.get("etiqueta", ""))
		if texto.is_empty():
			texto = str(info.get("rol", ""))
		if texto.is_empty():
			texto = "%s↔%s" % [_nombre_corto(o), _nombre_corto(d)]
		if not enlaces.has(texto):
			enlaces.append(texto)
	if enlaces.is_empty():
		partes.append("SIN ENLACES")
	else:
		partes.append("ENLACES %s" % ", ".join(enlaces))
	return " · ".join(partes)

func _nombre_corto(id: String) -> String:
	var nombre := _nombre_dispositivo(id)
	var partes := nombre.split(" ", false)
	return str(partes[0]) if not partes.is_empty() else id

# --- TOPOLOGÍA: CABLES ---

func _intentar_conexion(a: String, b: String) -> void:
	if not _puede_cablear():
		_mostrar_feedback("FASE BASTIONADO · TOPOLOGÍA YA MONTADA", Color(0.8, 0.9, 1.0))
		return
	if _topology.hay_cable(a, b):
		_mostrar_feedback("YA HAY CABLE ENTRE AMBOS NODOS", Color(0.95, 0.9, 0.4))
		return

	var req := _data_runtime.conexion_para(a, b) if _data_runtime else {}
	if req.is_empty():
		var inversa := _data_runtime.conexion_inversa_dirigida(a, b) if _data_runtime else {}
		var cable_error := _topology.crear_cable(a, b, COLOR_CABLE_ERROR, {}, false)
		puntos_actuales = maxi(0, puntos_actuales - penalizacion_segmentacion)
		if not inversa.is_empty():
			_mostrar_feedback("SENTIDO INCORRECTO · %s → %s · -%d PTS" % [
				_nombre_dispositivo(str(inversa.get("origen", ""))),
				_nombre_dispositivo(str(inversa.get("destino", ""))),
				penalizacion_segmentacion
			], COLOR_FAIL)
		else:
			_mostrar_feedback("ERROR DE SEGMENTACIÓN · %s ↔ %s · -%d PTS" % [
				_nombre_dispositivo(a), _nombre_dispositivo(b), penalizacion_segmentacion
			], COLOR_FAIL)
		_emitir_puntos()
		if cable_error:
			get_tree().create_timer(0.9).timeout.connect(func():
				if is_instance_valid(cable_error):
					cable_error.queue_free()
			)
		_actualizar_hud()
		return

	var info := _info_para_requerimiento(req, a, b)
	var complete := not _requiere_hardening() or (
		_es_nodo_perfecto(str(info["origen"])) and _es_nodo_perfecto(str(info["destino"]))
	)
	var color := COLOR_CABLE_OK if complete else COLOR_CABLE_PENDIENTE
	var cable := _topology.crear_cable(str(info["origen"]), str(info["destino"]), color, info)
	if cable:
		_cables.append({
			"origen": str(info["origen"]),
			"destino": str(info["destino"]),
			"node": cable,
			"correcto": true,
			"info": info
		})
	var par := _clave_par(a, b)
	if not _conexiones_logradas.has(par):
		_conexiones_logradas[par] = info
		puntos_actuales += puntos_cable_correcto
		_mostrar_feedback("ENLACE %s · %s ↔ %s · +%d PTS" % [
			str(info.get("etiqueta", "CORRECTO")),
			_nombre_dispositivo(a), _nombre_dispositivo(b), puntos_cable_correcto
		], COLOR_OK)
		_emitir_puntos()
	else:
		_mostrar_feedback("ENLACE YA REGISTRADO · %s" % str(info.get("etiqueta", "CORRECTO")), COLOR_OK)
	_actualizar_estado_cables_visuales()
	_actualizar_progreso()
	_actualizar_hud()

func _es_conexion_requerida(a: String, b: String) -> bool:
	return not (_data_runtime.conexion_para(a, b) if _data_runtime else {}).is_empty()

func _clave_par(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]

func _info_para_requerimiento(req: Dictionary, a: String, b: String) -> Dictionary:
	var origen := str(req.get("origen", a))
	var destino := str(req.get("destino", b))
	var rol := str(req.get("rol", ""))
	var etiqueta := str(req.get("etiqueta", ""))
	if etiqueta.is_empty():
		etiqueta = rol
	if etiqueta.is_empty():
		etiqueta = "%s→%s" % [_nombre_corto(origen), _nombre_corto(destino)]
	return {
		"origen": origen,
		"destino": destino,
		"etiqueta": etiqueta,
		"rol": rol,
		"flujo": str(req.get("flujo", "")),
		"bidireccional": bool(req.get("bidireccional", true))
	}

func _estado_conexion(req: Dictionary) -> Dictionary:
	var o := str(req.get("origen", ""))
	var d := str(req.get("destino", ""))
	var cable_ok := _topology.hay_cable(o, d)
	var info := _topology.obtener_info_cable(o, d)
	var direccion_ok := true
	if not bool(req.get("bidireccional", true)) and not info.is_empty():
		direccion_ok = str(info.get("origen", "")) == o and str(info.get("destino", "")) == d
	var hardening_ok := _es_nodo_perfecto(o) and _es_nodo_perfecto(d)
	var Completa := cable_ok and direccion_ok and (not _requiere_hardening() or hardening_ok)
	var motivo := ""
	if not cable_ok:
		motivo = "CABLE"
	elif not direccion_ok:
		motivo = "SENTIDO"
	elif _requiere_hardening() and not hardening_ok:
		motivo = "HARDENING"
	return {
		"origen": o,
		"destino": d,
		"etiqueta": str(req.get("etiqueta", _data_runtime.etiqueta_conexion(req) if _data_runtime else "")),
		"rol": str(req.get("rol", "")),
		"cable_ok": cable_ok,
		"direccion_ok": direccion_ok,
		"hardening_ok": hardening_ok,
		"completa": Completa,
		"motivo": motivo
	}

func _actualizar_estado_cables_visuales() -> void:
	for cable in _cables:
		if not bool(cable.get("correcto", false)):
			continue
		var o := str(cable.get("origen", ""))
		var d := str(cable.get("destino", ""))
		var req := _data_runtime.conexion_para(o, d) if _data_runtime else {}
		if req.is_empty():
			continue
		_topology.actualizar_estado_cable(o, d, bool(_estado_conexion(req)["completa"]))

func _actualizar_progreso() -> void:
	if not _lbl_progreso:
		return
	var completas := 0
	for req in conexiones_requeridas:
		if bool(_estado_conexion(req)["completa"]):
			completas += 1
	var texto := "ENLACES %d/%d" % [completas, conexiones_requeridas.size()]
	if _requiere_hardening():
		var perfectos := 0
		for id in _dispositivos_runtime:
			if _es_nodo_perfecto(id):
				perfectos += 1
		texto += " · NODOS %d/%d" % [perfectos, _dispositivos_runtime.size()]
	else:
		texto += " · BASELINE OK"
	_lbl_progreso.text = texto

# --- BASTIONADO ---

func _enfocar_dispositivo(id: String) -> void:
	if not _puede_bastionar():
		_mostrar_feedback("FASE TOPOLOGÍA · NODOS YA BASELINEADOS", Color(0.7, 0.9, 1.0))
		return
	if _test_en_curso or not partida_activa:
		return
	estado_camara = EstadoCamara.MICRO
	_panel_device_actual = id
	_cancelar_seleccion()
	var focus := _topology.get_focus_marker(id)
	if _camara_system:
		_camara_system.enfocar_objetivo(focus)
	_abrir_panel(id)

func _volver_macro() -> void:
	estado_camara = EstadoCamara.MACRO
	_panel_device_actual = ""
	_camara_system.detener_transiciones()
	_camara_system.volver_a_macro()
	if _panel_hardening:
		_panel_hardening.hide()

func _abrir_panel(id: String) -> void:
	if not _dispositivos_runtime.has(id):
		return
	if _lbl_device_name:
		_lbl_device_name.text = "◈ %s" % _nombre_dispositivo(id)
	for child in _vbox_directivas.get_children():
		child.queue_free()
	var def: Dictionary = _dispositivos_runtime[id]["def"]
	for dir in def.get("directivas", []):
		var cb := CheckButton.new()
		cb.text = str(dir.get("etiqueta", "Directiva"))
		cb.button_pressed = bool(dir.get("estado", false))
		cb.add_theme_font_override("font", load(FONT_ORBITRON))
		cb.add_theme_font_size_override("font_size", 15)
		cb.toggled.connect(func(pressed: bool, did: String = str(dir.get("id", ""))):
			_on_directiva_toggled(id, did, pressed)
		)
		_vbox_directivas.add_child(cb)
	_actualizar_panel_hint(id)
	_panel_hardening.show()

func _on_directiva_toggled(device_id: String, directiva_id: String, pressed: bool) -> void:
	if not _dispositivos_runtime.has(device_id):
		return
	var def: Dictionary = _dispositivos_runtime[device_id]["def"]
	for dir in def.get("directivas", []):
		if str(dir.get("id", "")) == directiva_id:
			dir["estado"] = pressed
	var perfecto := _es_nodo_perfecto(device_id)
	_dispositivos_runtime[device_id]["hardened"] = perfecto
	_actualizar_panel_hint(device_id)
	if perfecto and not _dispositivos_runtime[device_id]["perfecto_awarded"] and not _dispositivos_runtime[device_id]["hardened_inicial"]:
		_dispositivos_runtime[device_id]["perfecto_awarded"] = true
		puntos_actuales += puntos_nodo_perfecto
		_mostrar_feedback("BASTIONADO PERFECTO · %s · +%d PTS" % [_nombre_dispositivo(device_id), puntos_nodo_perfecto], COLOR_OK)
		_emitir_puntos()
	_actualizar_estado_cables_visuales()
	_actualizar_progreso()
	_actualizar_hud()

func _actualizar_panel_hint(id: String) -> void:
	if not _lbl_device_hint:
		return
	var perfecto := _es_nodo_perfecto(id)
	_lbl_device_hint.text = "ESTADO: BASTIONADO OK" if perfecto else "ESTADO: INCOMPLETO"
	_lbl_device_hint.add_theme_color_override("font_color", COLOR_OK if perfecto else Color(1.0, 0.8, 0.2))

func _es_nodo_perfecto(id: String) -> bool:
	if not _dispositivos_runtime.has(id):
		return false
	for dir in _dispositivos_runtime[id]["def"].get("directivas", []):
		if bool(dir.get("estado", false)) != bool(dir.get("correcta", false)):
			return false
	return true

func _nombre_dispositivo(id: String) -> String:
	if _dispositivos_runtime.has(id):
		return str(_dispositivos_runtime[id]["def"].get("nombre", id))
	return id

func _puede_cablear() -> bool:
	return fase != FASE_BASTIONADO

func _puede_bastionar() -> bool:
	return fase != FASE_TOPOLOGIA

func _requiere_hardening() -> bool:
	return fase != FASE_TOPOLOGIA

# --- AUDITORÍA / TEST ---

func _lanzar_test() -> void:
	if not partida_activa or partida_terminada or _test_en_curso:
		return

	var fallos: Array[Dictionary] = []
	for req in conexiones_requeridas:
		var estado := _estado_conexion(req)
		if not bool(estado["completa"]):
			fallos.append(estado)

	_test_en_curso = true
	if _btn_test:
		_btn_test.disabled = true
	_traffic.limpiar()
	_cancelar_seleccion()
	_topology.limpiar_hover()

	if fallos.is_empty():
		if conexiones_requeridas.is_empty():
			_test_en_curso = false
			_completar(true)
			return
		_pendientes_ok = conexiones_requeridas.size()
		for req in conexiones_requeridas:
			var a: Vector3 = _topology.get_posicion(str(req.get("origen", "")))
			var b: Vector3 = _topology.get_posicion(str(req.get("destino", "")))
			var dur: float = a.distance_to(b) / velocidad_test
			var etiqueta := str(req.get("etiqueta", "TEST OK"))
			if _data_runtime and not str(req.get("rol", "")).is_empty():
				etiqueta = "%s · %s" % [str(req.get("rol", "")), etiqueta]
			_traffic.crear_paquete(a, b, true, etiqueta, dur)
		_mostrar_feedback("AUDITANDO TOPOLOGÍA...", Color(0.6, 0.85, 1.0))
	else:
		_pendientes_fail = fallos.size()
		for f in fallos:
			var a: Vector3 = _topology.get_posicion(str(f["origen"]))
			var b: Vector3 = _topology.get_posicion(str(f["destino"]))
			var dur: float = a.distance_to(b) / velocidad_test
			var motivo := str(f.get("motivo", "CABLE"))
			_traffic.crear_paquete(a, b, false, "FALLO %s" % motivo, dur)
		_mostrar_feedback("TEST FALLA · CORRIGE Y REINTENTA", COLOR_FAIL)

func _on_paquete_resuelto(ok: bool) -> void:
	if partida_terminada or not partida_activa:
		return
	if ok:
		_pendientes_ok = maxi(0, _pendientes_ok - 1)
		if _pendientes_ok <= 0 and _test_en_curso:
			_test_en_curso = false
			_completar(true)
	else:
		_pendientes_fail = maxi(0, _pendientes_fail - 1)
		if _pendientes_fail <= 0 and _test_en_curso:
			_test_en_curso = false
			_aplicar_fallo_test()

func _aplicar_fallo_test() -> void:
	intentos_test = maxi(0, intentos_test - 1)
	puntos_actuales = maxi(0, puntos_actuales - penalizacion_test)
	_actualizar_hud()
	_emitir_puntos()
	if _btn_test and partida_activa and not partida_terminada:
		_btn_test.disabled = false
	_mostrar_feedback("TEST FALLIDO · -%d PTS · AUDITORÍAS %d/%d" % [penalizacion_test, intentos_test, intentos_total], COLOR_FAIL)
	if intentos_test <= 0:
		_completar(false, "SIN AUDITORÍAS RESTANTES")

# --- CIERRE ---

func _on_tiempo_agotado() -> void:
	if partida_terminada:
		return
	_completar(false, "TIEMPO AGOTADO")

func _completar(ganado: bool, motivo: String = "") -> void:
	if partida_terminada:
		return
	partida_terminada = true
	partida_activa = false
	_test_en_curso = false
	var tiempo_restante_al_fin: float = _game_timer.time_left if _game_timer else _tiempo_restante
	if _game_timer:
		_game_timer.stop()
	if _btn_test:
		_btn_test.disabled = true
	_traffic.limpiar()
	_topology.ocultar_preview()
	_topology.limpiar_hover()

	if ganado:
		var bono: int = int(ceil(maxf(0.0, tiempo_restante_al_fin))) * puntos_bonus_por_segundo
		puntos_actuales += bono
		_mostrar_feedback("AUDITORÍA SUPERADA · +%d PTS BONO" % bono, COLOR_OK)
	else:
		_mostrar_feedback(motivo if not motivo.is_empty() else "AUDITORÍA FALLIDA", COLOR_FAIL)

	_actualizar_hud()
	_emitir_puntos()
	if not _controlado_por_frame:
		_mostrar_resultado_local(ganado)
	minijuego_completado.emit(puntos_actuales)

func _mostrar_resultado_local(ganado: bool) -> void:
	if _controlado_por_frame or not _lbl_resultado:
		return
	_lbl_resultado.text = ("AUDITORÍA SUPERADA" if ganado else "AUDITORÍA FALLIDA") + "\nPUNTOS FINALES: %d" % puntos_actuales
	_lbl_resultado.add_theme_color_override("font_color", COLOR_OK if ganado else COLOR_FAIL)
	_modal_resultado.show()

func _on_reintentar_pressed() -> void:
	_modal_resultado.hide()
	if not _controlado_por_frame:
		get_tree().reload_current_scene()

func _emitir_puntos() -> void:
	if has_node("/root/EventBus"):
		var bus := get_node("/root/EventBus")
		if bus.has_signal("puntos_actualizados"):
			bus.puntos_actualizados.emit(puntos_actuales)

# --- HUD ---

func _mostrar_feedback(texto: String, color: Color) -> void:
	if not _lbl_feedback:
		return
	_lbl_feedback.text = texto
	_lbl_feedback.add_theme_color_override("font_color", color)
	_lbl_feedback.modulate.a = 1.0
	if _feedback_tween:
		_feedback_tween.kill()
	_feedback_tween = create_tween()
	_feedback_tween.tween_interval(1.5)
	_feedback_tween.tween_property(_lbl_feedback, "modulate:a", 0.0, 0.4)

func _actualizar_hud() -> void:
	if _lbl_puntos:
		_lbl_puntos.text = "PTS: %d" % puntos_actuales
	if _lbl_tiempo:
		var t: float = _game_timer.time_left if partida_activa and _game_timer else _tiempo_restante
		_lbl_tiempo.text = "⏱ %02d" % int(ceil(maxf(0.0, t)))
	if _lbl_fase:
		_lbl_fase.text = _texto_fase()
	if _lbl_intentos:
		_lbl_intentos.text = "AUDITORÍAS: %d/%d" % [intentos_test, intentos_total]
	_actualizar_progreso()

func _configurar_camara_ui() -> void:
	if _btn_zoom_in:
		_btn_zoom_in.pressed.connect(func(): _camara_system.zoom_in())
	if _btn_zoom_out:
		_btn_zoom_out.pressed.connect(func(): _camara_system.zoom_out())
	if _btn_freecam:
		_btn_freecam.pressed.connect(_toggle_freecam)
	if _btn_vista_default:
		_btn_vista_default.pressed.connect(_restablecer_vista)
	if _camara_system and _camara_system.has_signal("freecam_cambiada"):
		_camara_system.freecam_cambiada.connect(_on_freecam_cambiada)

func _es_atajo_camara(event: InputEvent, keycode: int) -> bool:
	return event is InputEventKey and event.pressed and not event.echo \
		and event.ctrl_pressed and event.shift_pressed and event.keycode == keycode

func _toggle_freecam() -> void:
	if not _camara_system:
		return
	if _camara_system.freecam_activa:
		_camara_system.desactivar_freecam()
		_mostrar_feedback("FREECAM DESACTIVADA · VISTA ANTERIOR", Color(0.6, 0.9, 1.0))
		return
	estado_camara = EstadoCamara.MACRO
	_panel_device_actual = ""
	if _panel_hardening:
		_panel_hardening.hide()
	_cancelar_seleccion()
	if _topology:
		_topology.limpiar_hover()
	_camara_system.activar_freecam()
	_mostrar_feedback("FREECAM · WASD MOVER · SHIFT RÁPIDO · Ctrl+Shift+F SALIR", COLOR_ACTIVO)

func _restablecer_vista() -> void:
	if not _camara_system:
		return
	estado_camara = EstadoCamara.MACRO
	_panel_device_actual = ""
	if _panel_hardening:
		_panel_hardening.hide()
	_cancelar_seleccion()
	if _topology:
		_topology.limpiar_hover()
	_camara_system.restablecer_vista_default()
	_mostrar_feedback("VISTA POR DEFECTO RESTAURADA", Color(0.6, 0.9, 1.0))

func _on_freecam_cambiada(activa: bool) -> void:
	if _btn_freecam:
		_btn_freecam.text = "SALIR FREECAM (Ctrl+Shift+F)" if activa else "FREECAM (Ctrl+Shift+F)"

func _configurar_ayuda() -> void:
	if _btn_toggle_ayuda:
		_btn_toggle_ayuda.pressed.connect(_toggle_ayuda)
	_actualizar_texto_ayuda()
	_aplicar_estado_ayuda()

func _toggle_ayuda() -> void:
	_ayuda_minimizada = not _ayuda_minimizada
	_aplicar_estado_ayuda()

func _aplicar_estado_ayuda() -> void:
	if _panel_ayuda == null:
		return
	if _rich_ayuda:
		_rich_ayuda.visible = not _ayuda_minimizada
	if _btn_toggle_ayuda:
		_btn_toggle_ayuda.text = "+ MOSTRAR AYUDA (H)" if _ayuda_minimizada else "− OCULTAR AYUDA (H)"
	_panel_ayuda.offset_top = -48.0 if _ayuda_minimizada else -286.0
	_panel_ayuda.offset_bottom = 0.0

func _actualizar_texto_ayuda() -> void:
	if _rich_ayuda == null:
		return
	var titulo: String = "NIVEL ACTUAL"
	var id_nivel: String = ""
	var incorrectas: int = 0
	if _data_runtime:
		titulo = str(_data_runtime.titulo_ui)
		id_nivel = str(_data_runtime.id_nivel)
	for def in dispositivos_data:
		for directiva in def.get("directivas", []):
			if bool(directiva.get("estado", false)) != bool(directiva.get("correcta", false)):
				incorrectas += 1
	var consejo: String = str(AYUDA_NIVELES.get(id_nivel, "Conecta primero el backbone y después las ramas finales; abre el panel de directivas en niveles integrados."))
	var fase_ayuda: String = ""
	match fase:
		FASE_TOPOLOGIA:
			fase_ayuda = "Solo enlaces; este nivel ya llega con el baseline correcto."
		FASE_BASTIONADO:
			fase_ayuda = "Enlaces listos; abre cada nodo y corrige sus directivas."
		_:
			fase_ayuda = "Cablea y bastiona; TEST exige ambas cosas."
	_rich_ayuda.text = "[b]%s[/b]\n" % titulo + \
		"[color=#9fd8ff]%s[/color]\n\n" % consejo + \
		"[b]OBJETIVO[/b] · %d enlaces · %d directivas por corregir.\n" % [conexiones_requeridas.size(), incorrectas] + \
		"[b]FASE[/b] · %s\n\n" % fase_ayuda + \
		"[b]CÓMO CONECTAR[/b]\n" + \
		"1. Clic izquierdo en el origen; aparece la línea guía.\n" + \
		"2. Clic izquierdo en el destino para cerrar el cable.\n" + \
		"3. Clic derecho o ESC cancela. Doble clic abre directivas si el nivel lo permite.\n" + \
		"4. [color=#5cf0a0]Verde[/color]=completo · [color=#f2a83d]Ámbar[/color]=falta bastionado · Rojo=error.\n" + \
		"5. ENTER o LANZAR TEST audita. H minimiza o muestra esta ayuda.\n\n" + \
		"[b]CÁMARA[/b]\n" + \
		"Rueda del ratón o +/-: zoom in/out.\n" + \
		"Clic central (rueda) y arrastrar: desplazar la vista (pan).\n" + \
		"Ctrl+Shift+F: activar/salir de FREECAM (WASD mover, E/Space subir, Q/Ctrl bajar, Shift rápido, ratón mirar; ESC sale).\n" + \
		"Ctrl+Shift+R: volver a la vista por defecto."

func _texto_fase() -> String:
	match fase:
		FASE_TOPOLOGIA:
			return "FASE · TOPOLOGÍA DE RED"
		FASE_BASTIONADO:
			return "FASE · BASTIONADO DE NODOS"
		_:
			return "FASE · INTEGRADO (RED + BASTIONADO)"
