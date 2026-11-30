# res://scenes/ui/menus/minigame_frame/level_button.gd
extends Button

signal nivel_seleccionado(datos: NivelBaseData)

@export var icono_tutorial: Texture2D
@export var icono_arcade: Texture2D

@onready var icon_type: TextureRect = $MarginContainer/HBoxContainer/IconType
@onready var lbl_titulo: Label = $MarginContainer/HBoxContainer/InfoVBox/LblTitulo
@onready var lbl_mejor: Label = get_node_or_null("MarginContainer/HBoxContainer/InfoVBox/LblMejor") as Label

var data_nivel: NivelBaseData

func setup(data: NivelBaseData, minigame_id: String = "", level_index: int = -1) -> void:
	data_nivel = data
	lbl_titulo.text = data.titulo_ui 
	
	if data is NivelTutorialData:
		modulate = Color.CYAN
		if icono_tutorial: icon_type.texture = icono_tutorial
	elif data is NivelArcadeData:
		modulate = Color.WHITE
		if icono_arcade: icon_type.texture = icono_arcade

	_actualizar_mejor(minigame_id, level_index)

func _actualizar_mejor(minigame_id: String, level_index: int) -> void:
	if lbl_mejor == null:
		return
	if minigame_id.is_empty() or level_index < 0 or data_nivel == null:
		lbl_mejor.text = ""
		return

	var id_nivel := str(data_nivel.get("id_nivel"))
	var mejor := GameManager.get_level_best_score(minigame_id, id_nivel, level_index)
	var completado := GameManager.is_level_completed(minigame_id, id_nivel, level_index)
	if mejor > 0:
		lbl_mejor.text = ("OK " if completado else "") + "%d PTS" % mejor
	elif completado:
		lbl_mejor.text = "COMPLETADO"
	else:
		lbl_mejor.text = "SIN REGISTRO"

func _pressed() -> void:
	if data_nivel:
		nivel_seleccionado.emit(data_nivel)
