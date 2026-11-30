# SaveData.gd
class_name SaveData
extends Resource

# --- DATOS DEL JUGADOR ---
@export var player_name: String = ""
@export var player_lastname: String = ""
@export var player_pnf: String = "" # informatica, electronica, etc.
@export var player_role: String = "" # novato, estudiante, ciberexperto
@export var player_avatar_path: String = "" # Ruta local del archivo de imagen cargado

# --- PROGRESO GLOBAL ---
@export var current_level: int = 1
@export var unlocked_minigames: Array[String] = ["configuracion_cables"]
@export var high_scores: Dictionary = {}

@export var minigames_progreso: Dictionary = {
	"configuracion_cables": {
		"max_level_unlocked": 1,
		"high_scores": {},
		"completed_levels": {}
	},
	"phishing": {
		"max_level_unlocked": 1,
		"high_scores": {},
		"completed_levels": {}
	},
	"nmap_library_stealth": {
		"max_level_unlocked": 1,
		"high_scores": {},
		"completed_levels": {}
	},
	"bullet_dodge": {
		"max_level_unlocked": 1,
		"high_scores": {},
		"completed_levels": {}
	},
	"access_control": {
		"max_level_unlocked": 1,
		"high_scores": {},
		"completed_levels": {}
	},
	"log_stream": {
		"max_level_unlocked": 1,
		"high_scores": {},
		"completed_levels": {}
	},
	"infrastructure_rush": {
		"max_level_unlocked": 1,
		"high_scores": {},
		"completed_levels": {}
	},
	"soc_td_3d": {
		"max_level_unlocked": 1,
		"high_scores": {},
		"completed_levels": {}
	},
	"web_audit_lab": {
		"max_level_unlocked": 1,
		"high_scores": {},
		"completed_levels": {}
	},
	"pathfinder_lab": {
		"max_level_unlocked": 1,
		"high_scores": {},
		"completed_levels": {}
	}
}
