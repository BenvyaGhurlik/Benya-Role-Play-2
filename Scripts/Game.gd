extends Node2D

const PORT = 9999
const PLAYER_SCENE = preload("res://Scenes/Player.tscn")

var player_names = {}
var typing_players = {}
var afk_players = {} 
var player_descriptions = {} # НОВАЯ ПЕРЕМЕННАЯ ДЛЯ ОПИСАНИЙ

# --- СИСТЕМА ID ---
var id_map = {} 
var short_id_to_peer = {} 
var available_ids = range(0, 100) 

# --- МЕХАНИКА ДЕЙСТВИЙ ---
var idle_actions = [
	"поправил перышко на крыле",
	"нервно оглянулся по сторонам",
	"издал короткий любопытный писк",
	"тихо переступил с лапки на лапку",
	"глубоко вздохнул и нахохлился",
	"прищурился, глядя вдаль на горизонт",
	"слегка расправил крылья, чтобы размять их",
	"забавно дернул головой, прислушиваясь к звукам",
	"коротко щелкнул клювом, будто что-то вспомнив",
	"неуклюже подпрыгнул на месте",
	"замер, уставившись в одну точку с серьезным видом"
]

@onready var chat_log = $CanvasLayer/Chat/VBoxContainer/ChatLog
@onready var chat_input = $CanvasLayer/Chat/VBoxContainer/ChatInput
@onready var typing_label = $CanvasLayer/Chat/TypingLabel

func _ready():
	multiplayer.peer_connected.connect(_peer_connected)
	multiplayer.peer_disconnected.connect(_peer_disconnected)
	multiplayer.server_disconnected.connect(_server_disconnected)
	
	chat_input.text_submitted.connect(_on_chat_input_submitted)
	chat_input.text_changed.connect(_on_chat_input_changed)

	if multiplayer.is_server():
		start_idle_timer()

func _on_chat_input_changed(text: String):
	set_typing_status.rpc_id(1, PlayerData.nickname, text.length() > 0)

# --- ЛОГИКА АВТО-ДЕЙСТВИЙ ---
func start_idle_timer():
	while true:
		await get_tree().create_timer(300.0).timeout 
		trigger_random_idle_action()

func trigger_random_idle_action():
	if player_names.is_empty(): return
	var random_peer_id = player_names.keys().pick_random()
	var short_id = id_map.get(random_peer_id)
	var nickname = player_names[random_peer_id]
	var action = idle_actions.pick_random()
	send_message.rpc("СИСТЕМА", "/me " + action + " (( [" + str(short_id) + "] " + nickname + " ))")

# --- СЕРВЕРНАЯ ЛОГИКА ---
func _peer_connected(id):
	if multiplayer.is_server():
		var new_id = available_ids.pop_front()
		id_map[id] = new_id
		short_id_to_peer[new_id] = id
		send_system_message.rpc("Игрок [ID:" + str(new_id) + "] подключился.")

func _peer_disconnected(id):
	if multiplayer.is_server():
		var short_id = id_map.get(id)
		if short_id != null:
			available_ids.append(short_id)
			available_ids.sort()
			id_map.erase(id)
			short_id_to_peer.erase(short_id)
		
		typing_players.erase(player_names.get(id))
		player_descriptions.erase(id) # Очищаем описание
		update_typing_ui.rpc(typing_players.keys())
		afk_players.erase(id)
		player_names.erase(id)
		
		if $Players.has_node(str(id)): $Players.get_node(str(id)).queue_free()
		update_players.rpc(player_names)
		send_system_message.rpc("Игрок покинул сервер.")

# --- ОСНОВНАЯ ЛОГИКА ---
func create_server():
	var peer = ENetMultiplayerPeer.new()
	peer.create_server(PORT)
	multiplayer.multiplayer_peer = peer
	var my_id = multiplayer.get_unique_id()
	player_names[my_id] = PlayerData.nickname
	id_map[my_id] = 0 
	short_id_to_peer[0] = my_id
	spawn_player(my_id, PlayerData.nickname)

func join_server(ip):
	var peer = ENetMultiplayerPeer.new()
	peer.create_client(ip, PORT)
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(_connected_to_server)

func _connected_to_server():
	send_nickname.rpc_id(1, PlayerData.nickname)

func _server_disconnected():
	chat_log.append_text("[color=red]Соединение с сервером потеряно.[/color]\n")
	for child in $Players.get_children(): child.queue_free()
	player_names.clear()

@rpc("any_peer")
func send_nickname(nickname):
	if !multiplayer.is_server(): return
	var sender_id = multiplayer.get_remote_sender_id()
	player_names[sender_id] = nickname
	spawn_player(sender_id, nickname)
	update_players.rpc(player_names)

func spawn_player(id, nickname):
	if $Players.has_node(str(id)): return
	var player = PLAYER_SCENE.instantiate()
	player.name = str(id)
	$Players.add_child(player)
	player.set_nickname(nickname)

@rpc("authority", "call_local")
func update_players(names):
	player_names = names
	for id in names:
		if !$Players.has_node(str(id)):
			var player = PLAYER_SCENE.instantiate()
			player.name = str(id)
			$Players.add_child(player)
		$Players.get_node(str(id)).set_nickname(names[id])
	for child in $Players.get_children():
		if !names.has(int(child.name)): child.queue_free()

@rpc("authority", "call_local")
func send_system_message(text: String):
	chat_log.append_text("[color=gray]" + text + "[/color]\n")

func _on_chat_input_submitted(text: String):
	var clean_text = text.strip_edges()
	if clean_text.is_empty(): return
	set_typing_status.rpc_id(1, PlayerData.nickname, false)
	send_message.rpc(PlayerData.nickname, clean_text)
	chat_input.text = ""
	chat_input.release_focus()

# --- ЛОГИКА СООБЩЕНИЙ И КОМАНД ---
@rpc("any_peer", "call_local")
func send_message(sender_name: String, message_text: String):
	var sender_id = multiplayer.get_remote_sender_id()
	if sender_id == 0: sender_id = 1
	
	var short_id = id_map.get(sender_id, "Admin")
	var display_name = "[" + str(short_id) + "] " + sender_name
	
	if message_text.begins_with("/setdesc "):
		var desc = message_text.trim_prefix("/setdesc ")
		player_descriptions[sender_id] = desc
		send_error_to_player.rpc_id(sender_id, "Ваше описание обновлено!")
		
	elif message_text.begins_with("/inspect "):
		var target_id_str = message_text.trim_prefix("/inspect ").strip_edges()
		if target_id_str.is_valid_int():
			var target_short_id = int(target_id_str)
			var target_peer_id = short_id_to_peer.get(target_short_id)
			if target_peer_id != null and player_descriptions.has(target_peer_id):
				chat_log.append_text("[color=yellow]О персонаже [" + str(target_short_id) + "]: " + player_descriptions[target_peer_id] + "[/color]\n")
			else:
				send_error_to_player.rpc_id(sender_id, "Игрок не найден или не задал описание.")
				
	elif message_text.begins_with("/me "):
		var action = message_text.trim_prefix("/me ")
		chat_log.append_text("[color=#C080FF][i]* " + display_name + " " + action + "[/i][/color]\n")
	elif message_text.begins_with("/do "):
		var action = message_text.trim_prefix("/do ")
		chat_log.append_text("[color=#66CCFF][b]* " + action + " (( " + display_name + " ))[/b][/color]\n")
	elif message_text.begins_with("/afk"):
		var is_now_afk = !afk_players.get(sender_id, false)
		afk_players[sender_id] = is_now_afk
		update_afk_visual.rpc(sender_id, is_now_afk)
	elif message_text.begins_with("/"):
		send_error_to_player.rpc_id(sender_id, "Ошибка: такой команды не существует.")
	else:
		chat_log.append_text(display_name + ": " + message_text + "\n")

# --- ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ ---
@rpc("any_peer", "call_local")
func set_typing_status(nickname: String, is_typing: bool):
	if is_typing: typing_players[nickname] = true
	else: typing_players.erase(nickname)
	update_typing_ui.rpc(typing_players.keys())

@rpc("authority", "call_local")
func update_typing_ui(players_list: Array):
	if players_list.is_empty(): typing_label.text = ""
	elif players_list.size() == 1: typing_label.text = players_list[0] + " печатает..."
	else: typing_label.text = "Несколько человек печатают..."

@rpc("authority", "call_local")
func update_afk_visual(player_id: int, is_afk: bool):
	if $Players.has_node(str(player_id)):
		$Players.get_node(str(player_id)).set_afk_status(is_afk)

@rpc("authority", "call_local")
func send_error_to_player(error_text: String):
	chat_log.append_text("[color=red]" + error_text + "[/color]\n")
