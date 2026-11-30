# Main.gd (Asociado al nodo raíz "Main")
extends Node

var partida_actual: SaveData
var current_slot: int = 0

func _ready() -> void:
	EventBus.game_loaded.connect(_on_game_loaded)
	EventBus.minigame_completed.connect(_on_minigame_completed)
	

func _on_game_loaded(save_data: SaveData, slot_id: int) -> void:
	partida_actual = save_data
	current_slot = slot_id
	print("Partida cargada (slot ", slot_id, "). Jugador: ", partida_actual.player_name, " ", partida_actual.player_lastname)

	var main_ui = get_node_or_null("MainUI")
	if main_ui and main_ui.has_node("MinigameMenu"):
		var minigame_menu = main_ui.get_node("MinigameMenu")
		if minigame_menu.has_method("actualizar_progreso_visual"):
			minigame_menu.actualizar_progreso_visual(partida_actual)

func _on_minigame_completed(minigame_id: String, level_id: String, level_index: int, score: int, success: bool) -> void:
	if not partida_actual:
		return

	if not partida_actual.minigames_progreso.has(minigame_id):
		partida_actual.minigames_progreso[minigame_id] = {
			"max_level_unlocked": 1,
			"high_scores": {},
			"completed_levels": {}
		}

	var progreso = partida_actual.minigames_progreso[minigame_id]
	if not progreso.has("completed_levels"):
		progreso["completed_levels"] = {}
	var scores = progreso.get("high_scores", {})
	var completados = progreso.get("completed_levels", {})

	var id_nivel := level_id
	if id_nivel.is_empty():
		id_nivel = GameManager.get_level_id(minigame_id, level_index)

	var mejor_anterior := 0
	var clave_legacy := str(level_index)
	for clave in [id_nivel, clave_legacy]:
		if scores.has(clave) and scores[clave] is int:
			mejor_anterior = maxi(mejor_anterior, int(scores[clave]))
	scores[id_nivel] = maxi(mejor_anterior, score)
	if scores.has(clave_legacy) and clave_legacy != id_nivel:
		scores.erase(clave_legacy)

	if success:
		completados[id_nivel] = true
		var siguiente_nivel := level_index + 1
		if siguiente_nivel > int(progreso.get("max_level_unlocked", 1)):
			progreso["max_level_unlocked"] = siguiente_nivel

	progreso["high_scores"] = scores
	progreso["completed_levels"] = completados

	EventBus.save_requested.emit(partida_actual, current_slot)
