extends CharacterBody2D
class_name NPC

## NPC Controller - Harvest Moon: Friends of Mineral Town (1:1 Recreation)
##
## Anda em passos de 16 px (a mesma grade do Pete), fica dentro de um raio da
## posicao inicial e conversa quando o jogador aperta A virado para ele.

const TILE: int = 16
const STEP_SPEED: float = 34.0
## Raio em que o NPC pode se afastar do ponto inicial. Mantem os aldeoes no
## gramado, sem pisar nos canteiros da fazenda.
const LEASH_RADIUS: float = 32.0

@export var character_id: String = "popuri"
@export var auto_wander: bool = false
@export var display_name: String = ""
## Cada entrada pode ser uma String ou {"text": "...", "source_script": "..."}
@export var lines: Array = []

@onready var sprite: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

enum Facing { DOWN, UP, LEFT, RIGHT }
var current_facing: Facing = Facing.DOWN

var anim_db: Dictionary = {}
var current_anim: String = "idle_down"
var anim_timer: float = 0.0
var anim_frame_index: int = 0

var home_position: Vector2 = Vector2.ZERO
var default_facing: int = 0
var wander_timer: float = 0.0
var target_position: Vector2 = Vector2.ZERO
var is_stepping: bool = false

var schedule_mode: String = "static"
var active_entry_key: String = ""
var path_queue: Array[Vector2] = []
var path_speeds: Array[float] = []
var patrol_points: Array = []   # [{pos: Vector2, wait: float, dir: int}]
var patrol_index: int = 0
var patrol_wait_timer: float = 0.0
var is_leaving: bool = false

var _line_index: int = 0

func _ready():
	add_to_group("npcs")
	home_position = global_position
	load_character(character_id)
	if display_name == "":
		display_name = String(anim_db.get("name", character_id.capitalize()))
	wander_timer = randf_range(1.5, 4.0)

func load_character(cid: String):
	character_id = cid
	var json_path = "res://assets/sprites/characters/%s/animations.json" % cid
	var sheet_path = "res://assets/sprites/characters/%s/sheet.png" % cid

	if not FileAccess.file_exists(json_path):
		push_warning("[NPC] animations.json ausente para '%s'" % cid)
		return
	if not ResourceLoader.exists(sheet_path):
		push_warning("[NPC] sheet.png ausente para '%s'" % cid)
		return

	var file = FileAccess.open(json_path, FileAccess.READ)
	var json = JSON.new()
	if json.parse(file.get_as_text()) == OK:
		anim_db = json.data
	file.close()

	var tex = load(sheet_path) as Texture2D
	if tex == null:
		return

	sprite.texture = tex
	sprite.hframes = int(anim_db.get("hframes", 16))
	sprite.vframes = int(anim_db.get("vframes", 3))
	sprite.offset = Vector2(0, -16)
	play_anim("idle_down")

# --- Conversa ----------------------------------------------------------------

## Proxima fala do NPC: mostra a apresentacao na 1a conversa e falas diarias depois.
func take_line() -> String:
	var ns = get_node_or_null("/root/NPCScheduler")
	var first_meet: bool = not bool(GameManager.met_npcs.get(character_id, false))
	if GameManager.relationships:
		first_meet = not GameManager.relationships.has_met(character_id)
		GameManager.relationships.mark_spoken(character_id)
	GameManager.met_npcs[character_id] = true
	if ns and first_meet:
		var intro: Array = ns.get_intro_for(character_id)
		if not intro.is_empty():
			return "\n".join(intro)

	if lines.is_empty():
		return "..."
	var entry = lines[_line_index % lines.size()]
	_line_index += 1
	if entry is Dictionary:
		return String(entry.get("text", "..."))
	return String(entry)

## Vira para o jogador quando ele chega perto.
func face_toward(target_pos: Vector2) -> void:
	var d = target_pos - global_position
	if absf(d.x) > absf(d.y):
		_set_facing(Vector2i(1 if d.x > 0.0 else -1, 0))
	else:
		_set_facing(Vector2i(0, 1 if d.y > 0.0 else -1))
	play_anim(anim_name("idle"))

# --- Movimento ---------------------------------------------------------------

func _physics_process(delta: float):
	if not GameManager.time_frozen:
		if not path_queue.is_empty() or is_stepping:
			_update_path_movement(delta)
		elif is_leaving:
			queue_free()
			return
		elif schedule_mode == "patrol" and not patrol_points.is_empty():
			_update_patrol(delta)
		elif auto_wander:
			_update_wander(delta)
	update_animation(delta)


## Enfileira pontos de destino em pixel para o NPC caminhar em direcoes cardeais.
func set_path(points: Array[Vector2], leaving: bool = false) -> void:
	var segs: Array = []
	for pt in points:
		segs.append({"pos": pt, "speed": STEP_SPEED})
	set_timed_path(segs, leaving)


## Enfileira segmentos [{pos: Vector2, speed: float}] sincronizados com a ROM.
func set_timed_path(segments: Array, leaving: bool = false) -> void:
	is_leaving = leaving
	# Em rota scriptada da ROM (transito ou entrando em porta/saida), colide apenas
	# com o jogador (camada 1) para nao travar em batentes/paredes ao cruzar o mapa.
	collision_mask = 1 if (leaving or schedule_mode == "transit") else 3
	path_queue.clear()
	path_speeds.clear()
	for seg in segments:
		if seg is Dictionary:
			path_queue.append(Vector2(seg.get("pos", Vector2.ZERO)))
			path_speeds.append(float(seg.get("speed", STEP_SPEED)))
	if not path_queue.is_empty():
		target_position = path_queue[0]
		is_stepping = true
		_face_delta(target_position - global_position)
		play_anim(anim_name("walk"))


## Conclui o restante da rota ROM ate a porta/saida antes de remover o no.
func start_leaving_current_path() -> void:
	if path_queue.is_empty():
		queue_free()
		return
	is_leaving = true
	collision_mask = 1
	is_stepping = true
	target_position = path_queue[0]
	_face_delta(target_position - global_position)
	play_anim(anim_name("walk"))


func _face_delta(d: Vector2) -> void:
	if absf(d.x) >= absf(d.y) and absf(d.x) > 0.5:
		_set_facing(Vector2i(1 if d.x > 0.0 else -1, 0))
	elif absf(d.y) > 0.5:
		_set_facing(Vector2i(0, 1 if d.y > 0.0 else -1))


func _update_path_movement(delta: float) -> void:
	if not is_stepping:
		if path_queue.is_empty():
			return
		target_position = path_queue[0]
		is_stepping = true

	var remaining := target_position - global_position
	if absf(remaining.x) <= 1.0 and absf(remaining.y) <= 1.0:
		global_position = target_position
		if not path_queue.is_empty():
			path_queue.remove_at(0)
		if not path_speeds.is_empty():
			path_speeds.remove_at(0)
		if path_queue.is_empty():
			is_stepping = false
			if is_leaving:
				queue_free()
				return
			collision_mask = 3
			set_facing_id(default_facing)
		else:
			target_position = path_queue[0]
			_face_delta(target_position - global_position)
			play_anim(anim_name("walk"))
		return

	# Movimento estritamente cardeal (1 eixo por vez, nunca diagonal — ROM func_08035380)
	var move_vec := Vector2.ZERO
	var axis_dist := 0.0
	if absf(remaining.x) > 1.0:
		move_vec = Vector2(signf(remaining.x), 0.0)
		axis_dist = absf(remaining.x)
	else:
		move_vec = Vector2(0.0, signf(remaining.y))
		axis_dist = absf(remaining.y)

	_set_facing(Vector2i(int(move_vec.x), int(move_vec.y)))
	play_anim(anim_name("walk"))
	var cur_speed := path_speeds[0] if not path_speeds.is_empty() else STEP_SPEED
	var step_dist := minf(cur_speed * delta, axis_dist)
	var col := move_and_collide(move_vec * step_dist)
	if col != null:
		# Pausa apenas se o jogador estiver bloqueando a passagem
		play_anim(anim_name("idle"))


func _update_patrol(delta: float) -> void:
	if patrol_wait_timer > 0.0:
		patrol_wait_timer -= delta
		play_anim(anim_name("idle"))
		return

	var pt: Dictionary = patrol_points[patrol_index % patrol_points.size()]
	patrol_index = (patrol_index + 1) % patrol_points.size()
	patrol_wait_timer = float(pt.get("wait", 1.5))
	var target: Vector2 = pt.get("pos", home_position)
	if global_position.distance_to(target) > 2.0:
		var pts: Array[Vector2] = [target]
		set_path(pts, false)
	elif pt.has("dir"):
		set_facing_id(int(pt["dir"]))

func _update_wander(delta: float):
	if is_stepping:
		var remaining := target_position - global_position
		var step_dist := minf(STEP_SPEED * delta, remaining.length())
		var step_vec := remaining.normalized() * step_dist if remaining.length() > 0.001 else Vector2.ZERO
		if step_vec != Vector2.ZERO:
			var col := move_and_collide(step_vec)
			if col != null:
				is_stepping = false
				play_anim(anim_name("idle"))
				return
		if global_position.distance_to(target_position) <= 0.5:
			global_position = target_position
			is_stepping = false
			play_anim(anim_name("idle"))
		return

	# Nao anda com o jogo pausado por dialogo/menu
	if GameManager.time_frozen:
		return

	wander_timer -= delta
	if wander_timer > 0.0:
		return
	wander_timer = randf_range(2.0, 5.0)

	# Volta para perto de casa se se afastou demais
	if global_position.distance_to(home_position) > LEASH_RADIUS:
		if _try_step(_direction_to(home_position)):
			return
		play_anim(anim_name("idle"))
		return

	var options = [Vector2i(0, 1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i.ZERO]
	var choice: Vector2i = options[randi() % options.size()]
	if choice == Vector2i.ZERO or not _try_step(choice):
		play_anim(anim_name("idle"))

func _direction_to(target_pos: Vector2) -> Vector2i:
	var d = target_pos - global_position
	if absf(d.x) > absf(d.y):
		return Vector2i(1 if d.x > 0.0 else -1, 0)
	return Vector2i(0, 1 if d.y > 0.0 else -1)

func _try_step(dir: Vector2i) -> bool:
	_set_facing(dir)
	var motion := Vector2(dir * TILE)
	if test_move(global_transform, motion):
		return false
	target_position = global_position + motion
	is_stepping = true
	play_anim(anim_name("walk"))
	return true

func _set_facing(dir: Vector2i):
	if dir == Vector2i(0, 1):
		current_facing = Facing.DOWN
	elif dir == Vector2i(0, -1):
		current_facing = Facing.UP
	elif dir == Vector2i(-1, 0):
		current_facing = Facing.LEFT
	elif dir == Vector2i(1, 0):
		current_facing = Facing.RIGHT


## Define a direcao pelo codigo do ROM (0=Down, 1=Up, 2=Left, 3=Right).
func set_facing_id(f_id: int) -> void:
	match f_id:
		0: current_facing = Facing.DOWN
		1: current_facing = Facing.UP
		2: current_facing = Facing.LEFT
		3: current_facing = Facing.RIGHT
	play_anim(anim_name("idle"))

func anim_name(kind: String) -> String:
	match current_facing:
		Facing.UP: return kind + "_up"
		Facing.LEFT: return kind + "_left"
		Facing.RIGHT: return kind + "_right"
	return kind + "_down"

# --- Animacao ----------------------------------------------------------------

func play_anim(name: String):
	var animations: Dictionary = anim_db.get("animations", {})
	if not animations.has(name):
		return
	if current_anim != name:
		current_anim = name
		anim_timer = 0.0
		anim_frame_index = 0
		apply_frame()

func update_animation(delta: float):
	var animations: Dictionary = anim_db.get("animations", {})
	if not animations.has(current_anim):
		return

	var frames: Array = animations[current_anim]
	if frames.is_empty():
		return

	var cur_step: Dictionary = frames[anim_frame_index % frames.size()]
	var tick_duration := float(cur_step.get("duration", 12)) / 60.0
	if tick_duration <= 0.0:
		tick_duration = 0.16

	anim_timer += delta
	if anim_timer >= tick_duration:
		anim_timer -= tick_duration
		anim_frame_index = (anim_frame_index + 1) % frames.size()
		apply_frame()

func apply_frame():
	var animations: Dictionary = anim_db.get("animations", {})
	if not animations.has(current_anim):
		return
	var frames: Array = animations[current_anim]
	if frames.is_empty():
		return
	var f: Dictionary = frames[anim_frame_index % frames.size()]
	sprite.frame_coords = Vector2i(int(f["col"]), int(f["row"]))
