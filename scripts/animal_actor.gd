extends CharacterBody2D
class_name AnimalActor

## AnimalActor - Entidade física e visual dos animais (Galinha, Vaca, Ovelha, Cachorro, Cavalo).
## Usa sprites/animações de `assets/sprites/animals/<species>/` e dados em `GameManager.animals`.

const TILE := 16
const WANDER_SPEED := 22.0
const CALL_SPEED := 36.0
const LEASH_RADIUS := 40.0

@export var species: String = "chicken"
@export var animal_index: int = 0

@onready var sprite: Sprite2D = $Sprite2D

var anim_db: Dictionary = {}
var current_anim: String = "idle_down"
var anim_timer: float = 0.0
var anim_frame_idx: int = 0
var facing: String = "down"

var home_position: Vector2 = Vector2.ZERO
var target_position: Vector2 = Vector2.ZERO
var is_stepping: bool = false
var wander_timer: float = 1.5
var react_timer: float = 0.0
var _called_target: Vector2 = Vector2.ZERO
var _is_called: bool = false
var is_carried: bool = false

func _ready() -> void:
	add_to_group("animals")
	home_position = global_position
	target_position = global_position
	wander_timer = randf_range(1.0, 3.5)
	load_species(species)

func load_species(sp: String) -> void:
	species = sp
	var json_path := "res://assets/sprites/animals/%s/animations.json" % sp
	var sheet_path := "res://assets/sprites/animals/%s/sheet.png" % sp
	if FileAccess.file_exists(json_path):
		var f := FileAccess.open(json_path, FileAccess.READ)
		var json := JSON.new()
		if json.parse(f.get_as_text()) == OK and json.data is Dictionary:
			anim_db = json.data
		f.close()
	if ResourceLoader.exists(sheet_path) and sprite:
		sprite.texture = load(sheet_path) as Texture2D
		sprite.hframes = int(anim_db.get("hframes", 16))
		sprite.vframes = int(anim_db.get("vframes", 4))
		var anchor: Array = anim_db.get("anchor", [32, 48])
		var cell: Array = anim_db.get("cell_size", [64, 64])
		if anchor.size() >= 2 and cell.size() >= 2:
			sprite.offset = Vector2(float(cell[0]) * 0.5 - float(anchor[0]), float(cell[1]) * 0.5 - float(anchor[1]))
	play_anim(_prefix_for_stage("idle"))

func _gm():
	return get_node_or_null("/root/GameManager")

func _am():
	return get_node_or_null("/root/AudioManager")

func get_data() -> Dictionary:
	var gm = _gm()
	if gm == null or gm.story == null:
		return {}
	var st = gm.story
	match species:
		"chicken":
			var arr: Array = st.coop.get("chickens", [])
			return arr[animal_index] if animal_index >= 0 and animal_index < arr.size() else {}
		"cow", "sheep":
			var arr: Array = st.barn.get("animals", [])
			return arr[animal_index] if animal_index >= 0 and animal_index < arr.size() else {}
		"dog":
			return st.dog
		"horse":
			return st.horse if bool(st.has_horse) else {}
	return {}

func _prefix_for_stage(base: String) -> String:
	var data := get_data()
	var gm = _gm()
	var stage: int = gm.animals.get_growth_stage(data) if (gm != null and not data.is_empty()) else 1
	var anims: Dictionary = anim_db.get("animations", {})
	if species == "horse" and stage == 0:
		var p_key := "pony_" + base
		if anims.has(p_key + "_" + facing):
			return p_key
	elif species == "chicken" and stage == 0:
		var c_key := "chick_" + base
		if anims.has(c_key + "_" + facing):
			return c_key
	elif species == "sheep" and int(data.get("days_until_product", 0)) > 0:
		var s_key := "sheared_" + base
		if anims.has(s_key + "_" + facing):
			return s_key
	return base

func play_anim(prefix: String) -> void:
	var key := prefix + "_" + facing
	var anims: Dictionary = anim_db.get("animations", {})
	if not anims.has(key):
		key = "idle_" + facing
	if not anims.has(key):
		key = "idle_down"
	if current_anim != key:
		current_anim = key
		anim_timer = 0.0
		anim_frame_idx = 0
		_apply_frame()

func _apply_frame() -> void:
	var anims: Dictionary = anim_db.get("animations", {})
	var frames: Array = anims.get(current_anim, [])
	if frames.is_empty() or sprite == null:
		return
	var f: Dictionary = frames[anim_frame_idx % frames.size()]
	sprite.frame_coords = Vector2i(int(f.get("col", 0)), int(f.get("row", 0)))

func _physics_process(delta: float) -> void:
	_update_animation(delta)
	if is_carried:
		is_stepping = false
		play_anim(_prefix_for_stage("idle"))
		return
	var gm = _gm()
	if gm != null and gm.time_frozen:
		return

	if react_timer > 0.0:
		react_timer -= delta
		if react_timer <= 0.0:
			play_anim(_prefix_for_stage("idle"))
		return

	if is_stepping:
		var speed := CALL_SPEED if _is_called else WANDER_SPEED
		var step := speed * delta
		var diff := target_position - global_position
		if diff.length() <= step:
			global_position = target_position
			is_stepping = false
			if _is_called and global_position.distance_to(_called_target) <= 24.0:
				_is_called = false
			play_anim(_prefix_for_stage("idle"))
		else:
			global_position += diff.normalized() * step
	else:
		wander_timer -= delta
		if _is_called:
			_step_toward(_called_target)
		elif wander_timer <= 0.0:
			wander_timer = randf_range(1.8, 4.5)
			_pick_wander_step()

func _update_animation(delta: float) -> void:
	var anims: Dictionary = anim_db.get("animations", {})
	var frames: Array = anims.get(current_anim, [])
	if frames.is_empty():
		return
	var cur: Dictionary = frames[anim_frame_idx % frames.size()]
	var dur := maxf(0.05, float(cur.get("duration", 10)) * 0.016)
	anim_timer += delta
	if anim_timer >= dur:
		anim_timer -= dur
		anim_frame_idx = (anim_frame_idx + 1) % frames.size()
		_apply_frame()

func is_cell_blocked(world_pos: Vector2, step_vec: Vector2 = Vector2.ZERO) -> bool:
	if step_vec != Vector2.ZERO and test_move(global_transform, step_vec):
		return true
	var gm = _gm()
	if gm != null and (gm.current_map_id in [0, 1]) and gm.field != null:
		var gx := int(floor((world_pos.x - 272.0) / 16.0))
		var gy := int(floor((world_pos.y - 176.0) / 16.0))
		if gx >= 0 and gx < gm.field.COLS and gy >= 0 and gy < gm.field.ROWS:
			var st := int(gm.field.plots[gy * gm.field.COLS + gx].get("state", 0))
			# Bloqueia WEED(3), STONE(4), BRANCH(5), SEEDED(6), GROWING(7), RIPE(8) — ou qualquer plot ocupado (>= 3)
			if st >= 3:
				return true
	return false

func _pick_wander_step() -> void:
	var dirs := [
		["down", Vector2(0, TILE)],
		["up", Vector2(0, -TILE)],
		["left", Vector2(-TILE, 0)],
		["right", Vector2(TILE, 0)],
	]
	dirs.shuffle()
	var max_r := 112.0 if species == "dog" else LEASH_RADIUS
	for choice in dirs:
		var step_v: Vector2 = choice[1]
		var next_pos: Vector2 = global_position + step_v
		if next_pos.distance_to(home_position) <= max_r and not is_cell_blocked(next_pos, step_v):
			facing = choice[0]
			target_position = next_pos
			is_stepping = true
			play_anim(_prefix_for_stage("walk"))
			if species == "dog":
				var data := get_data()
				if not data.is_empty():
					data["pos_x"] = next_pos.x
					data["pos_y"] = next_pos.y
			return

func _step_toward(dest: Vector2) -> void:
	var d := dest - global_position
	if d.length() <= 20.0:
		_is_called = false
		return
	var step_vec := Vector2.ZERO
	if absf(d.x) > absf(d.y):
		facing = "right" if d.x > 0.0 else "left"
		step_vec = Vector2(TILE if d.x > 0.0 else -TILE, 0)
	else:
		facing = "down" if d.y > 0.0 else "up"
		step_vec = Vector2(0, TILE if d.y > 0.0 else -TILE)
	var next_pos := global_position + step_vec
	if is_cell_blocked(next_pos, step_vec):
		_is_called = false
		play_anim(_prefix_for_stage("idle"))
		return
	target_position = next_pos
	is_stepping = true
	play_anim(_prefix_for_stage("walk"))

func face_toward(pos: Vector2) -> void:
	var d := pos - global_position
	if absf(d.x) > absf(d.y):
		facing = "right" if d.x > 0.0 else "left"
	else:
		facing = "down" if d.y > 0.0 else "up"

func call_toward(pos: Vector2) -> void:
	_called_target = pos
	_is_called = true

func interact(from_pos: Vector2) -> void:
	var data := get_data()
	var gm = _gm()
	var am = _am()
	if data.is_empty() or gm == null:
		return
	face_toward(from_pos)
	var sfx: String = gm.animals.talk_to_animal(data)
	if sfx != "" and am != null:
		am.play_sfx(sfx)
	var anim_key := "happy"
	if species == "chicken":
		anim_key = "excited"
	elif species == "dog":
		anim_key = "bark"
	play_anim(_prefix_for_stage(anim_key))
	react_timer = 0.6

func apply_tool(tool_name: String, from_pos: Vector2) -> Dictionary:
	var data := get_data()
	var gm = _gm()
	var am = _am()
	if data.is_empty() or gm == null:
		return {"handled": false, "item_id": ""}
	face_toward(from_pos)
	var tid := tool_name.to_lower()

	if tid == "brush":
		if gm.animals.brush_animal(data):
			if am: am.play_sfx("brush")
			play_anim(_prefix_for_stage("happy"))
			react_timer = 0.6
			return {"handled": true, "item_id": ""}
	elif tid == "milker" and species == "cow":
		var milk_id: String = gm.animals.milk_cow(data)
		if milk_id != "":
			if am: am.play_sfx("milker")
			play_anim(_prefix_for_stage("happy"))
			react_timer = 0.6
			return {"handled": true, "item_id": milk_id}
		if am: am.play_sfx("error_buzzer")
		return {"handled": true, "item_id": ""}
	elif tid == "clipper" and species == "sheep":
		var wool_id: String = gm.animals.shear_sheep(data)
		if wool_id != "":
			if am: am.play_sfx("sheep_baa")
			play_anim(_prefix_for_stage("happy"))
			react_timer = 0.6
			return {"handled": true, "item_id": wool_id}
		if am: am.play_sfx("error_buzzer")
		return {"handled": true, "item_id": ""}
	elif tid == "animal_medicine":
		if gm.animals.heal_animal(data):
			if am: am.play_sfx("select")
			play_anim(_prefix_for_stage("happy"))
			react_timer = 0.6
			return {"handled": true, "item_id": ""}
	elif tid == "cow_miracle_potion" and species == "cow":
		if gm.animals.impregnate_barn_animal(animal_index, "cow"):
			if am: am.play_sfx("cow_moo")
			return {"handled": true, "item_id": ""}
	elif tid == "sheep_miracle_potion" and species == "sheep":
		if gm.animals.impregnate_barn_animal(animal_index, "sheep"):
			if am: am.play_sfx("sheep_baa")
			return {"handled": true, "item_id": ""}

	return {"handled": false, "item_id": ""}
