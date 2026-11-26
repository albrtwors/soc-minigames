# res://scripts/data/nivel_topologia_data.gd
extends NivelArcadeData
class_name NivelTopologiaData

enum FaseMinijuego { TOPOLOGIA = 0, BASTIONADO = 1, INTEGRADO = 2 }

@export_group("Configuración Infrastructure Rush")
## Fase del nivel: 0 = Topología pura, 1 = Bastionado puro, 2 = Integrado.
@export var fase: int = FaseMinijuego.INTEGRADO

@export_subgroup("Topología")
## Definición de dispositivos de la red. Estructura de cada elemento:
## {
##   "id": String (Ej: "router_edge"),
##   "nombre": String (Ej: "ROUTER EDGE"),
##   "tipo": String ("router" | "switch" | "firewall" | "servidor" | "bastion"),
##   "x": float, "z": float (posición sobre la mesa),
##   "modelo_3d": String opcional (ruta .tscn del modelo a instanciar;
##     si se omite o falla la carga, se usa la caja procedural por defecto),
##   "directivas": [ { "id": String, "etiqueta": String, "correcta": bool, "estado": bool } ]
## }
## "correcta" define el estado esperado (bastionado); "estado" es el estado inicial.
@export var dispositivos: Array[Dictionary] = []

## NOTA: "conexiones_requeridas" y "nodos_disponibles" se heredan de NivelArcadeData.
## Estructura de cada conexión: { "origen": String, "destino": String, "etiqueta": String }

@export_subgroup("Puntuación")
@export var puntos_cable_correcto: int = 200
@export var puntos_nodo_perfecto: int = 150
@export var puntos_bonus_por_segundo: int = 10
@export var penalizacion_segmentacion: int = 100
@export var penalizacion_test: int = 150

@export_subgroup("Auditoría")
## Número máximo de auditorías (LANZAR TEST) antes de perder. Al llegar a 0 -> derrota.
@export var intentos_test: int = 3
## Velocidad de los paquetes de test (unidades por segundo).
@export var velocidad_test: float = 2.0

func obtener_dispositivo(id: String) -> Dictionary:
	for def in dispositivos:
		if str(def.get("id", "")) == id:
			return def
	return {}

func rol_dispositivo(id: String) -> String:
	return str(obtener_dispositivo(id).get("rol", ""))

func conexion_para(origen: String, destino: String) -> Dictionary:
	for req in conexiones_requeridas:
		var o := str(req.get("origen", ""))
		var d := str(req.get("destino", ""))
		if o.is_empty() or d.is_empty():
			continue
		if o == origen and d == destino:
			var copia := req.duplicate(true)
			copia["_invertida"] = false
			return copia
		if bool(req.get("bidireccional", true)) and o == destino and d == origen:
			var inversa := req.duplicate(true)
			inversa["_invertida"] = true
			return inversa
	return {}

func conexion_inversa_dirigida(origen: String, destino: String) -> Dictionary:
	for req in conexiones_requeridas:
		if bool(req.get("bidireccional", true)):
			continue
		if str(req.get("origen", "")) == destino and str(req.get("destino", "")) == origen:
			return req.duplicate(true)
	return {}

func conexiones_de_dispositivo(id: String) -> Array[Dictionary]:
	var resultado: Array[Dictionary] = []
	for req in conexiones_requeridas:
		if str(req.get("origen", "")) == id or str(req.get("destino", "")) == id:
			resultado.append(req)
	return resultado

func etiqueta_conexion(req: Dictionary) -> String:
	var etiqueta := str(req.get("etiqueta", ""))
	if not etiqueta.is_empty():
		return etiqueta
	var o := _nombre_corto(str(req.get("origen", "")))
	var d := _nombre_corto(str(req.get("destino", "")))
	return "%s→%s" % [o, d]

func _nombre_corto(id: String) -> String:
	var nombre := str(obtener_dispositivo(id).get("nombre", id))
	var partes := nombre.split(" ", false)
	if partes.is_empty():
		return id
	return str(partes[0])
