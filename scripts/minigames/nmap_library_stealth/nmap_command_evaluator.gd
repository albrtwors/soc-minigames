class_name NmapCommandEvaluator
extends RefCounted

## Evaluador puro de comandos nmap para Radar Sweeper.
## No depende de nodos de escena; recibe tokens/estado y devuelve un resultado.

const SCAN_TYPES := ["-sn", "-sS", "-sT", "-sU"]
const TIMINGS := ["-T2", "-T3", "-T4"]
const DETECTIONS := ["-sV", "-O", "-sC", "-A"]

static func evaluar(tokens: Array[String], nivel: NivelNmapLibraryStealthData, estado: Dictionary) -> Dictionary:
	var cmd := _normalizar_tokens(tokens)
	var resultado := {
		"ok": false,
		"comando": " ".join(cmd),
		"tokens": cmd,
		"duracion": 1.2,
		"ruido": 0,
		"cobertura": "ninguna",
		"profundidad": "baja",
		"hosts_revelados": [],
		"puertos_revelados": [],
		"mensajes": [],
		"errores": [],
		"feedback_educativo": "",
		"tipo": "",
	}
	if cmd.is_empty():
		resultado.errores.append("Arma un comando nmap antes de ejecutar el barrido.")
		return resultado
	if cmd[0] != "nmap":
		resultado.errores.append("El comando debe iniciar con nmap.")
		return resultado

	var scan := _scan_type(cmd)
	var objetivo := _objetivo(cmd, nivel)
	var ports := _puertos(cmd)
	var tiene_sv := cmd.has("-sV") or cmd.has("-A")
	var tiene_o := cmd.has("-O") or cmd.has("-A")
	var tiene_sc := cmd.has("-sC") or cmd.has("-A")
	var timing := _timing(cmd)

	var validacion := _validar_combinacion(cmd, scan, ports, objetivo, nivel)
	resultado.errores.append_array(validacion.errores)
	resultado.mensajes.append_array(validacion.mensajes)
	resultado.feedback_educativo = validacion.feedback
	if not resultado.errores.is_empty():
		resultado.ruido = validacion.ruido
		resultado.duracion = validacion.duracion
		return resultado

	resultado.tipo = scan
	resultado.ok = true
	resultado.duracion = _calcular_duracion(scan, ports, tiene_sv, tiene_o, tiene_sc, timing)
	resultado.ruido = _calcular_ruido(scan, ports, tiene_sv, tiene_o, tiene_sc, timing, objetivo, nivel)
	resultado.cobertura = "subred" if _es_subred(objetivo, nivel) else "host"
	resultado.profundidad = _profundidad(scan, tiene_sv, tiene_o, tiene_sc)

	var hosts := nivel.hosts if nivel else []
	if scan == "-sn":
		if _es_subred(objetivo, nivel):
			for h in hosts:
				if bool(h.get("activo", false)):
					resultado.hosts_revelados.append(_host_descubierto(h))
			resultado.mensajes.append("Ping sweep completado: hosts activos iluminados en el radar.")
		else:
			var h := _buscar_host(hosts, objetivo)
			if h != null and bool(h.get("activo", false)):
				resultado.hosts_revelados.append(_host_descubierto(h))
				resultado.mensajes.append("Host %s responde al descubrimiento." % objetivo)
			else:
				resultado.mensajes.append("El objetivo no respondió al ping sweep.")
	elif scan in ["-sS", "-sT", "-sU"]:
		if _es_subred(objetivo, nivel):
			resultado.errores.clear()
			resultado.ok = false
			resultado.feedback_educativo = "Escaneo de puertos sobre subred completa es ruidoso e ineficiente en este simulador. Descubre hosts con -sn y luego apunta a una IP concreta."
			resultado.ruido += 12
			return resultado
		var host := _buscar_host(hosts, objetivo)
		if host == null:
			resultado.ok = false
			resultado.errores.append("Objetivo %s no existe en la topología del nivel." % objetivo)
			return resultado
		if not bool(host.get("activo", false)):
			resultado.mensajes.append("Host %s sin respuesta; no hay puertos revelados." % objetivo)
			return resultado
		resultado.hosts_revelados.append(_host_descubierto(host))
		var puertos_host: Array = host.get("puertos", [])
		for p in puertos_host:
			var proto := str(p.get("protocolo", "tcp")).to_lower()
			if scan == "-sU" and proto != "udp":
				continue
			if scan != "-sU" and proto == "udp":
				continue
			if not _puerto_en_seleccion(int(p.get("puerto", 0)), ports, scan):
				continue
			var revelado := {
				"host_id": str(host.get("id", "")),
				"ip": str(host.get("ip", "")),
				"puerto": int(p.get("puerto", 0)),
				"protocolo": proto,
				"estado": str(p.get("estado", "unknown")),
				"servicio": str(p.get("servicio", "")) if tiene_sv else "",
				"version": str(p.get("version", "")) if tiene_sv else "",
				"es_objetivo": bool(p.get("es_objetivo", false)),
				"revelado_version": tiene_sv,
			}
			resultado.puertos_revelados.append(revelado)
		if resultado.puertos_revelados.is_empty():
			if scan == "-sU":
				resultado.mensajes.append("UDP scan: sin respuesta/abiertos en la selección; recuerda que UDP puede ser lento o filtrado.")
			else:
				resultado.mensajes.append("No se revelaron puertos con la selección actual.")
		else:
			resultado.mensajes.append("Se revelaron %d puerto(s) en %s." % [resultado.puertos_revelados.size(), objetivo])
			if tiene_sv:
				resultado.mensajes.append("Detección -sV activa: banners/versiones expuestos donde aplica.")
			if tiene_o:
				resultado.mensajes.append("Detección -O: huella de SO estimada como %s." % str(host.get("so", "desconocido")))
			if tiene_sc:
				resultado.mensajes.append("Scripts -sC: verificación básica de servicio ejecutada.")

	return resultado

static func _normalizar_tokens(tokens: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for t in tokens:
		var s := str(t).strip_edges()
		if s != "":
			out.append(s)
	return out

static func _scan_type(cmd: Array[String]) -> String:
	for s in SCAN_TYPES:
		if cmd.has(s):
			return s
	if cmd.has("-A"):
		return "-sS"
	return ""

static func _timing(cmd: Array[String]) -> String:
	for t in TIMINGS:
		if cmd.has(t):
			return t
	return "-T3"

static func _objetivo(cmd: Array[String], nivel: NivelNmapLibraryStealthData) -> String:
	var flags_con_valor := ["-p"]
	var saltar := false
	for i in range(1, cmd.size()):
		var t := cmd[i]
		if saltar:
			saltar = false
			continue
		if t in flags_con_valor:
			saltar = true
			continue
		if t.begins_with("-"):
			continue
		return t
	return nivel.subred if nivel else ""

static func _puertos(cmd: Array[String]) -> Dictionary:
	var spec := ""
	for i in range(cmd.size()):
		if cmd[i] == "-p" and i + 1 < cmd.size():
			spec = cmd[i + 1]
			break
		if cmd[i].begins_with("-p") and cmd[i].length() > 2:
			spec = cmd[i].substr(2)
			break
	if spec == "":
		return {"modo": "top", "valores": [], "raw": ""}
	if spec == "-":
		return {"modo": "all", "valores": [], "raw": spec}
	var valores: Array[int] = []
	for parte in spec.split(",", false):
		var p := parte.strip_edges()
		if p.contains("-"):
			var limites := p.split("-", false)
			if limites.size() == 2 and limites[0].is_valid_int() and limites[1].is_valid_int():
				var a := int(limites[0])
				var b := int(limites[1])
				for n in range(min(a, b), max(a, b) + 1):
					valores.append(n)
		elif p.is_valid_int():
			valores.append(int(p))
	return {"modo": "lista", "valores": valores, "raw": spec}

static func _es_subred(objetivo: String, nivel: NivelNmapLibraryStealthData) -> bool:
	return objetivo == "" or objetivo.contains("/") or (nivel != null and objetivo == nivel.subred)

static func _buscar_host(hosts: Array, ip: String) -> Dictionary:
	for h in hosts:
		if str(h.get("ip", "")) == ip or str(h.get("id", "")) == ip:
			return h
	return {}

static func _host_descubierto(h: Dictionary) -> Dictionary:
	return {"id": str(h.get("id", "")), "ip": str(h.get("ip", "")), "activo": bool(h.get("activo", false)), "so": str(h.get("so", ""))}

static func _puerto_en_seleccion(puerto: int, ports: Dictionary, scan: String) -> bool:
	var modo := str(ports.get("modo", "top"))
	if modo == "all":
		return puerto <= 1024 or scan == "-sS" or scan == "-sT"
	if modo == "lista":
		return (ports.get("valores", []) as Array).has(puerto)
	# top/default: puertos comunes
	var top := [21,22,23,25,53,80,110,139,143,443,445,3306,3389,8080]
	return top.has(puerto)

static func _validar_combinacion(cmd: Array[String], scan: String, ports: Dictionary, objetivo: String, nivel: NivelNmapLibraryStealthData) -> Dictionary:
	var out := {"errores": [], "mensajes": [], "feedback": "", "ruido": 6, "duracion": 1.0}
	if scan == "":
		out.errores.append("Selecciona un tipo de escaneo (-sn, -sS, -sT o -sU).")
		return out
	if cmd.has("-sn") and (cmd.has("-sV") or cmd.has("-O") or cmd.has("-sC") or cmd.has("-A") or str(ports.get("modo", "")) != "top" and str(ports.get("raw", "")) != ""):
		out.errores.append("Combinación inválida.")
		out.feedback = "-sn solo hace descubrimiento de hosts (ping sweep). No escanea puertos ni detecta versiones/SO. Usa -sn primero y luego -sS/-sT con -p sobre un host activo."
		out.ruido = 4
		return out
	if cmd.has("-sU") and cmd.has("-T4"):
		out.mensajes.append("Aviso: -sU con -T4 puede perder precisión; UDP suele requerir más tiempo.")
	if cmd.has("-A") and cmd.has("-T2"):
		out.mensajes.append("Aviso: -A contradice un perfil sigiloso; el IDS lo notará.")
	if not _es_subred(objetivo, nivel):
		var h := _buscar_host(nivel.hosts, objetivo)
		if h.is_empty():
			out.errores.append("IP objetivo no reconocida en el nivel.")
			out.feedback = "Selecciona una IP descubierta en el radar o usa la subred para -sn."
			return out
	if scan == "-sU" and str(ports.get("modo", "top")) == "top":
		out.feedback = "UDP scan sin -p específico puede ser lento/ambiguo. Acota puertos para obtener señal útil."
	return out

static func _calcular_duracion(scan: String, ports: Dictionary, sv: bool, o: bool, sc: bool, timing: String) -> float:
	var d := 1.0
	match scan:
		"-sn": d = 1.1
		"-sS": d = 1.7
		"-sT": d = 2.0
		"-sU": d = 3.4
	if str(ports.get("modo", "")) == "all":
		d += 2.8
	elif str(ports.get("modo", "")) == "lista":
		d += min(1.8, float((ports.get("valores", []) as Array).size()) * 0.05)
	if sv: d += 0.8
	if o: d += 0.7
	if sc: d += 0.5
	match timing:
		"-T2": d *= 1.35
		"-T4": d *= 0.75
	return clampf(d, 0.8, 8.0)

static func _calcular_ruido(scan: String, ports: Dictionary, sv: bool, o: bool, sc: bool, timing: String, objetivo: String, nivel: NivelNmapLibraryStealthData) -> int:
	var ruido := 0
	match scan:
		"-sn": ruido += 4
		"-sS": ruido += 10
		"-sT": ruido += 16
		"-sU": ruido += 18
	if str(ports.get("modo", "")) == "all":
		ruido += 28
	elif str(ports.get("modo", "")) == "lista":
		var n := (ports.get("valores", []) as Array).size()
		ruido += 4 if n <= 4 else 10 if n <= 20 else 18
	if sv: ruido += 8
	if o: ruido += 10
	if sc: ruido += 6
	if sv and o and sc:
		ruido += 8 # -A perfil agresivo
	match timing:
		"-T2": ruido -= 8
		"-T4": ruido += 14
	if _es_subred(objetivo, nivel) and scan != "-sn":
		ruido += 20
	return maxi(0, ruido)

static func _profundidad(scan: String, sv: bool, o: bool, sc: bool) -> String:
	if scan == "-sn":
		return "descubrimiento"
	var score := 0
	if sv: score += 2
	if o: score += 1
	if sc: score += 1
	if score == 0:
		return "puertos"
	if score <= 2:
		return "servicios"
	return "huella profunda"
