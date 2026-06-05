extends CharacterBody2D

const SPEED = 250.0

@onready var name_label = $NameLabel
@onready var status_label = $StatusLabel 

var player_name := "Игрок"

func _enter_tree():
	set_multiplayer_authority(name.to_int())

func _ready():
	name_label.text = player_name

func set_nickname(new_name):
	player_name = new_name

	if is_node_ready():
		name_label.text = player_name

func _physics_process(delta):

	if !is_multiplayer_authority():
		return

	var dir = Input.get_vector(
		"ui_left",
		"ui_right",
		"ui_up",
		"ui_down"
	)

	velocity = dir * SPEED

	move_and_slide()

# Добавь эту функцию в конец скрипта
func set_afk_status(is_afk: bool):
	if status_label:
		status_label.visible = is_afk
