extends Control

signal minijuego_completado(puntos: int)

const EVALUATOR := preload("res://scripts/minigames/nmap_library_stealth/nmap_command_evaluator.gd")
const COLOR_BG := Color(0.02, 0.04, 0.07)
const COLOR_GRID := Color(0.12, 0.35, 0.3, 0.35)
const COLOR_OK := Color(0.45, 1.0, 0.7)
const COLOR_WARN := Color(1.0, 0.78, 0.25)
const COLOR_BAD := Color(1.0, 0.35, 0.4)
const COLOR_CYAN := Color(0.2, 0.9, 1.0)
const COLOR_DIM := Color(0.55, 0.68, 0.75)

@onready var radar_area: Control = $Main/RadarPanel/RadarVBox/RadarArea
@onready var radar_draw: Control = $Main/RadarPanel/RadarVBox/RadarArea/RadarDraw
@onready var sweep_line: Line2D = $Main/RadarPanel/RadarVBox/RadarArea/Sweep
@onready var nodes_root: Control = $Main/RadarPanel/RadarVBox/RadarArea/Nodes
@onready var mission_lbl: Label = $Main/RadarPanel/RadarVBox/Mission
@onready var timer_lbl: Label = $Main/RadarPanel/RadarVBox/Header/LblTimer
@onready var ruido_lbl: Label = $Main/SidePanel/SideVBox/LblRuido
@onready var ruido_bar: ProgressBar = $Main/SidePanel/SideVBox/RuidoBar
@onready var command_line: LineEdit = $Main/SidePanel/SideVBox/CommandLine
@onready var chips_grid: GridContainer = $Main/SidePanel/SideVBox/Chips
@onready var btn_sweep: Button = $Main/SidePanel/SideVBox/Actions/BtnSweep
@onready var btn_clear: Button = $Main/SidePanel/SideVBox/Actions/BtnClear
@onready var btn_report: Button = $Main/SidePanel/SideVBox/Actions/BtnReport
@onready var console: RichTextLabel = $Main/SidePanel/SideVBox/Console
@onready var details: RichTextLabel = $Main/SidePanel/SideVBox/Details

var _nivel: NivelNmapLibraryStealthData
var _nivel_original: NivelNmapLibraryStealthData
var _puntos: int = 0
var _ruido: float = 0.0
var _tiempo: float = 60.0
var _partida_activa: bool = false
var _detenido: bool = false
var _completado: bool = false
var _fallado: bool = false
var _objetivo_host_id: String = ""
var _objetivo_puerto: int = -1
var _selected_host_id: String = ""
var _host_nodes: Dictionary = {}
var _host_revelado: Dictionary = {}
var _puertos_revelados: Dictionary = {} # host_id -> {puerto: info}
var _comando: Dictionary = {"scan": "", "ports": "", "detection": [], "timing": "", "target": ""}
var _chip_buttons: Dictionary = {}

func _ready() -> void:
	radar_draw.draw.connect(_draw_radar)
	radar_area.resized.connect(func(): radar_draw.queue_redraw(); _layout_hosts())
	btn_sweep.pressed.connect(_ejecutar_sweep)
	btn_clear.pressed.connect(_limpiar_comando)
	btn_report.pressed.connect(_reportar_objetivo)
	_construir_chips()
	if _nivel == null:
		_nivel = _nivel_por_defecto()
		_nivel_original = _nivel
	_aplicar_nivel(_nivel)

func inicializar_minijuego(data_nivel: NivelArcadeData) -> void:
	var datos := data_nivel as NivelNmapLibraryStealthData
	if datos == null:
		datos = _nivel_por_defecto()
	_nivel = datos
	_nivel_original = datos
	_puntos = 0
	_ruido = 0.0
	_tiempo = maxf(10.0, datos.tiempo_limite)
	_partida_activa = true
	_detenido = false
	_completado = false
	_fallado = false
	_selected_host_id = ""
	_host_revelado.clear()
	_puertos_revelados.clear()
	_objetivo_host_id = ""
	_objetivo_puerto = -1
	_comando = {"scan": "", "ports": "", "detection": [], "timing": "", "target": datos.subred}
	_limpiar_consola()
	_aplicar_nivel(datos)
	_emitir_puntos()
	_log("SOC Radar listo. Arma tu comando con chips y ejecuta el sweep.", COLOR_CYAN)
	_mostrar_guia_nivel(datos)

func detener_partida() -> void:
	_partida_activa = false
	_detenido = true

func _emitir_puntos() -> void:
	var eb := get_node_or_null("/root/EventBus")
	if eb:
		eb.emit_signal("puntos_actualizados", _puntos)

func get_assistant_state() -> Dictionary:
	var objetivo := _objetivo_actual()
	return {
		"minijuego": "nmap_library_stealth",
		"nombre": _nivel.nombre_fase if _nivel else "",
		"objetivo": _nivel.descripcion_objetivo if _nivel else "",
		"subred": _nivel.subred if _nivel else "",
		"tiempo_restante": int(_tiempo),
		"ruido_ids": int(_ruido),
		"umbral_ruido": _nivel.umbral_ruido_max if _nivel else 100,
		"comando_actual": command_line.text,
		"host_seleccionado": _selected_host_id,
		"hosts_descubiertos": _host_revelado.keys(),
		"puertos_revelados": _puertos_revelados.duplicate(true),
		"objetivo_host": _objetivo_host_id,
		"objetivo_puerto": _objetivo_puerto,
		"completado": _completado,
		"fallado": _fallado,
		"puntos": _puntos,
		"objetivo_detalle": objetivo,
	}

func _process(delta: float) -> void:
	if not _partida_activa or _detenido or _completado or _fallado:
		return
	_tiempo -= delta
	if _tiempo <= 0.0:
		_tiempo = 0.0
		_actualizar_hud()
		_fallar("Tiempo agotado. El SOC no pudo completar el reconocimiento a tiempo.")
		return
	_actualizar_hud()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k := (event as InputEventKey).keycode
	if k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE:
		_ejecutar_sweep()
		get_viewport().set_input_as_handled()
		return
	var mapa := {
		KEY_1: "-sn", KEY_2: "-sS", KEY_3: "-sT", KEY_4: "-sU",
		KEY_5: "PORTS", KEY_6: "-sV", KEY_7: "-O", KEY_8: "-T2", KEY_9: "-T4"
	}
	if mapa.has(k):
		_toggle_chip(str(mapa[k]))
		get_viewport().set_input_as_handled()

func _construir_chips() -> void:
	for c in chips_grid.get_children():
		c.queue_free()
	_chip_buttons.clear()
	var defs := [
		["scan", "-sn", "1 -sn\nDiscovery"], ["scan", "-sS", "2 -sS\nSYN"], ["scan", "-sT", "3 -sT\nTCP"], ["scan", "-sU", "4 -sU\nUDP"],
		["ports", "top", "5 Puertos\ntop"], ["ports", "web", "-p 80,443"], ["ports", "db", "-p 22,80,3306"], ["ports", "all", "-p-"],
		["detection", "-sV", "6 -sV"], ["detection", "-O", "7 -O"], ["detection", "-sC", "-sC"], ["detection", "-A", "-A"],
		["timing", "-T2", "8 -T2"], ["timing", "-T3", "-T3"], ["timing", "-T4", "9 -T4"]
	]
	for d in defs:
		var b := Button.new()
		b.text = d[2]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(72, 30)
		b.add_theme_font_size_override("font_size", 10)
		b.tooltip_text = str(d[1])
		b.pressed.connect(func(): _toggle_chip(str(d[1]), str(d[0])))
		chips_grid.add_child(b)
		_chip_buttons[str(d[1])] = b

func _toggle_chip(valor: String, grupo: String = "") -> void:
	if valor == "PORTS":
		valor = "top"; grupo = "ports"
	if grupo == "":
		grupo = _grupo_de(valor)
	match grupo:
		"scan", "timing":
			_comando[grupo] = "" if _comando[grupo] == valor else valor
			for k in _chip_buttons.keys():
				if _grupo_de(str(k)) == grupo:
					(_chip_buttons[k] as Button).button_pressed = str(k) == _comando[grupo]
		"ports":
			var mapped := {"top": "", "web": "-p 80,443,8080", "db": "-p 22,80,3306,445", "all": "-p-"}
			var spec: String = mapped.get(valor, valor)
			_comando["ports"] = "" if _comando["ports"] == spec else spec
			for k in ["top", "web", "db", "all"]:
				var kk: String = k
				(_chip_buttons[kk] as Button).button_pressed = mapped[kk] == _comando["ports"]
		"detection":
			var arr: Array = _comando["detection"]
			if arr.has(valor):
				arr.erase(valor)
			else:
				if valor == "-A":
					arr.clear(); arr.append("-A")
				else:
					arr.erase("-A"); arr.append(valor)
			_comando["detection"] = arr
			for k in ["-sV", "-O", "-sC", "-A"]:
				(_chip_buttons[k] as Button).button_pressed = arr.has(k)
	_actualizar_command_line()

func _grupo_de(valor: String) -> String:
	if valor in ["-sn", "-sS", "-sT", "-sU"]: return "scan"
	if valor in ["-T2", "-T3", "-T4"]: return "timing"
	if valor in ["-sV", "-O", "-sC", "-A"]: return "detection"
	if valor in ["top", "web", "db", "all"] or valor.begins_with("-p"): return "ports"
	return ""

func _actualizar_command_line() -> void:
	command_line.text = _comando_actual_string()

func _comando_actual_string() -> String:
	var partes: Array[String] = ["nmap"]
	if _comando["scan"] != "":
		partes.append(str(_comando["scan"]))
	if _comando["ports"] != "":
		partes.append(str(_comando["ports"]))
	var det: Array = _comando["detection"]
	if det.has("-A"):
		partes.append("-A")
	else:
		for f in ["-sV", "-O", "-sC"]:
			if det.has(f): partes.append(f)
	if _comando["timing"] != "":
		partes.append(str(_comando["timing"]))
	var target := str(_comando["target"])
	if target == "":
		target = _nivel.subred if _nivel else "127.0.0.1"
	partes.append(target)
	return " ".join(partes)

func _tokens_actuales() -> Array[String]:
	var raw := _comando_actual_string().split(" ", false)
	var out: Array[String] = []
	for t in raw:
		out.append(str(t))
	return out

func _ejecutar_sweep() -> void:
	if not _partida_activa or _detenido or _completado or _fallado:
		return
	var tokens := _tokens_actuales()
	var estado := {"hosts_revelados": _host_revelado.keys(), "ruido": _ruido}
	var res: Dictionary = EVALUATOR.evaluar(tokens, _nivel, estado)
	_log("> " + res.get("comando", ""), COLOR_CYAN)
	if not bool(res.get("ok", false)):
		_ruido = clampf(_ruido + float(res.get("ruido", 4)), 0.0, float(_nivel.umbral_ruido_max if _nivel else 100))
		for e in res.get("errores", []):
			_log(str(e), COLOR_BAD)
		var fb := str(res.get("feedback_educativo", ""))
		if fb != "":
			_log(fb, COLOR_WARN)
		_actualizar_hud()
		_verificar_ruido()
		return

	_puntos = maxi(0, _puntos - 2) # coste operacional leve
	_ruido = clampf(_ruido + float(res.get("ruido", 0)), 0.0, 100.0)
	_animar_sweep(float(res.get("duracion", 1.0)))
	for h in res.get("hosts_revelados", []):
		var hid := str(h.get("id", ""))
		_host_revelado[hid] = h
	for pr in res.get("puertos_revelados", []):
		var hid := str(pr.get("host_id", ""))
		if not _puertos_revelados.has(hid):
			_puertos_revelados[hid] = {}
		(_puertos_revelados[hid] as Dictionary)[int(pr.get("puerto", 0))] = pr
	for m in res.get("mensajes", []):
		_log(str(m), COLOR_OK)
	var fb_ok := str(res.get("feedback_educativo", ""))
	if fb_ok != "":
		_log(fb_ok, COLOR_WARN)
	_actualizar_host_nodes()
	_actualizar_detalle()
	_actualizar_hud()
	_emitir_puntos()
	_verificar_ruido()

func _animar_sweep(duracion: float) -> void:
	var center := radar_area.size * 0.5
	var radius: float = minf(radar_area.size.x, radar_area.size.y) * 0.42
	var t := create_tween()
	t.set_parallel(true)
	sweep_line.clear_points()
	sweep_line.add_point(center)
	sweep_line.add_point(center + Vector2(radius, 0))
	sweep_line.default_color = Color(0.3, 1.0, 0.7, 0.45)
	t.tween_method(func(a: float):
		var p := center + Vector2(cos(a), sin(a)) * radius
		sweep_line.set_point_position(1, p)
		radar_draw.queue_redraw()
	, 0.0, TAU, clampf(duracion, 0.5, 2.5)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.chain().tween_callback(func(): sweep_line.default_color = Color(0.3, 1.0, 0.7, 0.0))

func _reportar_objetivo() -> void:
	if not _partida_activa or _completado or _fallado:
		return
	if _selected_host_id == "":
		_log("Selecciona un host en el radar antes de reportar.", COLOR_WARN)
		return
	var obj := _objetivo_actual()
	var host_ok := _selected_host_id == _objetivo_host_id
	var port_ok := _objetivo_puerto <= 0
	if _objetivo_puerto > 0:
		var ports: Dictionary = _puertos_revelados.get(_selected_host_id, {})
		if ports.has(_objetivo_puerto):
			var pr: Dictionary = ports[_objetivo_puerto]
			port_ok = bool(pr.get("revelado_version", false)) and bool(pr.get("es_objetivo", false))
		else:
			port_ok = false
	if host_ok and port_ok:
		_puntos += 500 + int(_tiempo) * 2 + maxi(0, int(float(_nivel.umbral_ruido_max) - _ruido))
		_completado = true
		_partida_activa = false
		_emitir_puntos()
		_log("Objetivo confirmado: %s. Misión completada." % obj.get("descripcion", ""), COLOR_OK)
		minijuego_completado.emit(_puntos)
	else:
		_ruido = clampf(_ruido + 15.0, 0.0, 100.0)
		_puntos = maxi(0, _puntos - 80)
		_log("Reporte incorrecto. Verifica IP, servicio/versión y reduce suposiciones.", COLOR_BAD)
		_emitir_puntos()
		_actualizar_hud()
		_verificar_ruido()

func _objetivo_actual() -> Dictionary:
	for h in _nivel.hosts:
		for p in h.get("puertos", []):
			if bool(p.get("es_objetivo", false)):
				_objetivo_host_id = str(h.get("id", ""))
				_objetivo_puerto = int(p.get("puerto", 0))
				return {"host": h, "puerto": p, "descripcion": "IP %s puerto %s/%s %s %s" % [h.get("ip",""), p.get("puerto",""), p.get("protocolo","tcp"), p.get("servicio",""), p.get("version","")]}
		if bool(h.get("es_objetivo", false)):
			_objetivo_host_id = str(h.get("id", ""))
			_objetivo_puerto = -1
			return {"host": h, "puerto": {}, "descripcion": "Host %s" % h.get("ip","")}
	return {}

func _aplicar_nivel(nivel: NivelNmapLibraryStealthData) -> void:
	_nivel = nivel
	_objetivo_actual()
	mission_lbl.text = "MISIÓN: %s\nSUBRED: %s | RUIDO MÁX: %d%%" % [nivel.descripcion_objetivo, nivel.subred, nivel.umbral_ruido_max]
	_comando["target"] = nivel.subred
	_actualizar_command_line()
	_construir_host_nodes()
	_actualizar_hud()
	_actualizar_detalle()
	radar_draw.queue_redraw()

func _construir_host_nodes() -> void:
	for c in nodes_root.get_children():
		c.queue_free()
	_host_nodes.clear()
	for h in _nivel.hosts:
		var b := Button.new()
		b.custom_minimum_size = Vector2(58, 42)
		b.flat = false
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 10)
		b.text = "?"
		b.tooltip_text = "Nodo oculto"
		b.pressed.connect(func(): _seleccionar_host(str(h.get("id", ""))))
		nodes_root.add_child(b)
		_host_nodes[str(h.get("id", ""))] = b
	_layout_hosts()
	_actualizar_host_nodes()

func _layout_hosts() -> void:
	if _nivel == null: return
	var center := radar_area.size * 0.5
	var radius: float = minf(radar_area.size.x, radar_area.size.y) * 0.38
	var count := maxi(1, _nivel.hosts.size())
	for i in range(_nivel.hosts.size()):
		var h: Dictionary = _nivel.hosts[i]
		var hid := str(h.get("id", ""))
		if not _host_nodes.has(hid): continue
		var node: Button = _host_nodes[hid]
		var ang := -PI * 0.5 + TAU * float(i) / float(count)
		var r := radius * (0.55 + 0.45 * float((i % 3)) / 2.0)
		var pos := center + Vector2(cos(ang), sin(ang)) * r - node.custom_minimum_size * 0.5
		node.position = pos

func _actualizar_host_nodes() -> void:
	for h in _nivel.hosts:
		var hid := str(h.get("id", ""))
		if not _host_nodes.has(hid): continue
		var b: Button = _host_nodes[hid]
		var revelado := _host_revelado.has(hid)
		if not revelado:
			b.text = "?"
			b.modulate = Color(0.25, 0.3, 0.35, 0.8)
			b.tooltip_text = "Nodo no descubierto"
			continue
		var ip := str(h.get("ip", ""))
		var puertos: Dictionary = _puertos_revelados.get(hid, {})
		var abiertos := 0
		for p in puertos.values():
			if str((p as Dictionary).get("estado", "")) == "open": abiertos += 1
		b.text = "%s\n%s" % [ip, ("%d puertos" % abiertos) if abiertos > 0 else "activo"]
		b.modulate = COLOR_OK if hid == _selected_host_id else COLOR_CYAN
		b.tooltip_text = "Host %s" % ip
	radar_draw.queue_redraw()

func _seleccionar_host(hid: String) -> void:
	if not _host_revelado.has(hid):
		_log("Host no revelado. Usa -sn sobre la subred para descubrirlo.", COLOR_WARN)
		return
	_selected_host_id = hid
	_comando["target"] = str((_host_revelado[hid] as Dictionary).get("ip", ""))
	_actualizar_command_line()
	_actualizar_host_nodes()
	_actualizar_detalle()

func _actualizar_detalle() -> void:
	if _selected_host_id == "" or not _host_revelado.has(_selected_host_id):
		details.text = "[color=#88aacc]Selecciona un host descubierto para ver puertos y servicios.[/color]"
		return
	var h := _buscar_host(_selected_host_id)
	var ports: Dictionary = _puertos_revelados.get(_selected_host_id, {})
	var lines: Array[String] = ["[b]%s[/b] (%s)" % [h.get("ip", ""), h.get("so", "SO?")]]
	if ports.is_empty():
		lines.append("Sin puertos revelados. Usa -sS/-sT/-sU con -p.")
	else:
		for puerto in ports.keys():
			var p: Dictionary = ports[puerto]
			var svc := str(p.get("servicio", ""))
			var ver := str(p.get("version", ""))
			var estado := str(p.get("estado", ""))
			var label := "%s/%s %s" % [puerto, p.get("protocolo", "tcp"), estado]
			if bool(p.get("revelado_version", false)) and svc != "":
				label += " - %s %s" % [svc, ver]
			elif estado == "open":
				label += " - servicio desconocido (usa -sV)"
			lines.append(label)
	details.text = "\n".join(lines)

func _buscar_host(hid: String) -> Dictionary:
	for h in _nivel.hosts:
		if str(h.get("id", "")) == hid:
			return h
	return {}

func _draw_radar() -> void:
	var c := radar_area.size * 0.5
	var r: float = minf(radar_area.size.x, radar_area.size.y) * 0.42
	radar_draw.draw_rect(Rect2(Vector2.ZERO, radar_area.size), Color(0.01, 0.02, 0.04, 1.0))
	for i in range(1, 5):
		radar_draw.draw_arc(c, r * float(i) / 4.0, 0, TAU, 64, COLOR_GRID, 1.0)
	radar_draw.draw_line(Vector2(c.x - r, c.y), Vector2(c.x + r, c.y), COLOR_GRID, 1.0)
	radar_draw.draw_line(Vector2(c.x, c.y - r), Vector2(c.x, c.y + r), COLOR_GRID, 1.0)
	radar_draw.draw_arc(c, r, 0, TAU, 96, Color(0.2, 0.8, 0.7, 0.6), 2.0)

func _actualizar_hud() -> void:
	timer_lbl.text = "%ds" % int(ceil(_tiempo))
	ruido_lbl.text = "RUIDO IDS: %d%% / %d%%" % [int(_ruido), _nivel.umbral_ruido_max if _nivel else 100]
	ruido_bar.max_value = 100
	ruido_bar.value = _ruido
	var ratio := _ruido / 100.0
	ruido_lbl.modulate = COLOR_BAD if ratio >= 0.9 else COLOR_WARN if ratio >= 0.6 else COLOR_OK

func _verificar_ruido() -> void:
	var umbral := float(_nivel.umbral_ruido_max if _nivel else 100)
	if _ruido >= umbral:
		_fallar("IDS ALERTA ROJA: ruido %d%%. El barrido fue bloqueado." % int(_ruido))

func _fallar(msg: String) -> void:
	if _fallado or _completado:
		return
	_fallado = true
	_partida_activa = false
	_log(msg, COLOR_BAD)
	minijuego_completado.emit(_puntos)

func _limpiar_comando() -> void:
	_comando["scan"] = ""
	_comando["ports"] = ""
	_comando["detection"] = []
	_comando["timing"] = ""
	_comando["target"] = _nivel.subred if _nivel else ""
	for b in _chip_buttons.values():
		(b as Button).button_pressed = false
	_actualizar_command_line()

func _limpiar_consola() -> void:
	console.clear()

func _mostrar_guia_nivel(nivel: NivelNmapLibraryStealthData) -> void:
	if nivel == null:
		return
	_log("[b]OBJETIVO[/b]: %s" % (nivel.descripcion_objetivo if nivel.descripcion_objetivo != "" else nivel.objetivo), COLOR_CYAN)
	var pasos := _pasos_nivel(nivel)
	_log("[b]PASO A PASO:[/b]", COLOR_WARN)
	for i in range(pasos.size()):
		_log("%d. %s" % [i + 1, pasos[i]], COLOR_DIM)
	var obj := _objetivo_actual()
	if not obj.is_empty():
		_log("Meta final: reportar %s." % str(obj.get("descripcion", "")), COLOR_OK)

func _pasos_nivel(nivel: NivelNmapLibraryStealthData) -> Array[String]:
	var fid := str(nivel.id_nivel)
	if fid == "nmap_radar_tutorial":
		return [
			"Selecciona [b]-sn[/b] y deja el objetivo en la subred %s." % nivel.subred,
			"Pulsa [b]SWEEP (Enter)[/b] para descubrir hosts activos en el radar.",
			"Haz clic en un host revelado para seleccionarlo como objetivo.",
			"Si necesitas confirmar servicio, usa [b]-sS -p 80,443 -sV[/b] sobre la IP seleccionada.",
			"Pulsa [b]REPORTAR[/b] cuando el detalle coincida con el objetivo."
		]
	if fid == "nmap_radar_n1":
		return [
			"Ejecuta [b]nmap -sn %s[/b] para descubrir hosts activos." % nivel.subred,
			"Selecciona una IP activa y lanza [b]-sS -p 80,443[/b] para ver puertos web.",
			"En el host con puerto 80 abierto, añade [b]-sV[/b] para obtener la versión.",
			"Confirma que el servicio es Apache httpd 2.4.49.",
			"Selecciona ese host y pulsa [b]REPORTAR[/b]."
		]
	if fid == "nmap_radar_n2":
		return [
			"Haz descubrimiento con [b]-sn %s[/b] (ruido bajo)." % nivel.subred,
			"Escanea puertos clave con [b]-sS -p 21,22,80,445[/b] sobre IPs activas.",
			"Cuando veas 21 abierto, ejecuta [b]-sS -p 21 -sV[/b] para confirmar versión.",
			"Busca la huella vsftpd 2.3.4; evita -A/-T4 para no subir ruido.",
			"Reporta el host correcto con [b]REPORTAR[/b]."
		]
	if fid == "nmap_radar_n3":
		return [
			"Descubre hosts con [b]-sn %s[/b]." % nivel.subred,
			"Usa [b]-sU -p 53,123[/b] sobre hosts activos (UDP es más lento; sé selectivo).",
			"Si 53 aparece abierto, añade [b]-sV[/b] para identificar dnsmasq 2.78.",
			"Controla el ruido: evita -p- y timings agresivos.",
			"Reporta el host DNS vulnerable."
		]
	if fid == "nmap_radar_n4":
		return [
			"Empieza sigiloso: [b]-sn %s[/b] y observa ruido." % nivel.subred,
			"Escanea con [b]-sS -p 21,443,3389,8080 -T2[/b] en hosts específicos.",
			"Cuando localices 21 abierto, confirma con [b]-sS -p 21 -sV -T2[/b].",
			"Verifica ProFTPD 1.3.5; no uses -A, -p- ni -T4 (IDS sensible).",
			"Reporta solo cuando tengas IP + servicio/version confirmados."
		]
	return [
		"Descubre hosts con -sn sobre la subred.",
		"Escanea puertos del host seleccionado.",
		"Usa -sV para confirmar servicio/versión.",
		"Reporta el objetivo correcto con bajo ruido."
	]

func _log(msg: String, color: Color = COLOR_DIM) -> void:
	console.append_text("[color=#%s]%s[/color]\n" % [color.to_html(false), msg])

func _nivel_por_defecto() -> NivelNmapLibraryStealthData:
	var n := NivelNmapLibraryStealthData.new()
	n.id_nivel = "nmap_radar_default"
	n.titulo_ui = "RADAR SWEEPER"
	n.nombre_fase = "Pulso en la subred"
	n.descripcion_objetivo = "Descubre hosts activos en la subred."
	n.subred = "192.168.10.0/28"
	n.tiempo_limite = 60.0
	n.umbral_ruido_max = 100
	n.hosts = [
		{"id":"h1","ip":"192.168.10.10","activo":true,"so":"Linux","puertos":[{"puerto":80,"protocolo":"tcp","estado":"open","servicio":"http","version":"Apache httpd 2.4.49","es_objetivo":true}]},
		{"id":"h2","ip":"192.168.10.11","activo":true,"so":"Linux","puertos":[{"puerto":22,"protocolo":"tcp","estado":"open","servicio":"ssh","version":"OpenSSH 8.2p1","es_objetivo":false}]},
		{"id":"h3","ip":"192.168.10.12","activo":false,"so":"","puertos":[]},
	]
	return n
