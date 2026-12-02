extends CharacterBody2D

# Player Controller - Harvest Moon: Friends of Mineral Town (1:1 Native Recreation)

signal tool_action(tool_name: String, target_tile: Vector2i)

const WALK_SPEED: float = 80.0
const RUN_SPEED: float = 160.0
const TILE_SIZE: int = 16

@onready var sprite: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var held_item_sprite: Sprite2D

# Direction: 0=Down, 1=Up, 2=Left, 3=Right
enum Facing { DOWN, UP, LEFT, RIGHT }
var current_facing: Facing = Facing.DOWN
var facing_vector: Vector2i = Vector2i(0, 1)

# State
var is_acting: bool = false
var is_running: bool = false
var carried_pet: Node = null
var is_moving_step: bool = false
var target_step_pos: Vector2 = Vector2.ZERO
var dir_stack: Array[String] = []
var input_suppress_timer: float = 0.0

var anim_timer: float = 0.0
var anim_frame_index: int = 0
var current_anim_name: String = "idle_down"

# Animation database loaded from JSON
var anim_db: Dictionary = {}

func _ready():
	setup_held_item_sprite()
	load_player_texture()
	load_animations()
	target_step_pos = global_position
	is_moving_step = false
	set_anim("idle_down")
	
	GameManager.held_item_changed.connect(_on_held_item_changed)
	GameManager.tool_equipped_changed.connect(_on_tool_equipped_changed)
	_on_held_item_changed(GameManager.held_item)

const HELD_ITEM_Y: float = -22.0
const TOOL_SHOW_DURATION: float = 20.0 / 59.7275
var _tool_show_seq: int = 0
var _is_showing_tool: bool = false

func setup_held_item_sprite():
	held_item_sprite = Sprite2D.new()
	held_item_sprite.name = "HeldItemSprite"
	held_item_sprite.position = Vector2(0, HELD_ITEM_Y)
	held_item_sprite.visible = false
	held_item_sprite.z_index = 1
	add_child(held_item_sprite)

func _on_held_item_changed(new_item: Dictionary):
	if new_item.is_empty():
		held_item_sprite.visible = false
		held_item_sprite.texture = null
	else:
		var icon_id = new_item.get("icon_id", 457)
		var icon_path = GameManager.get_item_icon_path(icon_id)
		if ResourceLoader.exists(icon_path):
			held_item_sprite.texture = load(icon_path)
			held_item_sprite.visible = true
		else:
			held_item_sprite.visible = false

func _on_tool_equipped_changed(new_tool: Dictionary) -> void:
	if new_tool.is_empty() or not is_inside_tree():
		return
	if is_acting and not _is_showing_tool:
		return

	_tool_show_seq += 1
	var seq := _tool_show_seq
	_is_showing_tool = true
	is_acting = true
	velocity = Vector2.ZERO

	var dir_str := get_facing_str()
	set_anim("carry_idle_" + dir_str)

	var icon_id := int(new_tool.get("icon_id", 457))
	var icon_path := GameManager.get_item_icon_path(icon_id)
	if ResourceLoader.exists(icon_path):
		held_item_sprite.texture = load(icon_path)
		held_item_sprite.position = Vector2(0, HELD_ITEM_Y)
		held_item_sprite.visible = true

	AudioManager.play_sfx("tool_equip")
	await get_tree().create_timer(TOOL_SHOW_DURATION).timeout

	if not is_inside_tree() or seq != _tool_show_seq:
		return

	_is_showing_tool = false
	is_acting = false
	_on_held_item_changed(GameManager.held_item)
	var end_prefix := "carry_idle_" if not GameManager.held_item.is_empty() else "idle_"
	set_anim(end_prefix + get_facing_str())

func snap_to_grid():
	# Mantido por compatibilidade de chamadas antigas, mas sem travar em grade 16x16
	# (o ROM usa movimento livre em pixels com passagens de 8px/16px deslocadas).
	global_position = Vector2(roundf(global_position.x), roundf(global_position.y))
	target_step_pos = global_position
	is_moving_step = false

func load_player_texture():
	var tex_path = ProjectSettings.globalize_path("res://assets/sprites/player/pete_sheet_96.png")
	var img = Image.load_from_file(tex_path)
	if img:
		sprite.texture = ImageTexture.create_from_image(img)
		sprite.hframes = 16
		sprite.vframes = 13
		sprite.offset = Vector2(0, -16)
		print("[Player] Live authentic texture loaded (16x13) from: ", tex_path)
	else:
		print("[Player] Warning: Could not load texture from file, falling back to default")

func load_animations():
	var file_path = "res://assets/sprites/player/pete_animations.json"
	if FileAccess.file_exists(file_path):
		var file = FileAccess.open(file_path, FileAccess.READ)
		var json = JSON.new()
		var parse_err = json.parse(file.get_as_text())
		if parse_err == OK:
			anim_db = json.data.get("animations", {})
		file.close()

func _unhandled_key_input(event: InputEvent):
	if GameManager.is_inventory_open or GameManager.time_frozen or input_suppress_timer > 0.0:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_Q:
			if event.shift_pressed:
				GameManager.cycle_item()
			else:
				GameManager.cycle_tool()
		elif event.keycode >= KEY_1 and event.keycode <= KEY_5:
			var idx = event.keycode - KEY_1
			if idx < GameManager.rucksack_tools.size() and not GameManager.rucksack_tools[idx].is_empty():
				GameManager.equip_tool_from_rucksack(idx)
		# Stow held item shortcut (X, B or G)
		elif event.keycode in [KEY_X, KEY_B, KEY_G]:
			if not GameManager.held_item.is_empty():
				stow_held_item()

func update_direction_stack():
	var actions = ["move_up", "move_down", "move_left", "move_right"]
	for act in actions:
		if Input.is_action_just_pressed(act):
			dir_stack.erase(act)
			dir_stack.push_back(act)
		if not Input.is_action_pressed(act):
			dir_stack.erase(act)
	if dir_stack.is_empty():
		for act in actions:
			if Input.is_action_pressed(act):
				dir_stack.push_back(act)
				break

func get_active_cardinal_input() -> Vector2i:
	update_direction_stack()
	if dir_stack.is_empty():
		return Vector2i.ZERO
	var active_act = dir_stack.back()
	match active_act:
		"move_up":
			return Vector2i(0, -1)
		"move_down":
			return Vector2i(0, 1)
		"move_left":
			return Vector2i(-1, 0)
		"move_right":
			return Vector2i(1, 0)
	return Vector2i.ZERO

func apply_facing_from_vec(dir_vec: Vector2i):
	facing_vector = dir_vec
	if dir_vec == Vector2i(0, 1):
		current_facing = Facing.DOWN
	elif dir_vec == Vector2i(0, -1):
		current_facing = Facing.UP
	elif dir_vec == Vector2i(-1, 0):
		current_facing = Facing.LEFT
	elif dir_vec == Vector2i(1, 0):
		current_facing = Facing.RIGHT

func _physics_process(delta: float):
	if GameManager.is_inventory_open or GameManager.time_frozen:
		velocity = Vector2.ZERO
		input_suppress_timer = 0.25
		return
	
	if input_suppress_timer > 0.0:
		input_suppress_timer -= delta
		velocity = Vector2.ZERO
		return
	
	if is_acting:
		velocity = Vector2.ZERO
		return
	
	handle_inputs(delta)

func handle_inputs(delta: float):
	if input_suppress_timer > 0.0 or GameManager.is_inventory_open:
		return
	# Check tool cycling (Tab)
	if Input.is_action_just_pressed("ui_focus_next"):
		GameManager.cycle_tool()
	
	# Whistle (btn_whistle / C) - only if hands are free
	if Input.is_action_just_pressed("btn_whistle"):
		is_moving_step = false
		velocity = Vector2.ZERO
		if GameManager.held_item.is_empty():
			whistle()
		else:
			# If holding item, stow it!
			stow_held_item()
		return
	
	# Tool use / Stow held item (btn_b / X)
	if Input.is_action_just_pressed("btn_b"):
		is_moving_step = false
		velocity = Vector2.ZERO
		if not GameManager.held_item.is_empty():
			# Pressing B while holding an item puts it away in the rucksack with authentic stow animation!
			stow_held_item()
		else:
			use_tool()
		return
	
	var run_held := Input.is_action_pressed("btn_run")
	is_running = (not run_held) if GameManager.button_mode == 2 else run_held
	var speed = RUN_SPEED if is_running else WALK_SPEED
	var is_carrying = (not GameManager.held_item.is_empty()) or (carried_pet != null)
	if carried_pet != null and is_instance_valid(carried_pet):
		carried_pet.global_position = global_position + Vector2(0, -14)
		carried_pet.facing = get_facing_str()
		carried_pet.z_index = z_index + 1
	
	var cardinal_dir := get_active_cardinal_input()

	if cardinal_dir != Vector2i.ZERO:
		apply_facing_from_vec(cardinal_dir)
		var prefix = ""
		if is_carrying:
			prefix = "carry_run_" if is_running else "carry_walk_"
		else:
			prefix = "run_" if is_running else "walk_"
		update_walk_animation(prefix + get_facing_str(), delta, is_running)

		is_moving_step = true
		_move_with_rom_corner_slide(Vector2(cardinal_dir), cardinal_dir, speed, delta)
		target_step_pos = global_position
	else:
		is_moving_step = false
		velocity = Vector2.ZERO
		var idle_prefix = "carry_idle_" if is_carrying else "idle_"
		set_anim(idle_prefix + get_facing_str())
		anim_timer = 0.0
		anim_frame_index = 0

## Movimento livre em pixel exclusivamente nas 4 direcoes cardeais (sem diagonal),
## com deslize automatico de quina ate 8 px (ROM func_0802536C / func_080251FC).
func _move_with_rom_corner_slide(_raw_vec: Vector2, cardinal_dir: Vector2i, speed: float, delta: float) -> void:
	if cardinal_dir == Vector2i.ZERO:
		return

	var move_dir := Vector2(cardinal_dir)
	var step := move_dir * (speed * delta)
	var prev_pos := global_position
	velocity = move_dir * speed
	move_and_slide()

	# Se avancou quase tudo na direcao desejada, nao precisa deslizar lateralmente.
	var moved_along := (global_position - prev_pos).dot(move_dir)
	if moved_along >= step.length() * 0.5:
		return

	# Caso bloqueado por uma quina de ate 8 px (ponte de 16px, batente de porta, penhasco):
	# procura o menor desvio perpendicular livre e empurra suavemente para a abertura.
	var perp := Vector2(-move_dir.y, move_dir.x)
	var probe_dist := maxf(4.0, step.length() + 1.0)
	var nudge_dir := 0
	var nudge_dist := 0
	for d in range(1, 9):
		var pos_off := perp * float(d)
		if not test_move(global_transform, pos_off) and not test_move(global_transform.translated(pos_off), move_dir * probe_dist):
			nudge_dir = 1
			nudge_dist = d
			break
		var neg_off := -perp * float(d)
		if not test_move(global_transform, neg_off) and not test_move(global_transform.translated(neg_off), move_dir * probe_dist):
			nudge_dir = -1
			nudge_dist = d
			break

	# Ao correr de frente (> 3 px de quina ou bloqueio frontal) contra objeto 1-slot da plantacao
	# com espaco livre do outro lado, Pete salta sobre ele (ROM State 0x2C/0x2D, sub_8025294).
	if (is_running or speed >= RUN_SPEED) and (nudge_dir == 0 or nudge_dist > 3):
		if _try_jump_over_obstacle(cardinal_dir):
			return

	if nudge_dir != 0:
		var slide_step := perp * (float(nudge_dir) * minf(speed * delta, 2.0))
		var col := move_and_collide(slide_step)
		if col == null:
			move_and_collide(step)


func _compute_jump_vector(cardinal_dir: Vector2i) -> Vector2:
	# ROM sub_8025294: salto de bbox + 16 px (28 px X / 27 px Y) para cair limpo no tile oposto.
	var jump_dist := 28.0 if cardinal_dir.x != 0 else 27.0
	return Vector2(cardinal_dir) * jump_dist


func _can_jump_over_obstacle(cardinal_dir: Vector2i) -> bool:
	if cardinal_dir == Vector2i.ZERO:
		return false
	var move_dir := Vector2(cardinal_dir)
	var hit := move_and_collide(move_dir * 4.0, true)
	if hit == null:
		return false
	var collider := hit.get_collider()
	if not (collider is Node) or not (collider as Node).is_in_group("jumpable_obstacles"):
		return false

	var jump_vec := _compute_jump_vector(cardinal_dir)
	var landing_pre := global_transform.translated(jump_vec - move_dir * 1.0)
	if test_move(landing_pre, move_dir * 2.0):
		return false
	return true


func _try_jump_over_obstacle(cardinal_dir: Vector2i) -> bool:
	if not _can_jump_over_obstacle(cardinal_dir):
		return false
	_perform_obstacle_jump(global_position + _compute_jump_vector(cardinal_dir), cardinal_dir)
	return true


func _perform_obstacle_jump(target_pos: Vector2, cardinal_dir: Vector2i) -> void:
	is_acting = true
	is_moving_step = false
	velocity = Vector2.ZERO
	apply_facing_from_vec(cardinal_dir)
	AudioManager.play_jump()

	var is_carrying := not GameManager.held_item.is_empty()
	var air_anim := ("carry_run_" if is_carrying else "run_") + get_facing_str()
	if anim_db.has(air_anim) and anim_db[air_anim].size() > 0:
		var f0: Dictionary = anim_db[air_anim][0]
		sprite.frame_coords = Vector2i(f0["col"], f0["row"])

	if collision_shape:
		collision_shape.disabled = true

	var start_pos := global_position
	var duration := 0.24
	var elapsed := 0.0
	while elapsed < duration:
		if not is_inside_tree():
			break
		var dt := get_physics_process_delta_time()
		elapsed += dt
		var t := clampf(elapsed / duration, 0.0, 1.0)
		global_position = start_pos.lerp(target_pos, t)
		var hop_h := sin(t * PI) * 10.0
		sprite.position.y = -hop_h
		if held_item_sprite:
			held_item_sprite.position.y = HELD_ITEM_Y - hop_h
		var tree := get_tree()
		if not tree:
			break
		await tree.process_frame

	sprite.position.y = 0.0
	if held_item_sprite:
		held_item_sprite.position.y = HELD_ITEM_Y
	if collision_shape:
		collision_shape.disabled = false

	if is_inside_tree():
		global_position = target_pos
		target_step_pos = target_pos
		var idle_prefix := "carry_idle_" if not GameManager.held_item.is_empty() else "idle_"
		set_anim(idle_prefix + get_facing_str())
	is_acting = false

func get_facing_str() -> String:
	match current_facing:
		Facing.DOWN: return "down"
		Facing.UP: return "up"
		Facing.LEFT: return "left"
		Facing.RIGHT: return "right"
	return "down"

func update_walk_animation(anim_name: String, delta: float, fast: bool):
	if not anim_db.has(anim_name):
		# Fallback
		if anim_name.begins_with("carry_run_"):
			anim_name = anim_name.replace("carry_run_", "carry_walk_")
		if not anim_db.has(anim_name):
			return
	
	var frames: Array = anim_db[anim_name]
	var frame_dur = 0.08 if fast else 0.14
	
	anim_timer += delta
	if anim_timer >= frame_dur:
		anim_timer -= frame_dur
		anim_frame_index = (anim_frame_index + 1) % frames.size()
		
		if anim_frame_index == 1:
			AudioManager.play_sfx("step1", randf_range(0.96, 1.04))
		elif anim_frame_index == 3 or (frames.size() <= 2 and anim_frame_index == 0):
			AudioManager.play_sfx("step2", randf_range(0.96, 1.04))
	
	var f = frames[anim_frame_index]
	sprite.frame_coords = Vector2i(f["col"], f["row"])

func set_anim(anim_name: String):
	current_anim_name = anim_name
	if anim_db.has(anim_name):
		var frames: Array = anim_db[anim_name]
		if frames.size() > 0:
			var f = frames[0]
			sprite.frame_coords = Vector2i(f["col"], f["row"])

func walk_step_programmatic(direction: Vector2i, distance: float = 14.0, duration: float = 0.28) -> void:
	is_acting = true
	apply_facing_from_vec(direction)
	var dir_str = get_facing_str()
	var base_anim = "carry_walk_" if not GameManager.held_item.is_empty() else "walk_"
	var anim_name = base_anim + dir_str
	var frames: Array = anim_db.get(anim_name, [])
	
	var start_p = global_position
	var target_p = global_position + Vector2(direction.x * distance, direction.y * distance)
	var elapsed = 0.0
	
	while elapsed < duration:
		if not is_inside_tree():
			break
		var dt = get_physics_process_delta_time()
		elapsed += dt
		var t = clampf(elapsed / duration, 0.0, 1.0)
		global_position = start_p.lerp(target_p, t)
		
		if frames.size() > 0:
			var frame_idx = int((elapsed / duration) * frames.size()) % frames.size()
			var f = frames[frame_idx]
			sprite.frame_coords = Vector2i(f["col"], f["row"])
		
		var tree = get_tree()
		if not tree:
			break
		await tree.process_frame
	
	if is_inside_tree():
		global_position = target_p
		var idle_anim = "carry_idle_" if not GameManager.held_item.is_empty() else "idle_"
		set_anim(idle_anim + dir_str)
		is_acting = false

func pickup_crop(crop_id: String, on_grab: Callable = Callable()):
	is_acting = true
	var dir_str = get_facing_str()
	
	# Load item definition
	var item_def = GameManager.get_item_def(crop_id)
	var icon_id = item_def.get("icon_id", 457)
	var icon_path = GameManager.get_item_icon_path(icon_id)
	var tex = load(icon_path) if ResourceLoader.exists(icon_path) else null
	
	# Hide held item until hands reach ground
	held_item_sprite.visible = false
	held_item_sprite.texture = tex
	
	var anim_name = "pickup_" + dir_str
	var frames: Array = anim_db.get(anim_name, anim_db.get("pickup", []))
	var total_frames = frames.size()
	
	# Authentic lifting trajectory according to facing direction (from ground tile to overhead)
	var ground_offset = Vector2(0, 10)
	var mid_offset = Vector2(0, -2)
	match current_facing:
		Facing.UP:
			ground_offset = Vector2(0, -14)
			mid_offset = Vector2(0, -8)
		Facing.DOWN:
			ground_offset = Vector2(0, 10)
			mid_offset = Vector2(0, -2)
		Facing.LEFT:
			ground_offset = Vector2(-10, 2)
			mid_offset = Vector2(-5, -6)
		Facing.RIGHT:
			ground_offset = Vector2(10, 2)
			mid_offset = Vector2(5, -6)
	
	var grab_frame_idx = 0
	var mid_frame_idx = 1
	
	# Authentic lifting sequence:
	# Pete reaches towards ground tile -> grabs crop (SFX pickup) -> lifts smoothly to overhead
	for i in range(total_frames):
		var f = frames[i]
		sprite.frame_coords = Vector2i(f["col"], f["row"])
		
		# Lowest crouch frame: item is grabbed from ground, callback triggers ground clear, authentic pickup sound plays!
		if i == grab_frame_idx:
			if on_grab.is_valid():
				on_grab.call()
			AudioManager.play_sfx("pickup")
			held_item_sprite.position = ground_offset
			held_item_sprite.visible = (tex != null)
		elif i == mid_frame_idx:
			held_item_sprite.position = mid_offset
		elif i > mid_frame_idx:
			held_item_sprite.position = Vector2(0, HELD_ITEM_Y)
		
		var dur = f.get("duration", 6) * 0.016
		await get_tree().create_timer(dur).timeout
	
	# Finish pickup: item held over head nestled in hands
	held_item_sprite.position = Vector2(0, HELD_ITEM_Y)
	held_item_sprite.visible = (tex != null)
	GameManager.held_item = item_def
	GameManager.held_item_changed.emit(GameManager.held_item)
	
	set_anim("carry_idle_" + dir_str)
	is_acting = false

func stow_held_item():
	if GameManager.held_item.is_empty():
		return
	
	is_acting = true
	var dir_str = get_facing_str()
	
	var anim_name = "stow_" + dir_str
	var frames: Array = anim_db.get(anim_name, anim_db.get("stow", []))
	for i in range(frames.size()):
		var f = frames[i]
		sprite.frame_coords = Vector2i(f["col"], f["row"])
		
		# Animate held item lowering into backpack
		if i == 0:
			held_item_sprite.position = Vector2(0, -8)
		elif i == 1:
			held_item_sprite.position = Vector2(0, -2)
		elif i >= 2:
			held_item_sprite.visible = false
		
		var dur = f.get("duration", 8) * 0.016
		await get_tree().create_timer(dur).timeout
	
	var success = GameManager.stow_held_item()
	if success:
		AudioManager.play_drop()
		held_item_sprite.position = Vector2(0, HELD_ITEM_Y)
		held_item_sprite.visible = false
		set_anim("idle_" + dir_str)
	else:
		# Rucksack is full!
		AudioManager.play_sfx("error_buzzer")
		held_item_sprite.position = Vector2(0, HELD_ITEM_Y)
		held_item_sprite.visible = true
		set_anim("carry_idle_" + dir_str)
	
	is_acting = false

func throw_held_item_action():
	if GameManager.held_item.is_empty():
		return
	
	is_acting = true
	var dir_str = get_facing_str()
	var item_to_throw = GameManager.held_item
	var item_name = item_to_throw.get("name", "Item")
	var icon_id = item_to_throw.get("icon_id", 457)
	var icon_path = GameManager.get_item_icon_path(icon_id)
	var item_tex = load(icon_path) if ResourceLoader.exists(icon_path) else null
	
	# Clear held item from player state immediately
	GameManager.held_item = {}
	held_item_sprite.visible = false
	held_item_sprite.texture = null
	
	# Play authentic FoMT throw sound (Song 108 / item_throw.wav)
	AudioManager.play_sfx("throw")
	
	# Set throw animation pose
	var anim_name = "throw_" + dir_str
	var frames: Array = anim_db.get(anim_name, anim_db.get("throw", []))
	if frames.size() > 0:
		sprite.frame_coords = Vector2i(frames[0]["col"], frames[0]["row"])
	
	# Create thrown projectile flying in parabolic arc forward 1 tile (16px)
	if item_tex:
		var projectile = Sprite2D.new()
		projectile.texture = item_tex
		projectile.top_level = true
		projectile.z_index = 100
		get_parent().add_child(projectile)
		
		var start_p = global_position + Vector2(0, -14)
		var end_p = global_position + Vector2(facing_vector.x * TILE_SIZE, facing_vector.y * TILE_SIZE)
		projectile.global_position = start_p
		
		var duration = 0.25
		var elapsed = 0.0
		while elapsed < duration:
			var dt = get_physics_process_delta_time()
			elapsed += dt
			var t = clampf(elapsed / duration, 0.0, 1.0)
			var current_x = lerpf(start_p.x, end_p.x, t)
			var base_y = lerpf(start_p.y, end_p.y, t)
			var arc_offset = -14.0 * 4.0 * t * (1.0 - t)
			projectile.global_position = Vector2(current_x, base_y + arc_offset)
			await get_tree().process_frame
		
		# Check if landed in pond (X: 208..248, Y: 304..352) -> authentic splash sound!
		if end_p.x >= 208 and end_p.x <= 248 and end_p.y >= 304 and end_p.y <= 352:
			AudioManager.play_sfx("water_splash")
		
		projectile.queue_free()
	else:
		await get_tree().create_timer(0.2).timeout
	
	print("[Player] Threw away/discarded %s!" % item_name)
	set_anim("idle_" + dir_str)
	is_acting = false

func ship_held_item_action(target_bin = null):
	if GameManager.held_item.is_empty():
		return
	
	is_acting = true
	var dir_str = get_facing_str()
	var item_to_ship = GameManager.held_item
	var icon_id = item_to_ship.get("icon_id", 457)
	var icon_path = GameManager.get_item_icon_path(icon_id)
	var item_tex = load(icon_path) if ResourceLoader.exists(icon_path) else null
	
	# Ship item and clear held state
	var val = GameManager.ship_held_item()
	held_item_sprite.visible = false
	held_item_sprite.texture = null
	
	# Play authentic FoMT throw sound (Song 108 / item_throw.wav)
	AudioManager.play_sfx("throw")
	
	# Set throw animation pose
	var anim_name = "throw_" + dir_str
	var frames: Array = anim_db.get(anim_name, anim_db.get("throw", []))
	if frames.size() > 0:
		sprite.frame_coords = Vector2i(frames[0]["col"], frames[0]["row"])
	
	var start_p = global_position + Vector2(0, -14)
	var end_p: Vector2
	if target_bin != null and is_instance_valid(target_bin):
		end_p = target_bin.global_position + Vector2(0, -6)
	else:
		end_p = global_position + Vector2(facing_vector.x * TILE_SIZE, facing_vector.y * TILE_SIZE)
	
	# Create thrown projectile flying into shipping bin
	if item_tex:
		var projectile = Sprite2D.new()
		projectile.texture = item_tex
		projectile.top_level = true
		projectile.z_index = 100
		get_parent().add_child(projectile)
		projectile.global_position = start_p
		
		var duration = 0.22
		var elapsed = 0.0
		while elapsed < duration:
			var dt = get_physics_process_delta_time()
			elapsed += dt
			var t = clampf(elapsed / duration, 0.0, 1.0)
			var current_x = lerpf(start_p.x, end_p.x, t)
			var base_y = lerpf(start_p.y, end_p.y, t)
			var arc_offset = -14.0 * 4.0 * t * (1.0 - t)
			projectile.global_position = Vector2(current_x, base_y + arc_offset)
			await get_tree().process_frame
		
		projectile.queue_free()
	else:
		await get_tree().create_timer(0.2).timeout
	
	if target_bin != null and is_instance_valid(target_bin) and target_bin.has_method("play_ship_reaction"):
		target_bin.play_ship_reaction()
	else:
		AudioManager.play_sfx("shipping_bin")
	
	print("[Player] Shipped held item for %d G!" % val)
	
	set_anim("idle_" + dir_str)
	is_acting = false

func whistle():
	is_acting = true
	var dir_str = get_facing_str()
	AudioManager.play_sfx("whistle_dog")
	for node in get_tree().get_nodes_in_group("animals"):
		if is_instance_valid(node) and node.has_method("call_toward"):
			var sp := String(node.get("species"))
			if sp == "dog" or sp == "horse":
				node.call_toward(global_position)
	
	var anim_name = "whistle_" + dir_str
	var frames: Array = anim_db.get(anim_name, anim_db.get("whistle", []))
	for f in frames:
		sprite.frame_coords = Vector2i(f["col"], f["row"])
		var dur = f.get("duration", 10) * 0.016
		await get_tree().create_timer(dur).timeout
	
	set_anim("idle_" + dir_str)
	is_acting = false

func use_tool():
	var tool_name = GameManager.get_equipped_tool()
	if tool_name == "":
		return

	# Na ROM, sementes ficam em `equipped_tool` (ToolStack) e semeiam direto sem gastar stamina
	if CropsDB.is_seed(tool_name):
		tool_action.emit(tool_name, get_grid_position())
		return

	# Fadiga cheia: o Pete precisa dormir antes de voltar a trabalhar.
	if not GameManager.can_work():
		AudioManager.play_sfx("error_buzzer")
		print("[Player] Too exhausted to work — go to bed!")
		return

	# Cada uso de ferramenta consome stamina (autêntico FoMT).
	GameManager.consume_stamina(GameManager.tool_stamina_cost(tool_name))

	is_acting = true
	var dir_str = get_facing_str()
	
	var base_anim = "tool_axe"
	var sfx_name = "chop"
	
	if tool_name == "Hoe":
		base_anim = "tool_hoe"
		sfx_name = "hoe"
	elif tool_name == "WateringCan":
		base_anim = "tool_water"
		sfx_name = "water"
	elif tool_name == "Sickle":
		base_anim = "tool_sickle"
		sfx_name = "sickle"
	elif tool_name == "Hammer":
		base_anim = "tool_hammer"
		sfx_name = "hammer"
	elif tool_name == "Axe":
		base_anim = "tool_axe"
		sfx_name = "chop"
	elif tool_name == "FishingRod":
		base_anim = "tool_fish"
		sfx_name = "fish"
	elif tool_name == "Brush" or tool_name == "brush":
		base_anim = "tool_brush"
		sfx_name = "brush"
	elif tool_name == "milker":
		base_anim = "tool_brush"
		sfx_name = "milker"
	elif tool_name == "clipper":
		base_anim = "tool_sickle"
		sfx_name = "sickle"
	elif tool_name == "bell":
		base_anim = "whistle"
		sfx_name = "bell"
	elif tool_name in ["animal_medicine", "cow_miracle_potion", "sheep_miracle_potion"]:
		base_anim = "whistle"
		sfx_name = "select"
	
	var anim_name = base_anim + "_" + dir_str
	if not anim_db.has(anim_name):
		anim_name = base_anim
	
	AudioManager.play_sfx(sfx_name)
	
	var frames: Array = anim_db.get(anim_name, [])
	var impact_frame_idx = max(0, frames.size() - 2)
	var target_tile = get_grid_position() + facing_vector
	
	for i in range(frames.size()):
		var f = frames[i]
		sprite.frame_coords = Vector2i(f["col"], f["row"])
		
		if i == impact_frame_idx:
			tool_action.emit(tool_name, target_tile)
			
		var dur = f.get("duration", 8) * 0.016
		await get_tree().create_timer(dur).timeout
	
	if frames.size() <= 1:
		tool_action.emit(tool_name, target_tile)
	
	set_anim("idle_" + dir_str)
	is_acting = false

func get_grid_position() -> Vector2i:
	return Vector2i(int(floor(global_position.x / float(TILE_SIZE))), int(floor(global_position.y / float(TILE_SIZE))))
