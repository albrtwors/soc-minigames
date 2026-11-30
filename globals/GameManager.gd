# GameManager.gd (Autoload global)
extends Node

const SLOT_COUNT := 3
const SAVE_DIR := "user://"
const SAVE_PREFIX := "soc_save_slot_"
const SAVE_EXT := ".tres"

const LEVEL_PATHS: Dictionary = {
	"configuracion_cables": [
		"res://scripts/data/config_levels/nivel_1.tres",
		"res://scripts/data/config_levels/nivel_2.tres",
		"res://scripts/data/config_levels/nivel_3.tres",
		"res://scripts/data/config_levels/nivel_4.tres",
		"res://scripts/data/config_levels/nivel_5.tres"
	],
	"phishing": [
		"res://scripts/data/phishing_levels/tutorials/phishing_arc1.tres",
		"res://scripts/data/phishing_levels/phising_arc1.tres",
		"res://scripts/data/phishing_levels/phising_arc2.tres",
		"res://scripts/data/phishing_levels/phising_arc3.tres"
	],
	"nmap_library_stealth": [
		"res://scripts/data/nmap_library_stealth_levels/tutorial_nmap_library_stealth.tres",
		"res://scripts/data/nmap_library_stealth_levels/nivel_1_recon_sala_lectura.tres",
		"res://scripts/data/nmap_library_stealth_levels/nivel_2_servicios_vigilancia.tres",
		"res://scripts/data/nmap_library_stealth_levels/nivel_3_auditoria_restringida.tres",
		"res://scripts/data/nmap_library_stealth_levels/nivel_4_silencio_perimetro.tres"
	],
	"bullet_dodge": [
		"res://scripts/data/cyber_tools_levels/tutorial_bullet_dodge.tres",
		"res://scripts/data/cyber_tools_levels/nivel_1.tres"
	],
	"access_control": [
		"res://scripts/data/access_control/tutorial_access_control.tres",
		"res://scripts/data/access_control/nivel_1.tres",
		"res://scripts/data/access_control/nivel_2.tres",
		"res://scripts/data/access_control/nivel_3.tres"
	],
	"log_stream": [
		"res://scripts/data/log_defender_levels/tutorial_log_stream.tres",
		"res://scripts/data/log_defender_levels/nivel_1.tres",
		"res://scripts/data/log_defender_levels/nivel_2.tres",
		"res://scripts/data/log_defender_levels/nivel_3.tres"
	],
	"infrastructure_rush": [
		"res://scripts/data/topologia_levels/tutorial_infrastructure_rush.tres",
		"res://scripts/data/topologia_levels/nivel_1_soho_topologia.tres",
		"res://scripts/data/topologia_levels/nivel_2_dmz_topologia.tres",
		"res://scripts/data/topologia_levels/nivel_3_campus_topologia.tres",
		"res://scripts/data/topologia_levels/nivel_4_app_db_integrado.tres",
		"res://scripts/data/topologia_levels/nivel_5_iam_siem_integrado.tres",
		"res://scripts/data/topologia_levels/nivel_6_empresa_critica_integrado.tres"
	],
	"soc_td_3d": [
		"res://scripts/data/soc_td_levels/tutorial_soc_td.tres",
		"res://scripts/data/soc_td_levels/nivel_1.tres",
		"res://scripts/data/soc_td_levels/nivel_2.tres",
		"res://scripts/data/soc_td_levels/nivel_3.tres"
	],
	"web_audit_lab": [
		"res://scripts/data/web_audit_levels/tutorial_web_audit.tres",
		"res://scripts/data/web_audit_levels/nivel_1_recon_sqli.tres",
		"res://scripts/data/web_audit_levels/nivel_2_svg_xss.tres",
		"res://scripts/data/web_audit_levels/nivel_3_privesc_suid.tres"
	],
	"pathfinder_lab": [
		"res://scripts/data/pathfinder_levels/pathfinder_lab_tutorial.tres",
		"res://scripts/data/pathfinder_levels/pathfinder_lab_nivel_1_basico.tres",
		"res://scripts/data/pathfinder_levels/pathfinder_lab_nivel_2_restricciones.tres",
		"res://scripts/data/pathfinder_levels/pathfinder_lab_nivel_3_enlace.tres",
		"res://scripts/data/pathfinder_levels/pathfinder_lab_nivel_4_permisos.tres",
		"res://scripts/data/pathfinder_levels/pathfinder_lab_nivel_5_enlaces.tres"
	]
}

var save_data: SaveData
var current_slot: int = 0

func _ready() -> void:
	EventBus.game_loaded.connect(_on_game_loaded)

func _on_game_loaded(data: SaveData, slot_id: int) -> void:
	save_data = data
	current_slot = slot_id

# --- Slot utilities ---
func _get_slot_path(slot_id: int) -> String:
	return SAVE_DIR + SAVE_PREFIX + str(slot_id) + SAVE_EXT

func slot_exists(slot_id: int) -> bool:
	return ResourceLoader.exists(_get_slot_path(slot_id))

func get_slot_info(slot_id: int) -> Dictionary:
	var path = _get_slot_path(slot_id)
	if not ResourceLoader.exists(path):
		return {"exists": false, "slot_id": slot_id}
	var save = ResourceLoader.load(path) as SaveData
	if not save:
		return {"exists": false, "slot_id": slot_id}
	return {
		"exists": true,
		"slot_id": slot_id,
		"player_name": save.player_name,
		"player_lastname": save.player_lastname,
		"player_role": save.player_role,
		"player_pnf": save.player_pnf,
		"total_score": _calc_total_score(save)
	}

func get_all_slots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in SLOT_COUNT:
		result.append(get_slot_info(i))
	return result

func _calc_total_score(save: SaveData) -> int:
	var total := 0
	for minigame_id in LEVEL_PATHS:
		var rutas: Array = LEVEL_PATHS[minigame_id]
		for i in range(rutas.size()):
			var id_nivel := get_level_id(minigame_id, i)
			total += get_level_best_score(minigame_id, id_nivel, i, save)
	return total

func get_level_paths(minigame_id: String) -> Array:
	return LEVEL_PATHS.get(minigame_id, [])

func get_level_id(minigame_id: String, level_index: int) -> String:
	var rutas: Array = LEVEL_PATHS.get(minigame_id, [])
	if level_index < 0 or level_index >= rutas.size():
		return str(level_index)
	var ruta := str(rutas[level_index])
	var recurso = ResourceLoader.load(ruta)
	if recurso == null:
		return ruta.get_file().get_basename()
	var id_nivel := str(recurso.get("id_nivel"))
	if id_nivel.is_empty():
		return ruta.get_file().get_basename()
	return id_nivel

func get_level_display_name(minigame_id: String, level_index: int) -> String:
	var rutas: Array = LEVEL_PATHS.get(minigame_id, [])
	if level_index < 0 or level_index >= rutas.size():
		return "Nivel %d" % (level_index + 1)
	var ruta := str(rutas[level_index])
	var recurso = ResourceLoader.load(ruta)
	if recurso != null:
		var titulo := str(recurso.get("titulo_ui"))
		if not titulo.is_empty():
			return titulo
	var id_nivel := get_level_id(minigame_id, level_index)
	return id_nivel.replace("_", " ").to_upper()

func get_progreso_minijuego(minigame_id: String, save: SaveData = null) -> Dictionary:
	var datos := save if save != null else save_data
	if datos == null:
		return {}
	return datos.minigames_progreso.get(minigame_id, {})

func get_level_best_score(minigame_id: String, level_id: String, level_index: int, save: SaveData = null) -> int:
	var progreso := get_progreso_minijuego(minigame_id, save)
	var scores = progreso.get("high_scores", {})
	var mejor := 0
	for clave in [level_id, str(level_index)]:
		if scores.has(clave) and scores[clave] is int:
			mejor = maxi(mejor, int(scores[clave]))
	return mejor

func is_level_completed(minigame_id: String, level_id: String, level_index: int, save: SaveData = null) -> bool:
	var progreso := get_progreso_minijuego(minigame_id, save)
	var completados = progreso.get("completed_levels", {})
	for clave in [level_id, str(level_index)]:
		if bool(completados.get(clave, false)):
			return true
	return get_level_best_score(minigame_id, level_id, level_index, save) > 0

# --- Player data accessors ---
func get_player_name() -> String:
	if not save_data:
		return "Agente"
	return save_data.player_name

func get_player_lastname() -> String:
	if not save_data:
		return "Desconocido"
	return save_data.player_lastname

func get_player_full_name() -> String:
	return get_player_name() + " " + get_player_lastname()

func get_player_pnf() -> String:
	if not save_data:
		return "N/A"
	return save_data.player_pnf

func get_player_role() -> String:
	if not save_data:
		return "Agente Novel"
	return save_data.player_role

func get_high_score(minigame_id: String) -> int:
	if not save_data:
		return 0
	var best := 0
	var rutas: Array = LEVEL_PATHS.get(minigame_id, [])
	for i in range(rutas.size()):
		best = maxi(best, get_level_best_score(minigame_id, get_level_id(minigame_id, i), i))
	return best

func get_minigame_total(minigame_id: String) -> int:
	if not save_data:
		return 0
	var total := 0
	var rutas: Array = LEVEL_PATHS.get(minigame_id, [])
	for i in range(rutas.size()):
		total += get_level_best_score(minigame_id, get_level_id(minigame_id, i), i)
	return total

func get_total_score() -> int:
	if not save_data:
		return 0
	return _calc_total_score(save_data)

func get_level_unlocked(minigame_id: String) -> int:
	if not save_data:
		return 1
	var progreso = save_data.minigames_progreso.get(minigame_id, {})
	return progreso.get("max_level_unlocked", 1)
