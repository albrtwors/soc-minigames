# res://scripts/minigames/soc_td_3d/soc_td_main.gd
extends Node3D

signal minijuego_completado(puntos: int)

const DEFAULT_NIVEL_PATH := "res://scripts/data/soc_td_levels/nivel_1.tres"

@export var defensa_scenes: Dictionary = {}
@export var amenaza_scenes: Dictionary = {}
@export var projectile_scene: PackedScene
@export var token_scene: PackedScene

const COSTOS_DEFECTO := {
	"server_pdu": 40,
	"firewall": 75,
	"wall_ids": 60,
	"antivirus": 100,
	"honeypot": 75,
	"ips": 125,
}

const BACKUP_SERVER_SCENE: PackedScene = preload("res://scenes/minigames/soc_td_3d/defenses/backup_server_3d.tscn")
const HOVER_DELAY_DEFENSA: float = 0.55

const DESCRIPCIONES_DEFENSA := {
	"server_pdu": "Genera tokens de Uptime para financiar defensas.",
	"firewall": "Dispara a las amenazas de su carril antes de que crucen el perímetro.",
	"wall_ids": "Bloquea atacantes y revela amenazas sigilosas.",
	"antivirus": "Ralentiza y pone en cuarentena a las amenazas.",
	"honeypot": "Atrae atacantes y detona dañando un área.",
	"ips": "Elimina de golpe todas las amenazas de su carril.",
}

@onready var grid_board: GridBoard3D = $GridBoard3D
@onready var defense_container: Node3D = $DefenseContainer
@onready var threat_container: Node3D = $ThreatContainer
@onready var projectile_container: Node3D = $ProjectileContainer
@onready var backup_container: Node3D = $BackupContainer
@onready var spawner: ThreatSpawner = $SpawnerManager
@onready var hud: HudSocTd = $CanvasHUD
@onready var camara: Camera3D = $Camera3D

var presupuesto: int = 200
var puntos_actuales: int = 0
var partida_activa: bool = false
var _controlado_por_frame: bool = false
var _tiempo_restante: float = 120.0

var _costos: Dictionary = {}

# MULTIPLICADOR DE VELOCIDAD INCREMENTADO
# Pasa de 0.035 a 0.5 para que los enemigos tengan un desplazamiento claro y fluido
var _velocidad_base: float = 0.5
var _velocidad_global: float = 1.0
var _defensa_seleccionada: String = ""

var _ocupadas: Dictionary = {}
var _amenazas: Array[BaseThreat3D] = []
var _defensas_por_carril: Array = [[], [], [], [], []]
var _backup_usado: Array[int] = [0, 0, 0, 0, 0]
var _backup_servidores: Array = [[], [], [], [], []]
var _max_backup_por_carril: int = 2

var _hover_timer: Timer
var _hover_defensa: BaseDefense3D = null
var _valor_token_nivel: int = 25
var _penalizacion_token_caducado: int = 5

var X_INICIAL: float = GridBoard3D.X_INICIAL


func _ready() -> void:
	if spawner:
		spawner.amenaza_solicitada.connect(_on_amenaza_solicitada)
	if hud:
		hud.defensa_seleccionada.connect(_on_defensa_seleccionada)
		hud.velocidad_cambiada.connect(_on_velocidad_cambiada)

	_hover_timer = Timer.new()
	_hover_timer.name = "HoverDefensaTimer"
	_hover_timer.one_shot = true
	_hover_timer.wait_time = HOVER_DELAY_DEFENSA
	_hover_timer.timeout.connect(_mostrar_tooltip_defensa)
	add_child(_hover_timer)

	get_tree().create_timer(0.2).timeout.connect(func():
		if _controlado_por_frame:
			return
		var data := load(DEFAULT_NIVEL_PATH)
		if data is NivelSocTdData:
			inicializar_minijuego(data)
		else:
			inicializar_minijuego(null)

		# Permite probar el minijuego con F6: registra el nivel y este nodo
		# como fuente de estado para el Mentor SOC.
		var asistente := get_node_or_null("/root/AssistantContext")
		if asistente and asistente.has_method("registrar"):
			asistente.registrar("soc_td_3d", 0, DEFAULT_NIVEL_PATH, data, self)
	)


func _on_defensa_seleccionada(id: String) -> void:
	_defensa_seleccionada = id


# --- LOG DE SISTEMA (SYS.LOG) ---
# Convenio de tipos: amenaza | defensa | ataque | muerte | sistema | puntos | info

func _log(tipo: String, mensaje: String) -> void:
	if hud and hud.has_method("loguear"):
		hud.loguear(tipo, mensaje)


func _nombre_amenaza(id: String) -> String:
	match id:
		"script_kdd": return "SCRIPT-KIDDIE"
		"ddos_swarm": return "DDoS.SWARM"
		"ransomware": return "RANSOMWARE"
		"apt": return "APT.INFILTR"
		_: return id.to_upper()


func _nombre_defensa(id: String) -> String:
	match id:
		"server_pdu": return "SERVER.PDU"
		"firewall": return "FIREWALL"
		"wall_ids": return "IDS.WALL"
		"antivirus": return "ANTIVIRUS"
		"honeypot": return "HONEYPOT"
		"ips": return "IPS.DROPALL"
		_: return id.to_upper()


func _on_velocidad_cambiada(n: int) -> void:
	_velocidad_global = float(n)
	Engine.time_scale = _velocidad_global
	_log("sistema", "VELOCIDAD DE SIMULACION: %dx" % n)


func inicializar_minijuego(data_nivel: Resource) -> void:
	_controlado_por_frame = true
	_limpiar_partida()
	_preparar_linea_respaldo()

	_costos = COSTOS_DEFECTO.duplicate()
	var nivel_td: NivelSocTdData = null
	if data_nivel is NivelSocTdData:
		nivel_td = data_nivel as NivelSocTdData
		presupuesto = nivel_td.presupuesto_inicial
		_tiempo_restante = nivel_td.duracion_partida
		_velocidad_base = maxf(0.3, nivel_td.velocidad_base)
		_valor_token_nivel = nivel_td.valor_token_uptime
		_penalizacion_token_caducado = nivel_td.penalizacion_token_caducado
		for k in nivel_td.costos_defensas:
			if int(k) != 0:
				_costos[str(k)] = int(nivel_td.costos_defensas[k])
	else:
		presupuesto = 200
		_tiempo_restante = 120.0
		_velocidad_base = 0.5

	if spawner:
		if nivel_td:
			var t_spawn: float = maxf(1.5, nivel_td.tiempo_entre_amenazas)
			spawner.iniciar(nivel_td.pool_amenazas, t_spawn)
		else:
			var pool_defecto: Array[Dictionary] = [
				{"id": "script_kdd", "peso": 2.0},
				{"id": "phishing", "peso": 1.0}
			]
			spawner.iniciar(pool_defecto, 2.5) # Oleadas más seguidas para igualar la velocidad

	if hud:
		hud.construir_cartas(_costos)
		hud.set_presupuesto(presupuesto)
		hud.set_velocidad(int(_velocidad_global))
		if hud.has_method("iniciar_logs"):
			hud.call("iniciar_logs", _tiempo_restante)

	partida_activa = true
	_log("sistema", "RED ASEGURADA. PREPARADOS PARA DEFENDER [%d CREDITOS | %ds]" % [
		presupuesto, int(_tiempo_restante)])


func detener_partida() -> void:
	partida_activa = false
	_ocultar_tooltip_defensa()
	if spawner:
		spawner.detener()
	Engine.time_scale = 1.0


## Snapshot que consume el Mentor SOC para saber exactamente qué está pasando
## en la partida y dar una pista del siguiente paso.
func get_assistant_state() -> Dictionary:
	var defensas: Array[Dictionary] = []
	for lane in range(_defensas_por_carril.size()):
		for defensa in _defensas_por_carril[lane]:
			if not is_instance_valid(defensa):
				continue
			defensas.append({
				"tipo": str(defensa.id_defensa),
				"carril": int(defensa.lane) + 1,
				"columna": int(defensa.col) + 1,
				"hp": int(defensa.hp),
			})

	var amenazas: Array[Dictionary] = []
	for amenaza in _amenazas:
		if not is_instance_valid(amenaza):
			continue
		amenazas.append({
			"tipo": str(amenaza.id_amenaza),
			"carril": int(amenaza.lane) + 1,
			"hp": int(amenaza.hp),
			"posicion_x": snappedf(amenaza.position.x, 0.1),
		})

	return {
		"minijuego": "soc_td_3d",
		"partida_activa": partida_activa,
		"tiempo_restante_segundos": int(maxf(0.0, ceil(_tiempo_restante))),
		"presupuesto": presupuesto,
		"puntos": puntos_actuales,
		"defensa_seleccionada": _defensa_seleccionada,
		"defensas_colocadas": defensas,
		"amenazas_activas": amenazas,
		"tokens_uptime_en_tablero": get_tree().get_nodes_in_group("uptime_tokens").size(),
		"backup_usado_por_carril": _backup_usado,
		"backup_max_por_carril": _max_backup_por_carril,
		"velocidad_simulacion": _velocidad_global,
	}


func _unhandled_input(event: InputEvent) -> void:
	if not partida_activa:
		return

	if event is InputEventMouseMotion:
		_actualizar_preview(event.position)
		_actualizar_hover_defensa(event.position)
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_ocultar_tooltip_defensa()
		_procesar_clic(event.position)
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_ocultar_tooltip_defensa()
		_defensa_seleccionada = ""
		grid_board.ocultar_preview()


func _actualizar_preview(screen_pos: Vector2) -> void:
	var celda := _celda_en_pantalla(screen_pos)
	if not celda.get("valida", false):
		grid_board.ocultar_preview()
		return
	var key := "%d,%d" % [celda.col, celda.lane]
	var colocable: bool = _defensa_seleccionada != "" and not _ocupadas.has(key) \
		and _costos.get(_defensa_seleccionada, 0) <= presupuesto
	grid_board.colocar_preview(celda.world_pos, colocable)


func _procesar_clic(screen_pos: Vector2) -> void:
	var token := _raycast_token(screen_pos)
	if token:
		token.recoger()
		return

	var celda := _celda_en_pantalla(screen_pos)
	if not celda.get("valida", false):
		return
	if _defensa_seleccionada.is_empty():
		return

	var key := "%d,%d" % [celda.col, celda.lane]
	if _ocupadas.has(key):
		return
	var costo: int = _costos.get(_defensa_seleccionada, 0)
	if costo > presupuesto:
		return

	_colocar_defensa(_defensa_seleccionada, celda.col, celda.lane, key)


func _celda_en_pantalla(screen_pos: Vector2) -> Dictionary:
	return grid_board.celda_desde_pantalla(camara, screen_pos)


func _actualizar_hover_defensa(screen_pos: Vector2) -> void:
	var defensa := _defensa_en_pantalla(screen_pos)
	if defensa == _hover_defensa:
		if defensa and hud:
			hud.mover_tooltip(screen_pos)
		return

	if _hover_timer:
		_hover_timer.stop()
	_hover_defensa = defensa
	if hud:
		hud.ocultar_tooltip()
	if defensa and _hover_timer:
		_hover_timer.start(HOVER_DELAY_DEFENSA)


func _defensa_en_pantalla(screen_pos: Vector2) -> BaseDefense3D:
	if not camara:
		return null
	var origin := camara.project_ray_origin(screen_pos)
	var normal := camara.project_ray_normal(screen_pos)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + normal * 100.0)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.collision_mask = 1
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		return null

	var collider = result.get("collider")
	if collider is BaseDefense3D:
		return collider as BaseDefense3D
	var nodo := collider as Node
	while nodo:
		if nodo is BaseDefense3D:
			return nodo as BaseDefense3D
		nodo = nodo.get_parent()
	return null


func _mostrar_tooltip_defensa() -> void:
	if not is_instance_valid(_hover_defensa) or not hud:
		return
	var id := str(_hover_defensa.id_defensa)
	var descripcion := str(_hover_defensa.descripcion)
	if descripcion.strip_edges().is_empty():
		descripcion = str(DESCRIPCIONES_DEFENSA.get(id, "Defensa de la red."))
	hud.mostrar_tooltip(_nombre_defensa(id), descripcion, get_viewport().get_mouse_position())


func _ocultar_tooltip_defensa() -> void:
	if _hover_timer:
		_hover_timer.stop()
	_hover_defensa = null
	if hud:
		hud.ocultar_tooltip()


func _raycast_token(screen_pos: Vector2) -> UptimeToken:
	if not camara:
		return null
	var origin := camara.project_ray_origin(screen_pos)
	var normal := camara.project_ray_normal(screen_pos)
	var end := origin + normal * 100.0
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.collide_with_bodies = false
	query.collide_with_areas = true
	query.collision_mask = 4
	var result := space.intersect_ray(query)
	if result.is_empty():
		return null
	var collider = result.get("collider")
	if collider is UptimeToken:
		return collider as UptimeToken
	return null


func _colocar_defensa(id: String, col: int, lane: int, key: String) -> void:
	if not defensa_scenes.has(id):
		return
	var escena: PackedScene = defensa_scenes[id]
	var defensa: BaseDefense3D = escena.instantiate() as BaseDefense3D
	defense_container.add_child(defensa)

	defensa.position = grid_board.posicion_celda(col, lane)
	defensa.lane = lane
	defensa.col = col
	defensa.costo = _costos.get(id, 0)

	_ocupadas[key] = defensa
	_defensas_por_carril[lane].append(defensa)
	presupuesto -= defensa.costo
	if hud:
		hud.set_presupuesto(presupuesto)

	_conectar_defensa(id, defensa, lane)

	# Reproduce la animación de despliegue del modelo 3D si la tiene.
	if defensa.has_method("reproducir_animacion"):
		defensa.reproducir_animacion("build")

	if id == "ips" and defensa.has_method("activar"):
		defensa.call("activar")

	_actualizar_sensores_carril(lane)

	_defensa_seleccionada = ""
	grid_board.ocultar_preview()
	_log("defensa", "%s ONLINE en columna %d / carril %d (%d$)" % [
		_nombre_defensa(id), col, lane + 1, defensa.costo])


func _conectar_defensa(id: String, defensa: BaseDefense3D, lane: int) -> void:
	if defensa.has_signal("token_generado"):
		defensa.token_generado.connect(func(pos: Vector3): _spawnear_token(pos))

	if defensa.has_signal("disparo_solicitado"):
		if id == "antivirus":
			defensa.disparo_solicitado.connect(
				func(pos: Vector3, dir: Vector3, dano: float):
					_spawnear_proyectil(pos, dir, dano, 0.35, 3.0)
			)
		else:
			defensa.disparo_solicitado.connect(
				func(pos: Vector3, dir: Vector3, dano: float):
					_spawnear_proyectil(pos, dir, dano, 1.0, 0.0)
			)

	if defensa.has_signal("explotar"):
		defensa.explotar.connect(
			func(_pos: Vector3, _lane: int, _col: int, radio: int):
				_aplicar_dano_area(_lane, _col, radio, 500.0)
				_log("ataque", "HONEYPOT DETONADO (radio %d celdas)" % radio)
		)

	if defensa.has_signal("drop_all"):
		defensa.drop_all.connect(_drop_all_carril)

	defensa.destruida.connect(func(d: Node3D):
		var def_target := d as BaseDefense3D
		if def_target:
			var key := key_defensa(def_target)
			if _ocupadas.get(key) == def_target:
				_ocupadas.erase(key)
			var id_destruida: String = str(def_target.id_defensa)
			_defensas_por_carril[lane].erase(def_target)
			_actualizar_sensores_carril(lane)
			def_target.destruir()
			_log("muerte", "%s COMPROMETIDO en carril %d" % [_nombre_defensa(id_destruida), lane + 1])
	)


func _preparar_linea_respaldo() -> void:
	_backup_servidores = [[], [], [], [], []]
	if not backup_container:
		return

	for child in backup_container.get_children():
		child.queue_free()

	for lane in range(GridBoard3D.CARILES):
		var z := grid_board.posicion_celda(0, lane).z
		for indice in range(_max_backup_por_carril):
			var servidor = BACKUP_SERVER_SCENE.instantiate()
			if not servidor:
				continue
			backup_container.add_child(servidor)
			servidor.lane = lane
			servidor.position = Vector3(X_INICIAL - 0.9 - float(indice) * 1.05, 0.0, z)
			_backup_servidores[lane].append(servidor)


func _consumir_backup(lane: int) -> void:
	if lane < 0 or lane >= _backup_servidores.size():
		return
	if _backup_servidores[lane].is_empty():
		return
	var servidor = _backup_servidores[lane].pop_front()
	if servidor and is_instance_valid(servidor):
		servidor.destruir()


func key_defensa(defensa: BaseDefense3D) -> String:
	return "%d,%d" % [defensa.col, defensa.lane]


func _spawnear_token(pos: Vector3) -> void:
	if not token_scene or not partida_activa:
		return
	var token: UptimeToken = token_scene.instantiate() as UptimeToken
	add_child(token)
	token.add_to_group("tokens")

	var pos_elevada := pos
	if pos_elevada.y < 0.6:
		pos_elevada.y = 0.9

	token.setup(pos_elevada, _valor_token_nivel)
	_log("info", "UPTIME GENERADO (%d$)" % _valor_token_nivel)

	token.token_recogido.connect(func(t: Node3D):
		presupuesto += (t as UptimeToken).valor
		if hud:
			hud.set_presupuesto(presupuesto)
		_emitir_puntos()
		_log("puntos", "+%d$ UPTIME RECUPERADO" % (t as UptimeToken).valor)
	)
	token.token_caducado.connect(func(t: Node3D):
		presupuesto = max(0, presupuesto - _penalizacion_token_caducado)
		if hud:
			hud.set_presupuesto(presupuesto)
		_log("info", "UPTIME CADUCADO: -%d$" % _penalizacion_token_caducado)
	)


func _spawnear_proyectil(pos: Vector3, dir: Vector3, dano: float,
		factor_lento: float, duracion: float) -> void:
	if not projectile_scene:
		return
	var p: SocProjectile = projectile_scene.instantiate() as SocProjectile
	projectile_container.add_child(p)
	p.setup(pos, dir, dano, factor_lento, duracion, 0)


# --- AMENAZAS ---

func _on_amenaza_solicitada(id: String, lane: int) -> void:
	if not partida_activa:
		return
	if not amenaza_scenes.has(id):
		id = "script_kdd"
	var escena: PackedScene = amenaza_scenes[id]
	var amenaza: BaseThreat3D = escena.instantiate() as BaseThreat3D
	threat_container.add_child(amenaza)
	amenaza.lane = lane

	# Aplica la escala global directa
	amenaza.velocidad = amenaza.velocidad * _velocidad_base

	var z := grid_board.posicion_celda(0, lane).z
	amenaza.position = Vector3(grid_board.x_spawn(), 0.3, z)
	amenaza.amenaza_muerta.connect(_on_amenaza_muerta)
	amenaza.cruzo_perimetro.connect(_on_cruce_perimetro)
	_amenazas.append(amenaza)
	_actualizar_sensores_carril(lane)
	_log("amenaza", "ALERTA: %s detectada en carril %d" % [_nombre_amenaza(id), lane + 1])


func _on_amenaza_muerta(amenaza: BaseThreat3D) -> void:
	if _amenazas.has(amenaza):
		_amenazas.erase(amenaza)
	puntos_actuales += int(amenaza.puntos)
	_emitir_puntos()
	_log("muerte", "%s ELIMINADO (+%d PTS)" % [_nombre_amenaza(str(amenaza.id_amenaza)), int(amenaza.puntos)])


func _on_cruce_perimetro(amenaza: BaseThreat3D) -> void:
	var lane: int = amenaza.lane
	if _backup_usado[lane] < _max_backup_por_carril:
		_backup_usado[lane] += 1
		_consumir_backup(lane)
		_eliminar_amenazas_carril(lane)
		_log("sistema", "PERIMETRO VIOLADO en carril %d -> SERVIDOR DE RESPALDO %d/%d CONSUMIDO" % [
			lane + 1, _backup_usado[lane], _max_backup_por_carril])
	else:
		_log("sistema", "BRECHA TOTAL en carril %d. RED COMPROMETIDA." % (lane + 1))
		_fin_de_partida(puntos_actuales)


func _eliminar_amenazas_carril(lane: int) -> void:
	var vivas := _amenazas.duplicate()
	for a in vivas:
		if a.lane == lane and is_instance_valid(a):
			_amenazas.erase(a)
			puntos_actuales += int(a.puntos)
			a.destruir()
	_emitir_puntos()


func _drop_all_carril(lane: int) -> void:
	_eliminar_amenazas_carril(lane)
	_log("sistema", "IPS.DROPALL ejecutado: limpieza total del carril %d" % (lane + 1))


func _aplicar_dano_area(lane: int, col: int, radio: int, dano: float) -> void:
	var x_centro: float = grid_board.posicion_celda(col, lane).x
	var z_centro: float = grid_board.posicion_celda(col, lane).z
	var rango_x: float = grid_board.TAM_CELDA * (radio + 0.4)
	var rango_z: float = grid_board.TAM_CELDA * (radio + 0.4)
	
	for a in _amenazas.duplicate():
		if not is_instance_valid(a):
			continue
		if absf(a.position.x - x_centro) <= rango_x and absf(a.position.z - z_centro) <= rango_z:
			a.tomar_dano(dano)


func _actualizar_sensores_carril(lane: int) -> void:
	var hay_ids := false
	for d in _defensas_por_carril[lane]:
		if is_instance_valid(d) and str(d.id_defensa) == "wall_ids":
			hay_ids = true
			break
	for a in _amenazas:
		if is_instance_valid(a) and a.lane == lane and a.has_method("set_detectable"):
			a.set_detectable(hay_ids)


func _process(delta: float) -> void:
	if not partida_activa:
		return

	_tiempo_restante -= delta
	if hud and hud.has_method("set_tiempo"):
		hud.call("set_tiempo", maxf(0.0, _tiempo_restante))

	if _tiempo_restante <= 0.0 and not _controlado_por_frame:
		_fin_de_partida(puntos_actuales)
		return

	for a in _amenazas.duplicate():
		if is_instance_valid(a) and a.position.x <= X_INICIAL - 0.2:
			a.cruzar_perimetro()


func _fin_de_partida(puntos: int) -> void:
	if not partida_activa:
		return
	partida_activa = false
	detener_partida()
	puntos_actuales = max(puntos_actuales, puntos)
	_log("sistema", "FINAL DE SESION. PUNTOS TOTALES: %d" % puntos_actuales)
	minijuego_completado.emit(puntos_actuales)


func _limpiar_partida() -> void:
	presupuesto = 200
	puntos_actuales = 0
	_defensa_seleccionada = ""
	_ocupadas.clear()
	_amenazas.clear()
	_backup_usado = [0, 0, 0, 0, 0]
	_backup_servidores = [[], [], [], [], []]
	_defensas_por_carril = [[], [], [], [], []]
	_ocultar_tooltip_defensa()
	if backup_container:
		for child in backup_container.get_children():
			child.queue_free()
	for child in defense_container.get_children():
		child.queue_free()
	for child in threat_container.get_children():
		child.queue_free()
	for child in projectile_container.get_children():
		child.queue_free()
	for child in get_tree().get_nodes_in_group("tokens"):
		child.queue_free()


func _emitir_puntos() -> void:
	if has_node("/root/EventBus"):
		var bus = get_node("/root/EventBus")
		if bus.has_signal("puntos_actualizados"):
			bus.puntos_actualizados.emit(puntos_actuales)
