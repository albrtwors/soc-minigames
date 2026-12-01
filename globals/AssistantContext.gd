# AssistantContext.gd (Autoload)
# ============================================================
# Puente entre el minijuego activo y el backend Flask/Groq.
#
# MinigameFrame registra aquí el recurso .tres del nivel y la instancia
# del puzzle. Cuando el jugador envía un mensaje, este autoload:
#   1. Serializa el recurso del nivel.
#   2. Construye una solución de referencia según el tipo de minijuego.
#   3. Pide al puzzle su estado en vivo (get_assistant_state()).
#   4. Envía todo al backend, que lo usa como contexto autoritativo.
extends Node

signal contexto_cambiado(activo: bool)

const DEFAULT_API_URL := "https://soc-ai-back.vercel.app/api/chat"

const COSTOS_DEFECTO_SOC_TD := {
	"server_pdu": 40,
	"firewall": 75,
	"wall_ids": 60,
	"antivirus": 100,
	"honeypot": 75,
	"ips": 125,
}

const DESCRIPCION_AMENAZAS_SOC_TD := {
	"script_kdd": "Script kiddie: poca vida y avance moderado. Un Firewall o Antivirus temprano lo contiene.",
	"ddos_swarm": "Enjambre DDoS: mucha vida y velocidad en ráfagas. Conviene fuego sostenido o IPS/daño en área.",
	"ransomware": "Ransomware sigiloso: sin un IDS en su carril no es detectable; coloca IDS antes que torretas.",
	"apt": "APT: poca vida pero muy rápida. Necesita detección temprana y daño alto antes de que cruce.",
}

const ACCIONES_LOG := {
	0: "IGNORAR (tráfico legítimo)",
	1: "BLOQUEAR IP (fuerza bruta / abuso automatizado)",
	2: "AISLAR HOST (malware / C2 / RAT)",
}

var minigame_id: String = ""
var nivel_indice: int = 0
var nivel_path: String = ""
var nivel_data: Resource = null
var puzzle: Node = null
var activo: bool = false

var _session_id: String = ""


func _ready() -> void:
	_session_id = "soc-%d-%d" % [int(Time.get_unix_time_from_system()), randi()]


func api_url() -> String:
	var env_url := OS.get_environment("SOC_CHATBOT_URL").strip_edges()
	if not env_url.is_empty():
		return env_url
	return str(ProjectSettings.get_setting("soc/chatbot/api_url", DEFAULT_API_URL))


func registrar(p_minigame_id: String, p_indice: int, p_ruta: String, p_data: Resource, p_puzzle: Node) -> void:
	minigame_id = p_minigame_id
	nivel_indice = p_indice
	nivel_path = p_ruta
	nivel_data = p_data
	puzzle = p_puzzle
	activo = p_data != null
	contexto_cambiado.emit(activo)


func limpiar() -> void:
	var estaba_activo := activo
	minigame_id = ""
	nivel_indice = 0
	nivel_path = ""
	nivel_data = null
	puzzle = null
	activo = false
	if estaba_activo:
		contexto_cambiado.emit(false)


func construir_payload(mensaje: String, historial: Array) -> Dictionary:
	var datos := {}
	if nivel_data:
		datos = _datos_contexto(_serializar_recurso(nivel_data))

	var nivel := {
		"minigame_id": minigame_id,
		"level_index": nivel_indice,
		"level_path": nivel_path,
		"title": _titulo_nivel(datos),
		"data": datos,
		"solution": _construir_solucion(nivel_data, minigame_id),
	}

	return {
		"session_id": _session_id,
		"message": mensaje,
		"history": historial,
		"player": _datos_jugador(),
		"level": nivel,
		"state": _estado_actual(),
	}


func _datos_contexto(datos: Dictionary) -> Dictionary:
	if minigame_id == "bullet_dodge" and datos.has("banco_herramientas"):
		var limpio := datos.duplicate(true)
		limpio.erase("banco_herramientas")
		limpio["nota_contexto"] = "El banco de herramientas del recurso es legado y no se usa en esta arena de esquiva."
		return limpio
	return datos


func _titulo_nivel(datos: Dictionary) -> String:
	for clave in ["titulo_ui", "titulo", "id_nivel"]:
		if datos.has(clave) and str(datos[clave]) != "":
			return str(datos[clave])
	return minigame_id.replace("_", " ").to_upper()


func _datos_jugador() -> Dictionary:
	var gm := get_node_or_null("/root/GameManager")
	if gm and gm.has_method("get_player_full_name"):
		return {
			"nombre": gm.get_player_full_name(),
			"rol": gm.get_player_role() if gm.has_method("get_player_role") else "",
			"pnf": gm.get_player_pnf() if gm.has_method("get_player_pnf") else "",
		}
	return {}


func _estado_actual() -> Dictionary:
	var estado := {}
	if is_instance_valid(puzzle) and puzzle.has_method("get_assistant_state"):
		var resultado = puzzle.get_assistant_state()
		if resultado is Dictionary:
			estado = resultado
	if not estado.has("minijuego"):
		estado["minijuego"] = minigame_id
	if str(estado.get("minijuego", "")) == "tutorial" and minigame_id != "" and minigame_id != "tutorial":
		estado["minijuego_padre"] = minigame_id
		estado["minijuego"] = minigame_id
		estado["tipo_estado"] = "tutorial"
	return estado


# --- SERIALIZACIÓN DEL RECURSO .tres ---

func _serializar_recurso(recurso: Resource, profundidad: int = 0) -> Dictionary:
	var salida := {}
	if recurso == null:
		return salida
	if profundidad > 3:
		return {"referencia": recurso.resource_path if not recurso.resource_path.is_empty() else recurso.get_class()}
	for prop in recurso.get_property_list():
		var nombre := str(prop.get("name", ""))
		var uso := int(prop.get("usage", 0))
		if nombre.is_empty() or nombre == "script" or nombre.begins_with("_"):
			continue
		if (uso & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0:
			continue
		salida[nombre] = _serializar_valor(recurso.get(nombre), profundidad)
	return salida


func _serializar_valor(valor, profundidad: int = 0) -> Variant:
	match typeof(valor):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING:
			return valor
		TYPE_STRING_NAME:
			return str(valor)
		TYPE_ARRAY:
			var lista := []
			for item in valor:
				lista.append(_serializar_valor(item, profundidad + 1))
			return lista
		TYPE_DICTIONARY:
			var dic := {}
			for clave in valor:
				dic[str(clave)] = _serializar_valor(valor[clave], profundidad + 1)
			return dic
		TYPE_VECTOR2:
			return {"x": valor.x, "y": valor.y}
		TYPE_VECTOR2I:
			return {"x": valor.x, "y": valor.y}
		TYPE_VECTOR3:
			return {"x": valor.x, "y": valor.y, "z": valor.z}
		TYPE_VECTOR3I:
			return {"x": valor.x, "y": valor.y, "z": valor.z}
		TYPE_COLOR:
			return valor.to_html(true)
		TYPE_RECT2:
			return {"x": valor.position.x, "y": valor.position.y, "w": valor.size.x, "h": valor.size.y}
		TYPE_OBJECT:
			if valor == null:
				return null
			if valor is Resource:
				var recurso := valor as Resource
				if profundidad > 3:
					return recurso.resource_path if not recurso.resource_path.is_empty() else "<%s>" % recurso.get_class()
				var datos_recurso := _serializar_recurso(recurso, profundidad + 1)
				if not recurso.resource_path.is_empty():
					datos_recurso["resource_path"] = recurso.resource_path
				return datos_recurso
			return str(valor)
		_:
			return str(valor)


# --- SOLUCIONES POR MINIJUEGO ---

func _construir_solucion(data: Resource, p_minigame_id: String) -> Dictionary:
	if data == null:
		return {"nota": "No hay nivel cargado todavía."}
	if data is NivelTutorialData:
		return _solucion_tutorial(data, p_minigame_id)
	if p_minigame_id == "bullet_dodge":
		return _solucion_bullet_dodge(data)
	if data is NivelConfigData:
		return _solucion_configuracion(data)
	if data is NivelPhishingArcadeData:
		return _solucion_phishing(data)
	if data is NivelAccessControlData:
		return _solucion_access_control(data)
	if data is NivelLogArcadeData:
		return _solucion_logs(data)
	if data is NivelTopologiaData:
		return _solucion_topologia(data)
	if data is NivelSocTdData:
		return _solucion_soc_td(data)
	if data is NivelWebAuditData:
		return _solucion_web_audit(data)
	if data is PathfinderLevelData:
		return _solucion_pathfinder(data)
	if data is NivelNmapLibraryStealthData:
		return _solucion_nmap_library_stealth(data)
	return {
		"minijuego": p_minigame_id,
		"nota": "Sin solución específica registrada; usa los datos del nivel y el estado en vivo.",
		"datos": _serializar_recurso(data),
	}


func _solucion_tutorial(data: NivelTutorialData, p_minigame_id: String) -> Dictionary:
	return {
		"tipo": "tutorial_guiado",
		"minijuego": p_minigame_id,
		"titulo": data.titulo_ui,
		"objetivo": "Acompañar al jugador durante la teoría y explicar cómo aplicar cada regla al minijuego.",
		"paginas": _serializar_valor(data.paginas_teoria),
		"nota": "El estado en vivo indica la página actual y su texto. Responde sobre esa página y no adelantes la solución del nivel jugable.",
	}


func _solucion_bullet_dodge(data: Resource) -> Dictionary:
	return {
		"tipo": "esquiva_tactica",
		"minijuego": "bullet_dodge",
		"objetivo": "Sobrevivir el mayor tiempo posible esquivando las balas rojas que cruzan la arena.",
		"controles": "Flechas del teclado o WASD para mover la cápsula.",
		"mecanica": [
			"Las balas aparecen desde los cuatro bordes y viajan en línea recta.",
			"El jugador debe mantenerse en movimiento y evitar cada impacto.",
			"Un solo impacto termina la ronda.",
		],
		"tiempo_limite": data.get("tiempo_limite") if data != null else null,
		"nota": "El banco de herramientas del recurso es legado y no interviene en esta arena. Usa la mecánica de esquiva y el estado en vivo.",
	}


func _solucion_configuracion(data: NivelConfigData) -> Dictionary:
	return {
		"tipo": "puzzle_de_cableado",
		"objetivo": "Conectar cada origen con su destino usando el cable del color indicado.",
		"briefing_mision": data.briefing_mision,
		"conexiones_correctas": _serializar_valor(data.conexiones_requeridas),
		"nodos_disponibles": _serializar_valor(data.nodos_disponibles),
	}


func _solucion_phishing(data: NivelPhishingArcadeData) -> Dictionary:
	var items := []
	for i in range(data.items_auditoria.size()):
		var item: Dictionary = data.items_auditoria[i]
		var es_fraude := bool(item.get("es_fraude", false))
		items.append({
			"referencia": "Correo de %s con asunto '%s'" % [str(item.get("emisor", "")), str(item.get("asunto", ""))],
			"remitente_nombre": item.get("remitente_nombre", ""),
			"emisor": item.get("emisor", ""),
			"reply_to": item.get("reply_to", ""),
			"dominio_oficial": item.get("dominio_oficial", ""),
			"asunto": item.get("asunto", ""),
			"decision_correcta": "CUARENTENA o RECHAZAR" if es_fraude else "APROBAR",
			"nota_decision": "En un correo fraudulento, Cuarentena y Rechazar cuentan igual; Aprobar es un error." if es_fraude else "El correo es legítimo; Cuarentena y Rechazar son errores.",
			"es_fraude": es_fraude,
			"motivo": item.get("motivo_fraude", ""),
			"autenticacion": {
				"spf": item.get("auth_spf", "NONE"),
				"dkim": item.get("auth_dkim", "NONE"),
				"dmarc": item.get("auth_dmarc", "NONE"),
			},
			"tls_valido": item.get("ssl_valido", true),
			"enlaces": item.get("enlaces", []),
			"adjuntos": item.get("adjuntos", []),
			"senales": item.get("senales", []),
		})
	return {
		"tipo": "auditoria_de_correos",
		"objetivo": "Aprobar correos legítimos y neutralizar fraudes con Cuarentena o Rechazar, revisando remitente real, Reply-To, SPF/DKIM/DMARC, destinos de enlaces, adjuntos y señales de ingeniería social. TLS válido no demuestra legitimidad.",
		"items": items,
	}


func _solucion_access_control(data: NivelAccessControlData) -> Dictionary:
	var banco = data.get("banco_usuarios")
	var usuarios := []
	if banco is Array:
		for usuario in banco:
			if usuario is Dictionary:
				usuarios.append(_evaluar_usuario_access(usuario))
	var nota := "Las reglas pueden cambiar en cada turno. El estado en vivo 'reglas_activas' es la fuente autoritativa; la decisión de cada usuario debe recalcularse contra esas reglas."
	if usuarios.is_empty():
		nota += " ADVERTENCIA: el recurso no aportó banco_usuarios; usa solo el estado en vivo."
	return {
		"tipo": "control_de_acceso",
		"objetivo": "Permitir solo credenciales que cumplan TODAS las reglas activas del turno.",
		"nota": nota,
		"usuarios": usuarios,
	}


func _evaluar_usuario_access(usuario: Dictionary) -> Dictionary:
	var password := str(usuario.get("password", ""))
	var email := str(usuario.get("email", ""))
	var reglas: Array = usuario.get("reglas_turno", [])
	var motivos := []
	var cumple := true

	if reglas.is_empty():
		return {
			"nombre": usuario.get("nombre", ""),
			"email": email,
			"password": password,
			"campos_requeridos": usuario.get("campos_requeridos", []),
			"decision_correcta": "EVALUAR_CON_REGLAS_ACTIVAS",
			"atributos": {
				"longitud_password": password.length(),
				"tiene_caracter_especial": _password_tiene_especial(password),
				"dominio_corporativo": email.ends_with("@empresa.com"),
			},
			"evaluacion_reglas": [],
		}

	for regla in reglas:
		var tipo := int(regla.get("tipo", -1))
		var parametro = regla.get("parametro", null)
		var texto := str(regla.get("texto", ""))
		var ok := true
		match tipo:
			0:
				ok = password.length() >= int(parametro)
			1:
				ok = _password_tiene_especial(password)
			2:
				ok = email.ends_with(str(parametro))
		if not ok:
			cumple = false
		motivos.append({"regla": texto, "cumple": ok})
	return {
		"nombre": usuario.get("nombre", ""),
		"email": email,
		"password": password,
		"campos_requeridos": usuario.get("campos_requeridos", []),
		"decision_correcta": "PERMITIR" if cumple else "DENEGAR",
		"evaluacion_reglas": motivos,
	}


func _password_tiene_especial(password: String) -> bool:
	var regex := RegEx.new()
	regex.compile("[!@#$%^&*(),.?\":{}|<>]")
	return regex.search(password) != null


func _solucion_logs(data: NivelLogArcadeData) -> Dictionary:
	var logs := []
	for item in data.lista_logs:
		var respuesta := int(item.get("respuesta", 0))
		logs.append({
			"texto": item.get("texto", ""),
			"accion_correcta": ACCIONES_LOG.get(respuesta, "DESCONOCIDA"),
			"codigo_accion": respuesta,
		})
	return {
		"tipo": "triaje_de_logs",
		"objetivo": "Enviar cada log al carril correcto y aplicar IGNORAR, BLOQUEAR IP o AISLAR HOST.",
		"carriles": data.cantidad_carriles,
		"banco_de_logs": logs,
	}


func _solucion_topologia(data: NivelTopologiaData) -> Dictionary:
	var dispositivos := []
	for disp in data.dispositivos:
		var activar := []
		var desactivar := []
		for dir in disp.get("directivas", []):
			var entrada := {
				"id": dir.get("id", ""),
				"etiqueta": dir.get("etiqueta", ""),
				"estado_inicial": bool(dir.get("estado", false)),
			}
			if bool(dir.get("correcta", false)):
				activar.append(entrada)
			else:
				desactivar.append(entrada)
		dispositivos.append({
			"id": disp.get("id", ""),
			"nombre": disp.get("nombre", ""),
			"tipo": disp.get("tipo", ""),
			"directivas_a_activar": activar,
			"directivas_a_desactivar": desactivar,
		})
	return {
		"tipo": "topologia_y_bastionado",
		"objetivo": "Cablear las conexiones requeridas y dejar cada dispositivo con sus directivas correctas antes de lanzar TEST.",
		"fase": data.fase,
		"conexiones_requeridas": _serializar_valor(data.conexiones_requeridas),
		"dispositivos": dispositivos,
		"intentos_test": data.intentos_test,
		"consejo": "Cada auditoría fallida consume un intento; verifica cable Y bastionado de ambos extremos antes de lanzar TEST.",
	}


func _solucion_soc_td(data: NivelSocTdData) -> Dictionary:
	var costos := COSTOS_DEFECTO_SOC_TD.duplicate()
	for clave in data.costos_defensas:
		costos[str(clave)] = int(data.costos_defensas[clave])
	return {
		"tipo": "torre_defense_soc",
		"objetivo": "Sobrevivir el tiempo límite impidiendo que las amenazas crucen el perímetro.",
		"presupuesto_inicial": data.presupuesto_inicial,
		"duracion_segundos": data.duracion_partida,
		"tiempo_entre_amenazas": data.tiempo_entre_amenazas,
		"valor_token_uptime": data.valor_token_uptime,
		"costos_por_defensa": costos,
		"pool_amenazas": _serializar_valor(data.pool_amenazas),
		"descripcion_amenazas": DESCRIPCION_AMENAZAS_SOC_TD,
		"estrategia_recomendada": [
			"Coloca primero un Servidor PDU en un carril seguro: genera tokens que se recogen con clic y financian el resto.",
			"Alterna Firewall/Antivirus en los carriles con más tráfico; el IDS es obligatorio en carriles donde aparezcan amenazas sigilosas.",
			"Recoge cada token de uptime antes de que caduque; es ingreso gratis y evita la penalización.",
			"Usa el botón de velocidad solo cuando la economía y las defensas ya estén estables.",
		],
	}


func _solucion_nmap_library_stealth(data: NivelNmapLibraryStealthData) -> Dictionary:
	var objetivo_host := {}
	for h in data.hosts:
		for p in h.get("puertos", []):
			if bool(p.get("es_objetivo", false)):
				objetivo_host = {"ip": h.get("ip", ""), "puerto": p.get("puerto", 0), "protocolo": p.get("protocolo", "tcp"), "servicio": p.get("servicio", ""), "version": p.get("version", "")}
				break
		if not objetivo_host.is_empty():
			break
		if bool(h.get("es_objetivo", false)):
			objetivo_host = {"ip": h.get("ip", ""), "puerto": -1}
			break
	return {
		"tipo": "radar_sweeper_soc_sweep",
		"fase": data.fase,
		"objetivo": data.descripcion_objetivo if data.descripcion_objetivo != "" else data.objetivo,
		"subred": data.subred,
		"umbral_ruido_max": data.umbral_ruido_max,
		"host_objetivo": objetivo_host,
		"flag": data.flag_objetivo if data.flag_objetivo != "" else data.flag_final,
		"consejo": "Empieza con -sn sobre la subred, luego apunta a la IP descubierta con -sS/-sT/-sU y puertos acotados. Añade -sV solo cuando confirmes el puerto correcto para minimizar ruido.",
	}


func _solucion_web_audit(data: NivelWebAuditData) -> Dictionary:
	var solucion := {
		"tipo": "auditoria_web_guiada",
		"fase": int(data.fase),
		"nombre_fase": data.nombre_fase,
		"host_objetivo": data.host_objetivo,
		"briefing": data.briefing,
		"objetivo": data.objetivo,
		"pistas": _serializar_valor(data.pistas),
	}
	match int(data.fase):
		NivelWebAuditData.Fase.TUTORIAL:
			solucion["pasos_tutorial"] = _serializar_valor(data.pasos_tutorial)
		NivelWebAuditData.Fase.SQLI_DOBLE:
			solucion["pasos"] = [
				{"endpoint": data.endpoint_login, "usuario": data.usuario_objetivo, "payloads": _serializar_valor(data.payloads_login_validos)},
				{"endpoint": data.endpoint_busqueda, "parametro": data.parametro_busqueda, "payloads": _serializar_valor(data.payloads_dump_validos)},
			]
			solucion["flag"] = data.flag_sql
		NivelWebAuditData.Fase.XSS_SVG:
			solucion["pasos"] = [
				{"accion": "subir SVG al perfil", "endpoint": data.endpoint_perfil, "archivo": data.archivo_svg, "payloads": _serializar_valor(data.payloads_xss_validos)},
				{"accion": "capturar cookie del administrador", "endpoint": data.endpoint_colector, "cookie": data.cookie_admin},
				{"accion": "abrir panel con la cookie robada", "endpoint": data.endpoint_admin},
			]
			solucion["flag"] = data.flag_cookie
		NivelWebAuditData.Fase.PRIVESC_SUID:
			solucion["pasos"] = [
				{"accion": "enumera binarios SUID con LinPEAS", "lineas": _serializar_valor(data.lineas_linpeas)},
				{"accion": "explota el binario vulnerable", "binario": data.binario_vulnerable, "comandos": _serializar_valor(data.comandos_explotacion)},
			]
			solucion["flag"] = data.flag_root
	return solucion


func _solucion_pathfinder(data: PathfinderLevelData) -> Dictionary:
	var nodos := []
	for nodo in data.vfs_nodos:
		nodos.append(_serializar_valor(nodo))
	var puertas := []
	for revelacion in data.revelaciones:
		puertas.append(_serializar_valor(revelacion))
	return {
		"tipo": "exploracion_de_sistema_de_archivos",
		"fase": data.fase,
		"nombre_fase": data.nombre_fase,
		"objetivo": data.objetivo,
		"ruta_inicial": data.inicio_ruta,
		"ruta_objetivo": data.objetivo_ruta,
		"ruta_flag": data.flag_ruta,
		"pistas": _serializar_valor(data.pistas),
		"vfs_nodos": nodos,
		"revelaciones": puertas,
		"consejo": "El estado en vivo 'vfs_actual', 'directorio_actual' y 'habitacion_actual' manda sobre la ruta inicial; usa ls/cd/cat y los permisos revelados para llegar a la flag.",
	}
