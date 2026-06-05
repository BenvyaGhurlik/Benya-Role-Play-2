extends Control

@onready var nick_input = $CenterContainer/VBoxContainer/NickInput
@onready var ip_input = $CenterContainer/VBoxContainer/IPInput

func _ready():

	$CenterContainer/VBoxContainer/HostButton.pressed.connect(host_game)

	$CenterContainer/VBoxContainer/JoinButton.pressed.connect(join_game)

func host_game():

	PlayerData.nickname = nick_input.text.strip_edges()

	if PlayerData.nickname.is_empty():
		PlayerData.nickname = "Игрок"

	var game = load("res://Scenes/Game.tscn").instantiate()

	get_tree().root.add_child(game)

	game.create_server()

	queue_free()

func join_game():

	PlayerData.nickname = nick_input.text.strip_edges()

	if PlayerData.nickname.is_empty():
		PlayerData.nickname = "Игрок"

	var game = load("res://Scenes/Game.tscn").instantiate()

	get_tree().root.add_child(game)

	game.join_server(ip_input.text)

	queue_free()
