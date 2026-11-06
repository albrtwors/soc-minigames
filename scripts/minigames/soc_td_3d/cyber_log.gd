# res://scripts/minigames/soc_td_3d/cyber_log.gd
# ============================================================
# SYS.LOG — ventana de logs estilo tech/cyber
# ============================================================
# Panel que muestra en tiempo real lo que sucede a nivel técnico
# del juego: aparición de amenazas, colocación de defensas, disparos,
# eliminaciones, cruce de perímetro, etc.
#
# ESTRUCTURA ESPERADA (hud_soc_td.tscn):
#   PanelLog (PanelContainer)     <- este script
#   └── VBoxLog (VBoxContainer)
#       ├── LblLogTitulo (Label)      <- "SYS.LOG"
#       └── LblLog (RichTextLabel)    <- líneas del log (bbcode)
#
# CONVENIO DE TIPOS (colores):
#   amenaza   -> rojo/rosa   (apareció un threat)
#   defensa   -> cian        (se colocó una defensa)
#   ataque    -> naranja     (un disparo impacta / honeypot)
#   muerte    -> magenta     (amenaza eliminada / defensa destruida)
#   sistema   -> verde       (arranque, detención, perímetro)
#   puntos    -> amarillo    (ingresos / gastos / premios)
#   info      -> gris claro  (mensajes genéricos)
#
# CÓMO SE USA (desde el HUD o el controlador):
#   cyber_log.loguear("amenaza", "401 UNAUTHORIZED: botnet detectada")
#   cyber_log.loguear("defensa", "FIREWALL desplegado en carril 2")
extends PanelContainer
class_name CyberLog

## Colores por tipo de evento.
const COLOR_AMENAZA := Color(1.0, 0.35, 0.45)
const COLOR_DEFENSA := Color(0.41, 0.85, 0.87)
const COLOR_ATAQUE := Color(1.0, 0.6, 0.2)
const COLOR_MUERTE := Color(1.0, 0.45, 0.9)
const COLOR_SISTEMA := Color(0.35, 0.9, 0.5)
const COLOR_PUNTOS := Color(1.0, 0.85, 0.35)
const COLOR_INFO := Color(0.65, 0.72, 0.78)
const COLOR_HORA := Color(0.4, 0.95, 1.0, 0.85)

## Prefixos cortos para cada tipo (len 3, terminal).
const PREFIJO := {
	"amenaza": "THR",
	"defensa": "DEP",
	"ataque": "ATK",
	"muerte": "KIL",
	"sistema": "SYS",
	"puntos": "INF",
	"info": "INF",
}

## Máximo de líneas visibles antes de descartar las más antiguas.
@export var max_lineas: int = 7

@onready var lbl_log: RichTextLabel = _get_lbl_log_node()

var _hora_inicio: float = 0.0


func _ready() -> void:
	if lbl_log:
		lbl_log.bbcode_enabled = true
		lbl_log.scroll_following = true


func _get_lbl_log_node() -> RichTextLabel:
	if lbl_log:
		return lbl_log
	for child in get_children():
		var lbl := child.find_child("LblLog", true, false) as RichTextLabel
		if lbl:
			return lbl
	return null


## Inicializa el log al empezar una partida (limpia y marca el comienzo).
func iniciar(tiempo_juego: float = 0.0) -> void:
	_hora_inicio = tiempo_juego
	if lbl_log:
		lbl_log.clear()
	_loguear("sistema", "INICIALIZACION DE SISTEMA OK")


## Fuerza la primera línea del log (tipo amenaza/defensa/sistema/...) con
## su timestamp. Convenio público.
func loguear(tipo: String, mensaje: String) -> void:
	_loguear(tipo, mensaje)


func _loguear(tipo: String, mensaje: String) -> void:
	if not is_inside_tree():
		return
	if lbl_log == null:
		lbl_log = _get_lbl_log_node()
	if lbl_log == null:
		return

	var color := _color_tipo(tipo)
	var prefijo: String = str(PREFIJO.get(tipo, "INF"))
	var hora := _timestamp()

	# BBcode: [timestamp] [TIPO] mensaje
	var linea := "[color=#%s]%s[/color] [color=#%s]%s[/color] %s" % [
		COLOR_HORA.to_html(false),
		hora,
		color.to_html(false),
		"%s" % prefijo,
		mensaje,
	]

	lbl_log.append_text(linea)
	lbl_log.append_text("\n")

	# Mantiene la cola acotada para no desbordar la memoria.
	var lineas_count := lbl_log.get_line_count()
	if lineas_count > max_lineas * 2:
		_recortar_viejas(max_lineas)


func _recortar_viejas(conservar: int) -> void:
	if not lbl_log:
		return
	var texto := lbl_log.text
	var lineas := texto.split("\n", false)
	if lineas.size() <= conservar:
		return
	var mantenido: String = "\n".join(lineas.slice(lineas.size() - conservar))
	lbl_log.text = mantenido
	lbl_log.scroll_to_line(lbl_log.get_line_count())


func _timestamp() -> String:
	var t := maxf(0.0, Time.get_ticks_msec() / 1000.0 - _hora_inicio)
	var min_t := int(t / 60.0)
	var seg := int(t) % 60
	return "%02d:%02d" % [min_t, seg]


func _color_tipo(tipo: String) -> Color:
	match tipo:
		"amenaza": return COLOR_AMENAZA
		"defensa": return COLOR_DEFENSA
		"ataque": return COLOR_ATAQUE
		"muerte": return COLOR_MUERTE
		"sistema": return COLOR_SISTEMA
		"puntos": return COLOR_PUNTOS
		_: return COLOR_INFO
