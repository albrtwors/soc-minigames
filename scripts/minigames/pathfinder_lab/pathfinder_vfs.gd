extends RefCounted
class_name PathfinderVFS

const PERMISO_LECTURA := 4
const PERMISO_TOTAL := 7

var _nodos: Dictionary = {}
var actual: String = "/"
var mostrar_ocultos: bool = false

func inicializar(data: PathfinderLevelData) -> void:
	_nodos.clear()
	_crear_nodo("/", "directorio", "", "", false, false, PERMISO_TOTAL)
	if data != null:
		for entrada in data.vfs_nodos:
			if entrada != null:
				_registrar_entrada(entrada)
		if es_directorio(data.inicio_ruta):
			actual = data.inicio_ruta
		else:
			actual = "/"
	else:
		actual = "/"

func _registrar_entrada(entrada: PathfinderVFSNodeData) -> void:
	var ruta := _normalizar_ruta(entrada.ruta)
	if ruta.is_empty():
		return
	_asegurar_directorio(_padre(ruta))
	var nodo: Dictionary = _nodos.get(ruta, {})
	if nodo.is_empty():
		nodo = _crear_nodo(ruta, entrada.tipo, entrada.contenido, entrada.enlace, entrada.oculto, entrada.bloqueado, entrada.permiso)
		return
	nodo["tipo"] = entrada.tipo
	nodo["oculto"] = entrada.oculto
	nodo["bloqueado"] = entrada.bloqueado
	nodo["permiso"] = entrada.permiso
	nodo["enlace"] = entrada.enlace
	if entrada.tipo == "archivo":
		nodo["contenido"] = entrada.contenido
	elif entrada.tipo == "enlace":
		nodo["contenido"] = {}
	if ruta != "/":
		var padre: Dictionary = _nodos.get(_padre(ruta), {})
		if not padre.is_empty():
			padre["contenido"][str(nodo.get("nombre", _nombre(ruta)))] = nodo

func _crear_nodo(ruta: String, tipo_nodo: String, contenido: String, enlace: String, oculto: bool, bloqueado: bool, permiso: int) -> Dictionary:
	var contenido_nodo: Variant = {}
	if tipo_nodo == "archivo":
		contenido_nodo = contenido
	var nodo: Dictionary = {
		"ruta": ruta,
		"nombre": _nombre(ruta),
		"tipo": tipo_nodo,
		"contenido": contenido_nodo,
		"permiso": permiso,
		"oculto": oculto,
		"enlace": enlace,
		"bloqueado": bloqueado
	}
	_nodos[ruta] = nodo
	if ruta != "/":
		var padre: Dictionary = _nodos.get(_padre(ruta), {})
		if not padre.is_empty():
			padre["contenido"][str(nodo["nombre"])] = nodo
	return nodo

func _asegurar_directorio(ruta: String) -> void:
	if ruta.is_empty() or _nodos.has(ruta):
		return
	_asegurar_directorio(_padre(ruta))
	_crear_nodo(ruta, "directorio", "", "", false, false, PERMISO_TOTAL)

func _normalizar_ruta(ruta: String) -> String:
	var texto := ruta.strip_edges()
	if texto.is_empty():
		return ""
	if not texto.begins_with("/"):
		texto = "/" + texto
	var pila := PackedStringArray()
	for parte in texto.split("/", false):
		if parte == "" or parte == ".":
			continue
		if parte == "..":
			if not pila.is_empty():
				pila.remove_at(pila.size() - 1)
			continue
		pila.append(parte)
	if pila.is_empty():
		return "/"
	return "/" + "/".join(pila)

func _nombre(ruta: String) -> String:
	if ruta == "/":
		return ""
	return ruta.get_file()

func _padre(ruta: String) -> String:
	if ruta == "/" or ruta.is_empty():
		return "/"
	var texto := ruta.trim_prefix("/")
	var indice := texto.rfind("/")
	if indice <= 0:
		return "/"
	return "/" + texto.substr(0, indice)

func resolver(ruta: String, base: String = "/") -> String:
	var texto := ruta if ruta.begins_with("/") else base.path_join(ruta)
	var pendientes := PackedStringArray()
	for parte in texto.split("/", false):
		if parte == "" or parte == ".":
			continue
		if parte == "..":
			if not pendientes.is_empty():
				pendientes.remove_at(pendientes.size() - 1)
			continue
		pendientes.append(parte)
	var ruta_actual := "/"
	var indice := 0
	var guarda := 0
	while indice < pendientes.size():
		var nodo: Dictionary = _nodos.get(ruta_actual, {})
		if nodo.get("tipo") == "enlace":
			var destino := resolver(str(nodo.get("enlace", "")), _padre(ruta_actual))
			if destino.is_empty():
				return ""
			ruta_actual = destino
			guarda += 1
			if guarda > 64:
				return ""
			continue
		var hijo: Dictionary = nodo.get("contenido", {}).get(pendientes[indice], {})
		if hijo.is_empty():
			return ""
		ruta_actual = str(hijo.get("ruta", ""))
		indice += 1
		guarda += 1
		if guarda > 64:
			return ""
	var guarda_enlace := 0
	while _nodos.get(ruta_actual, {}).get("tipo") == "enlace":
		var nodo_enlace: Dictionary = _nodos[ruta_actual]
		ruta_actual = resolver(str(nodo_enlace.get("enlace", "")), _padre(ruta_actual))
		guarda_enlace += 1
		if ruta_actual.is_empty() or guarda_enlace > 32:
			return ""
	return ruta_actual

func obtener(ruta: String) -> Dictionary:
	return _nodos.get(ruta, {})

func existe(ruta: String) -> bool:
	return _nodos.has(ruta)

func tipo(ruta: String) -> String:
	return str(_nodos.get(ruta, {}).get("tipo", ""))

func listar(ruta: String) -> Array:
	var nodo: Dictionary = _nodos.get(ruta, {})
	var resultado: Array = []
	for nombre in nodo.get("contenido", {}).keys():
		var hijo: Dictionary = nodo.get("contenido", {})[nombre]
		if bool(hijo.get("oculto", false)) and not mostrar_ocultos:
			continue
		resultado.append(str(nombre))
	resultado.sort()
	return resultado

func leer(ruta: String) -> String:
	var nodo: Dictionary = _nodos.get(ruta, {})
	if nodo.get("tipo") == "archivo":
		return str(nodo.get("contenido", ""))
	return "cat: %s: Is a directory" % ruta

func cambiar(ruta: String) -> bool:
	var nuevo := resolver(ruta, actual)
	if nuevo.is_empty():
		return false
	if not es_directorio(nuevo):
		return false
	if not puede_entrar(nuevo):
		return false
	actual = nuevo
	return true

func es_directorio(ruta: String) -> bool:
	return _nodos.get(ruta, {}).get("tipo") == "directorio"

func es_oculto(ruta: String) -> bool:
	return bool(_nodos.get(ruta, {}).get("oculto", false))

func tiene_permiso(ruta: String) -> bool:
	var nodo: Dictionary = _nodos.get(ruta, {})
	if bool(nodo.get("bloqueado", false)):
		return false
	return (int(nodo.get("permiso", PERMISO_TOTAL)) & PERMISO_LECTURA) != 0

func puede_entrar(ruta: String) -> bool:
	return es_directorio(ruta) and tiene_permiso(ruta)

func cambiar_permiso(ruta: String, lectura: bool) -> bool:
	var nodo: Dictionary = _nodos.get(ruta, {})
	if nodo.is_empty():
		return false
	if lectura:
		nodo["permiso"] = int(nodo.get("permiso", 0)) | PERMISO_LECTURA
		nodo["bloqueado"] = false
	else:
		nodo["permiso"] = int(nodo.get("permiso", PERMISO_TOTAL)) & ~PERMISO_LECTURA
	return true

func revelar(ruta: String, visible: bool = true) -> bool:
	var nodo: Dictionary = _nodos.get(ruta, {})
	if nodo.is_empty():
		return false
	nodo["oculto"] = not visible
	return true
