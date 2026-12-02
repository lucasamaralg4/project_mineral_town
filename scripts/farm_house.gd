extends Node2D

# Farm House Interior - Harvest Moon: Friends of Mineral Town (1:1 Native Recreation)
# Manages interior spawn, TV broadcasting on wall and UI, and authentic storm door blockage.

@onready var player = $Player
@onready var walls: StaticBody2D = $Walls
@onready var door_trigger = $DoorTrigger
@onready var tv_trigger = $TVTrigger
@onready var tv_dialog = $TVDialog
@onready var tv_screen_wall: Sprite2D = $TVScreenWall
@onready var bed_trigger = $BedTrigger

var is_player_at_tv: bool = false
var is_player_at_bed: bool = false
var is_sleeping: bool = false

const BED_RECT := Rect2(198, 46, 36, 52)
const BED_WAKE_POS := Vector2(216, 108)
const TOOL_BOX_RECT := Rect2(198, 142, 28, 36) # Bau (Chest) no canto inferior direito (216, 160)
const TOOL_BOX_UI_SCRIPT := preload("res://scripts/tool_box_ui.gd")
const HOUSE_SIZE_PX := Vector2(240, 224)

var tool_box_ui = null

func _ready():
	if player:
		player.z_index = 1
	_build_rom_collisions()
	_build_foreground()

	# Position player if coming back from field or initial spawn
	if GameManager.has_meta("player_spawn_pos"):
		player.global_position = GameManager.get_meta("player_spawn_pos")
		GameManager.remove_meta("player_spawn_pos")
	else:
		player.global_position = Vector2(120, 168)

	_setup_camera()
	
	door_trigger.body_entered.connect(_on_door_entered)
	tv_trigger.body_entered.connect(_on_tv_entered)
	tv_trigger.body_exited.connect(_on_tv_exited)
	bed_trigger.body_entered.connect(_on_bed_entered)
	bed_trigger.body_exited.connect(_on_bed_exited)
	
	# Connect TV broadcast frames to wall TV screen
	tv_screen_wall.visible = false
	tv_dialog.frame_updated.connect(_on_tv_frame_updated)
	tv_dialog.closed.connect(_on_tv_closed)
	
	GameManager.current_map_id = 41
	GameManager.current_map_is_interior = true
	GameManager.map_changed.emit("Farm House")	

	tool_box_ui = TOOL_BOX_UI_SCRIPT.new()
	tool_box_ui.closed.connect(_on_tool_box_closed)
	add_child(tool_box_ui)
	# If entering interior from outside, play authentic entrance step and fade-in
	if GameManager.has_meta("is_entering_interior"):
		GameManager.remove_meta("is_entering_interior")
		play_interior_entrance_sequence()


func _build_rom_collisions() -> void:
	if walls == null:
		return
	for child in walls.get_children():
		walls.remove_child(child)
		child.queue_free()
	MapDatabase.build_solid_colliders(41, walls)


func _setup_camera() -> void:
	if player == null:
		return
	var cam := player.get_node_or_null("Camera2D") as Camera2D
	if cam == null:
		cam = Camera2D.new()
		cam.name = "Camera2D"
		player.add_child(cam)
	cam.position_smoothing_enabled = false
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = int(HOUSE_SIZE_PX.x)
	cam.limit_bottom = int(HOUSE_SIZE_PX.y)
	cam.make_current()
	cam.reset_smoothing()
	cam.force_update_scroll()


func _build_foreground() -> void:
	var fg_path: String = MapDatabase.foreground_for(41)
	if fg_path == "" or not ResourceLoader.exists(fg_path):
		return
	var fg := Sprite2D.new()
	fg.name = "Foreground"
	fg.texture = load(fg_path)
	fg.centered = false
	fg.z_index = 10
	add_child(fg)

func play_interior_entrance_sequence():
	player.is_acting = true
	player.velocity = Vector2.ZERO
	player.apply_facing_from_vec(Vector2i(0, -1))
	player.global_position = Vector2(120, 168)
	var idle_anim = "carry_idle_up" if not GameManager.held_item.is_empty() else "idle_up"
	player.set_anim(idle_anim)
	
	await HUD.fade_in(0.45, true)
	
	if is_inside_tree():
		player.is_acting = false

func _on_tv_frame_updated(tex: Texture2D):
	if tv_screen_wall:
		tv_screen_wall.texture = tex
		tv_screen_wall.visible = true

func _on_tv_closed():
	if tv_screen_wall:
		tv_screen_wall.visible = false

func _on_tv_entered(body: Node2D):
	if body == player:
		is_player_at_tv = true

func _on_tv_exited(body: Node2D):
	if body == player:
		is_player_at_tv = false

func _unhandled_input(event: InputEvent):
	if GameManager.time_frozen and (tv_dialog.visible or (tool_box_ui and tool_box_ui.is_open_ui)):
		return
	
	# Check if interacting with TV (standing in front facing UP)
	var near_tv = is_player_at_tv or (player.global_position.distance_to(Vector2(136, 72)) < 26.0)
	if near_tv and player.current_facing == player.Facing.UP:
		if event.is_action_pressed("btn_a") or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_Z, KEY_ENTER, KEY_SPACE]):
			if not tv_dialog.visible:
				tv_dialog.open_tv()
				get_viewport().set_input_as_handled()
				return

	# Check if interacting with Tool Box (Map 41 script #0351)
	if not is_sleeping and not DayReport.is_open() and _can_interact_with_toolbox():
		if event.is_action_pressed("btn_a") or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_Z, KEY_ENTER, KEY_SPACE]):
			get_viewport().set_input_as_handled()
			player.is_acting = true
			player.velocity = Vector2.ZERO
			tool_box_ui.open_tool_box()
			return

	# Dormir: perto da cama (por baixo olhando para cima ou pelo lado olhando para a cama)
	if not is_sleeping and not DayReport.is_open():
		if _can_interact_with_bed():
			if event.is_action_pressed("btn_a") or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_Z, KEY_ENTER, KEY_SPACE]):
				get_viewport().set_input_as_handled()
				_sleep_in_bed()


func _on_tool_box_closed() -> void:
	if player:
		player.is_acting = false


func _can_interact_with_toolbox() -> bool:
	if player == null or player.is_acting:
		return false
	var f := Vector2(player.facing_vector)
	if f == Vector2.ZERO:
		return false
	var perp := Vector2(-f.y, f.x)
	for dist: float in [8.0, 14.0, 20.0]:
		for lat: float in [0.0, -4.0, 4.0]:
			var pt: Vector2 = player.global_position + f * dist + perp * lat
			if TOOL_BOX_RECT.has_point(pt):
				return true
	return false


func _can_interact_with_bed() -> bool:
	if player == null:
		return false
	var f := Vector2(player.facing_vector)
	if f == Vector2.ZERO:
		return false
	var perp := Vector2(-f.y, f.x)
	for dist: float in [8.0, 14.0, 20.0]:
		for lat: float in [0.0, -4.0, 4.0]:
			var pt: Vector2 = player.global_position + f * dist + perp * lat
			if BED_RECT.has_point(pt):
				return true
	return is_player_at_bed and player.current_facing in [player.Facing.UP, player.Facing.RIGHT]

func _on_bed_entered(body: Node2D):
	if body == player:
		is_player_at_bed = true

func _on_bed_exited(body: Node2D):
	if body == player:
		is_player_at_bed = false

## Dormir: paga o envio pendente, avança o dia com o crescimento das culturas,
## acorda às 06:00 com stamina cheia e mostra o relatório do dia.
func _sleep_in_bed() -> void:
	if is_sleeping or player.is_acting:
		return

	is_sleeping = true
	player.is_acting = true
	player.velocity = Vector2.ZERO

	await HUD.fade_out(0.7, false)

	var report: Dictionary = GameManager.sleep_to_next_day()

	# Pete acorda ao lado da cama
	player.global_position = BED_WAKE_POS
	player.apply_facing_from_vec(Vector2i(0, 1))
	player.is_moving_step = false
	player.set_anim("idle_down")
	await get_tree().process_frame

	await HUD.fade_in(0.7, false)

	player.is_acting = false
	is_sleeping = false

	DayReport.show_report(report)

func _physics_process(_delta: float) -> void:
	if player and not player.is_acting and player.current_facing == player.Facing.DOWN:
		if abs(player.global_position.x - 120.0) < 16.0 and player.global_position.y >= 176.0:
			_trigger_door_exit()

func _on_door_entered(body: Node2D):
	if body == player:
		_trigger_door_exit()

func _trigger_door_exit() -> void:
	if player.is_acting or player.current_facing != player.Facing.DOWN:
		return
	
	# Authentic GBA FoMT Event Script 0227 (ROM offset 0x2D2B00):
	# During a Typhoon (weather == 3) or Blizzard (weather == 4), Pete CANNOT leave the house!
	var cur_weather = GameManager.weather.to_lower()
	if cur_weather in ["typhoon", "storm", "stormy"]:
		player.global_position.y -= 14
		player.velocity = Vector2.ZERO
		AudioManager.play_sfx("cancel")
		tv_dialog.show_notice("The wind is too strong\nto go outside.")
		return
	elif cur_weather in ["blizzard"]:
		player.global_position.y -= 14
		player.velocity = Vector2.ZERO
		AudioManager.play_sfx("cancel")
		tv_dialog.show_notice("The snow is too deep\nto go outside.")
		return
	
	# Normal weather: allow exit to farm field
	exit_farm_house_sequence()

func exit_farm_house_sequence():
	player.is_acting = true
	player.velocity = Vector2.ZERO
	var idle_anim = "carry_idle_down" if not GameManager.held_item.is_empty() else "idle_down"
	player.set_anim(idle_anim)
	AudioManager.play_sfx("door_open")
	await HUD.fade_out(0.45, true)
	
	GameManager.set_meta("field_spawn_pos", Vector2(228, 120))
	GameManager.set_meta("pending_facing", 0)
	GameManager.set_meta("is_exiting_exterior", true)
	get_tree().call_deferred("change_scene_to_file", "res://scenes/farm_field.tscn")
