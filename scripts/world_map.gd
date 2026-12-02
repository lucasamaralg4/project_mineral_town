extends Node2D

## WorldMap - Cena genérica que carrega QUALQUER mapa do FoMT.
##
## Monta o fundo (PNG renderizado do ROM), a colisão real (grade 8x8 extraída
## da ROM, mesclada em retângulos) e o jogador no ponto de entrada certo.
## Transições de borda vêm de data/map_links.json.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const ANIMAL_ACTOR_SCENE := preload("res://scenes/animal_actor.tscn")

## Usado quando a cena é aberta direto no editor / sem viagem pendente.
@export var editor_map_id: int = 4

var map_id: int = 0
var map_info: Dictionary = {}
var size_px: Vector2 = Vector2.ZERO

var player: CharacterBody2D = null
var walls: StaticBody2D = null
var ysort_entities: Node2D = null
var _traveling: bool = false
var _has_spawn_override: bool = false
var _pending_spawn_pos: Vector2 = Vector2.ZERO

## Evita re-disparar uma transição logo que o jogador aparece no tile de chegada.
var _spawn_grace: float = 0.6
## Trava de porta: exige soltar a direção antes de outra porta disparar.
var _door_latched: bool = false

func _ready() -> void:
	# Consome a viagem pendente AQUI (e nao no _exit_tree): a cena antiga sai
	# antes da nova entrar, entao limpar no _exit_tree apagaria o destino.
	if GameManager.has_pending_travel:
		map_id = GameManager.pending_map_id
		_has_spawn_override = true
		_pending_spawn_pos = GameManager.pending_spawn
		GameManager.has_pending_travel = false
	else:
		map_id = editor_map_id

	map_info = MapDatabase.get_map(map_id)
	if map_info.is_empty():
		push_error("[WorldMap] mapa %d nao encontrado" % map_id)
		return

	size_px = MapDatabase.map_size_px(map_id)

	_build_background()
	_build_foreground()
	_build_collisions()
	_build_entity_layer()
	_build_machines()
	_build_cottages()
	_spawn_forageables()
	_spawn_npcs()
	_spawn_animals()
	_spawn_player()
	_setup_camera()
	GameManager.time_tick.connect(_on_time_tick)

	GameManager.current_map_id = map_id
	GameManager.current_map_is_interior = not MapDatabase.is_outdoor(map_id)
	GameManager.current_map_name = MapDatabase.map_name(map_id)
	GameManager.map_changed.emit(GameManager.current_map_name)

	var day_night = get_node_or_null("/root/DayNightManager")
	if day_night:
		day_night.set_interior(GameManager.current_map_is_interior)

	# A viagem escureceu a tela; clareia de volta com mosaico GBA sem mover o Pete
	if GameManager.has_meta("fade_in_on_load"):
		GameManager.remove_meta("fade_in_on_load")
		_play_arrival_fade_in()

	print("[WorldMap] %s (%d) %dx%d px | interior=%s" % [
		GameManager.current_map_name, map_id, int(size_px.x), int(size_px.y),
		str(GameManager.current_map_is_interior)
	])

func _build_background() -> void:
	var path := MapDatabase.background_for(map_id)
	if path == "" or not ResourceLoader.exists(path):
		push_warning("[WorldMap] sem background para o mapa %d" % map_id)
		return

	var sprite := Sprite2D.new()
	sprite.name = "Background"
	sprite.texture = load(path)
	sprite.centered = false
	sprite.z_index = 0
	add_child(sprite)

	var is_w := (String(GameManager.SEASON_FULL_NAMES[GameManager.season]) == "Winter")
	var anim_id := map_id
	if is_w and map_id in [0, 6, 8, 14]:
		anim_id = map_id + 1
	elif not is_w and map_id in [1, 7, 9, 15]:
		anim_id = map_id - 1
	var water_anim_script = preload("res://scripts/rom_water_animator.gd")
	var water_anim: Node2D = water_anim_script.new()
	water_anim.name = "ROMWaterAnim"
	water_anim.z_index = 0
	water_anim.setup(anim_id)
	add_child(water_anim)


func _build_foreground() -> void:
	var path: String = MapDatabase.foreground_for(map_id)
	if path == "" or not ResourceLoader.exists(path):
		return

	var sprite := Sprite2D.new()
	sprite.name = "Foreground"
	sprite.texture = load(path)
	sprite.centered = false
	sprite.z_index = 10
	add_child(sprite)


func _build_entity_layer() -> void:
	ysort_entities = Node2D.new()
	ysort_entities.name = "YSortEntities"
	ysort_entities.y_sort_enabled = true
	ysort_entities.z_index = 1
	add_child(ysort_entities)


## Instancia as maquinas compraveis do galinheiro/celeiro apenas quando ja foram
## adquiridas, com Y-sort e colisao propria.
func _build_machines() -> void:
	if map_id in [36, 37] and GameManager.has_mayo_maker:
		_spawn_machine("res://assets/tilesets/interiors/machine_mayo.png", Vector2(18, 24), Rect2(18, 52, 26, 18), "MayoMaker")
	elif map_id in [38, 39]:
		if GameManager.has_cheese_maker:
			_spawn_machine("res://assets/tilesets/interiors/machine_cheese.png", Vector2(66, 24), Rect2(66, 52, 22, 18), "CheeseMaker")
		if GameManager.has_yarn_maker:
			_spawn_machine("res://assets/tilesets/interiors/machine_yarn.png", Vector2(98, 24), Rect2(98, 52, 22, 18), "YarnMaker")


func _spawn_machine(tex_path: String, img_pos: Vector2, col_rect: Rect2, node_name: String) -> void:
	if not ResourceLoader.exists(tex_path):
		return
	var tex := load(tex_path) as Texture2D
	if tex == null:
		return

	var h := float(tex.get_height())
	var holder := Node2D.new()
	holder.name = node_name
	holder.position = Vector2(img_pos.x, img_pos.y + h)
	var parent_node: Node = ysort_entities if ysort_entities else self
	parent_node.add_child(holder)

	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.centered = false
	sprite.offset = Vector2(0, -h)
	holder.add_child(sprite)

	var body := StaticBody2D.new()
	body.name = node_name + "Body"
	body.collision_layer = 2
	body.collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = col_rect.size
	var collider := CollisionShape2D.new()
	collider.shape = shape
	collider.position = col_rect.position + col_rect.size * 0.5
	body.add_child(collider)
	add_child(body)


## Instancia as 3 casas desbloqueaveis do protagonista apenas quando compradas/desbloqueadas.
func _build_cottages() -> void:
	var is_winter := String(GameManager.SEASON_FULL_NAMES[GameManager.season]) == "Winter"
	var suffix := "_winter.png" if is_winter else ".png"
	var base := "res://assets/tilesets/world/buildings/"
	if map_id in [6, 7] and GameManager.has_town_cottage:
		_spawn_machine(base + "town_cottage" + suffix, Vector2(480, 0), Rect2(496, 16, 80, 82), "TownCottage")
	elif map_id in [14, 15] and GameManager.has_mountain_cottage:
		_spawn_machine(base + "mountain_cottage" + suffix, Vector2(288, 16), Rect2(304, 48, 96, 84), "MountainCottage")
	elif map_id in [8, 9] and GameManager.has_beach_cottage:
		_spawn_machine(base + "beach_cottage" + suffix, Vector2(184, 416), Rect2(224, 432, 88, 66), "BeachCottage")

func _build_collisions() -> void:
	walls = StaticBody2D.new()
	walls.name = "Walls"
	walls.collision_layer = 2
	walls.collision_mask = 0
	add_child(walls)

	var rects := MapDatabase.build_solid_colliders(map_id, walls)
	print("[WorldMap] %d retangulos de colisao" % rects)

func _spawn_npcs() -> void:
	var count := NPCScheduler.sync_map_npcs(map_id, ysort_entities, true)
	if count > 0:
		print("[WorldMap] %d NPC(s) ativos no mapa %d" % [count, map_id])

var _forage_nodes: Array = []

func _spawn_forageables() -> void:
	_forage_nodes.clear()
	var slots := GameManager.get_active_forageables_for_map(map_id)
	if slots.is_empty():
		return
	var parent_node: Node = ysort_entities if ysort_entities else self
	for slot in slots:
		var slot_id := int(slot.get("slot_id", -1))
		var item_id := String(slot.get("item_id", ""))
		var is_obs := bool(slot.get("is_obstacle", false))
		var w := float(slot.get("width", 16))
		var h := float(slot.get("height", 16))
		var px := float(slot.get("x", 0))
		var py := float(slot.get("y", 0))

		var node := Node2D.new()
		node.name = "Forage_%d_%s" % [slot_id, item_id]
		node.position = Vector2(px + w * 0.5, py + h)
		node.set_meta("slot_id", slot_id)
		node.set_meta("item_id", item_id)
		node.set_meta("is_obstacle", is_obs)
		node.set_meta("tool", String(slot.get("tool", "")))
		node.set_meta("min_power", int(slot.get("min_power", 0)))
		node.set_meta("lumber", int(slot.get("lumber", 0)))
		node.set_meta("rect", Rect2(px, py, w, h))

		var tex: Texture2D = null
		if is_obs:
			var obs_path := "res://assets/tilesets/crops/boulder_32x32.png"
			if item_id == "stump":
				obs_path = "res://assets/tilesets/crops/stump_32x32.png"
			if ResourceLoader.exists(obs_path):
				tex = load(obs_path) as Texture2D
		else:
			if item_id == "branches":
				var br_path := "res://assets/tilesets/crops/branch.png"
				if ResourceLoader.exists(br_path):
					tex = load(br_path) as Texture2D
			if tex == null:
				var def := GameManager.get_item_def(item_id)
				var icon_path := GameManager.get_item_icon_path(int(def.get("icon_id", 457)))
				if ResourceLoader.exists(icon_path):
					tex = load(icon_path) as Texture2D

		if tex != null:
			var spr := Sprite2D.new()
			spr.texture = tex
			spr.centered = true
			if is_obs:
				spr.scale = Vector2(w / maxf(1.0, float(tex.get_width())), h / maxf(1.0, float(tex.get_height())))
				spr.position = Vector2(0, -h * 0.5)
			else:
				spr.position = Vector2(0, -h * 0.5)
			node.add_child(spr)

		var body := StaticBody2D.new()
		body.collision_layer = 2
		body.collision_mask = 0
		var shape := RectangleShape2D.new()
		shape.size = Vector2(w, h)
		var col := CollisionShape2D.new()
		col.shape = shape
		col.position = Vector2(0, -h * 0.5)
		body.add_child(col)
		node.add_child(body)

		parent_node.add_child(node)
		_forage_nodes.append(node)

	print("[WorldMap] %d coletavel(is)/obstaculo(s) ativos no mapa %d" % [_forage_nodes.size(), map_id])

func _find_forage_in_front(include_obstacles: bool = false) -> Node2D:
	if player == null:
		return null
	var f := Vector2(player.facing_vector)
	var probe := player.global_position + f * 14.0
	var probe_rect := Rect2(probe - Vector2(10, 10), Vector2(20, 20))
	for node in _forage_nodes:
		if not is_instance_valid(node):
			continue
		var is_obs := bool(node.get_meta("is_obstacle", false))
		if is_obs and not include_obstacles:
			continue
		var r: Rect2 = node.get_meta("rect")
		if r.intersects(probe_rect):
			return node
	return null

func _on_player_tool_action(tool_name: String, _target_tile: Vector2i) -> void:
	var tool_key := tool_name.to_lower()
	if tool_key == "bell":
		AudioManager.play_sfx("bell")
		for node in get_tree().get_nodes_in_group("animals"):
			if is_instance_valid(node) and node.has_method("call_toward"):
				var sp := String(node.get("species"))
				if sp == "cow" or sp == "sheep":
					node.call_toward(player.global_position)
		return

	if tool_key in ["brush", "milker", "clipper", "animal_medicine", "cow_miracle_potion", "sheep_miracle_potion"]:
		var animal := _find_animal_in_front()
		if animal != null and animal.has_method("apply_tool"):
			var res: Dictionary = animal.apply_tool(tool_name, player.global_position)
			if bool(res.get("handled", false)):
				var prod_id := String(res.get("item_id", ""))
				if prod_id != "" and GameManager.held_item.is_empty():
					player.pickup_crop(prod_id)
				return

	if tool_key != "axe" and tool_key != "hammer":
		return
	var node := _find_forage_in_front(true)
	if node == null:
		return
	var req_tool := String(node.get_meta("tool", ""))
	if req_tool != tool_key:
		return
	var min_power := int(node.get_meta("min_power", 1))
	var tool_level := int(GameManager.equipped_tool.get("level", 1))
	if tool_level < min_power:
		return
	var slot_id := int(node.get_meta("slot_id"))
	var lumber_gain := int(node.get_meta("lumber", 0))
	GameManager.mark_forage_cleared(slot_id)
	if lumber_gain > 0:
		GameManager.add_lumber(lumber_gain)
	_forage_nodes.erase(node)
	node.queue_free()

func _on_time_tick(_s, _d, _w, _h, _m) -> void:
	if is_inside_tree() and ysort_entities:
		NPCScheduler.sync_map_npcs(map_id, ysort_entities, false)

func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate()
	player.name = "Player"
	if ysort_entities:
		ysort_entities.add_child(player)
	else:
		add_child(player)

	var anchor := size_px * 0.5
	if _has_spawn_override:
		anchor = _pending_spawn_pos

	var spawn := MapDatabase.find_spawn_point(map_id, anchor)
	player.global_position = spawn
	player.target_step_pos = spawn
	player.is_moving_step = false
	if GameManager.has_meta("pending_facing"):
		var f_id := int(GameManager.get_meta("pending_facing"))
		GameManager.remove_meta("pending_facing")
		var vec := _facing_vec_from_id(f_id)
		player.apply_facing_from_vec(vec)
		var idle_prefix := "carry_idle_" if not GameManager.held_item.is_empty() else "idle_"
		player.set_anim(idle_prefix + player.get_facing_str())
	print("[WorldMap] spawn em %s" % str(spawn))
	if not player.tool_action.is_connected(_on_player_tool_action):
		player.tool_action.connect(_on_player_tool_action)

func _facing_vec_from_id(f_id: int) -> Vector2i:
	match f_id:
		0: return Vector2i(0, 1)   # Down
		1: return Vector2i(0, -1)  # Up
		2: return Vector2i(-1, 0)  # Left
		3: return Vector2i(1, 0)   # Right
	return Vector2i(0, 1)

func _setup_camera() -> void:
	# player.tscn nao traz Camera2D (as cenas e que adicionam); aqui criamos uma
	# presa ao jogador, senao a viewport fica fixa no canto superior esquerdo.
	var cam: Camera2D = player.get_node_or_null("Camera2D")
	if cam == null:
		cam = Camera2D.new()
		cam.name = "Camera2D"
		player.add_child(cam)

	cam.position_smoothing_enabled = false
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = int(size_px.x)
	cam.limit_bottom = int(size_px.y)
	cam.make_current()
	cam.reset_smoothing()
	cam.force_update_scroll()

# --- Interação (portas e placas) ---------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if GameManager.time_frozen or _traveling or player == null:
		return
	if event.is_action_pressed("btn_a"):
		_try_interact()

## Olha à frente do Pete: primeiro procura porta/ponto interativo PRESS do ROM
## (botão A na porta -> animação entrando na porta, ou Ofurô); senão mostra descrição de objeto.
func _try_interact() -> void:
	var door := _find_press_door_in_front()
	if not door.is_empty():
		get_viewport().set_input_as_handled()
		if String(door.get("special", "")) == "hot_spring":
			_enter_hot_spring()
		else:
			_enter_door(door)
		return

	var npc = NPCScheduler.find_npc_in_front(player.global_position, player.facing_vector, get_tree())
	if npc != null:
		get_viewport().set_input_as_handled()
		npc.face_toward(player.global_position)
		var speaker: String = npc.display_name if npc.display_name != "" else npc.character_id.capitalize()
		DialogueBox.open(speaker, npc.take_line(), npc.character_id)
		return

	if GameManager.held_item.is_empty():
		var egg_node := _find_egg_in_front()
		if egg_node != null:
			get_viewport().set_input_as_handled()
			var egg_idx := int(egg_node.get_meta("egg_idx"))
			var egg_item_id := GameManager.animals.collect_coop_egg(egg_idx)
			if egg_item_id != "":
				player.pickup_crop(egg_item_id, func():
					if is_instance_valid(egg_node):
						egg_node.queue_free()
				)
			return

	var animal := _find_animal_in_front()
	if animal != null:
		get_viewport().set_input_as_handled()
		var held_id := String(GameManager.held_item.get("id", ""))
		if (map_id in [36, 37]) and held_id == "chicken_feed":
			if GameManager.animals.feed_chicken(int(animal.get("animal_index"))):
				GameManager.held_item = {}
				GameManager.held_item_changed.emit({})
				AudioManager.play_sfx("select")
				return
		elif (map_id in [38, 39]) and held_id == "animal_fodder":
			if GameManager.animals.feed_barn_animal(int(animal.get("animal_index"))):
				GameManager.held_item = {}
				GameManager.held_item_changed.emit({})
				AudioManager.play_sfx("select")
				return
		animal.interact(player.global_position)
		return

	if GameManager.held_item.is_empty():
		var forage_node := _find_forage_in_front()
		if forage_node != null:
			get_viewport().set_input_as_handled()
			var slot_id := int(forage_node.get_meta("slot_id"))
			var item_id := String(forage_node.get_meta("item_id"))
			player.pickup_crop(item_id, func():
				GameManager.mark_forage_cleared(slot_id)
				if is_instance_valid(forage_node):
					forage_node.queue_free()
			)
			return

	var facing: Vector2i = player.facing_vector
	var probe := player.global_position + Vector2(facing) * 12.0
	var tx := int(floor(probe.x / 8.0))
	var ty := int(floor(probe.y / 8.0))

	if _try_handle_building_feed(tx, ty):
		return

	if _try_handle_rucksack_shop(tx, ty):
		return

	var text := _format_object_text(MapDatabase.object_text(map_id, tx, ty))
	if text == "":
		var cell := Vector2i(int(floor(probe.x / 16.0)), int(floor(probe.y / 16.0)))
		for dy in range(2):
			for dx in range(2):
				var found := _format_object_text(MapDatabase.object_text(map_id, cell.x * 2 + dx, cell.y * 2 + dy))
				if found != "":
					text = found
					break
			if text != "":
				break
	if text == "":
		return

	# Objeto examinável não tem falante: a caixa abre sem nameplate.
	DialogueBox.open("", text)

func _try_handle_building_feed(tx: int, ty: int) -> bool:
	var st = GameManager.story
	if st == null:
		return false
	var held_id := String(GameManager.held_item.get("id", ""))

	# Galinheiro (36/37): silo em tx=6..8, ty=3..5
	if map_id in [36, 37]:
		var near_bin := (tx >= 5 and tx <= 9 and ty >= 2 and ty <= 6)
		if near_bin:
			if held_id == "chicken_feed":
				st.coop["stored_bushel_count"] = int(st.coop.get("stored_bushel_count", 0)) + 1
				GameManager.held_item = {}
				GameManager.held_item_changed.emit({})
				AudioManager.play_sfx("select")
				return true
			elif GameManager.held_item.is_empty():
				if GameManager.animals.take_bushel_from_coop():
					player.pickup_crop("chicken_feed")
					return true
				DialogueBox.open("", "There is no Chicken Feed\nin the Feed Bin.")
				return true
		elif held_id == "chicken_feed":
			# Colocar ração no cocho alimenta a primeira galinha sem ração
			var chickens: Array = st.coop.get("chickens", [])
			for i in range(chickens.size()):
				if GameManager.animals.feed_chicken(i):
					GameManager.held_item = {}
					GameManager.held_item_changed.emit({})
					AudioManager.play_sfx("select")
					return true

	# Estábulo (38/39): silo em tx=16..18, ty=3..5
	if map_id in [38, 39]:
		var near_bin := (tx >= 15 and tx <= 19 and ty >= 2 and ty <= 6)
		if near_bin:
			if held_id == "animal_fodder":
				st.barn["stored_bushel_count"] = int(st.barn.get("stored_bushel_count", 0)) + 1
				GameManager.held_item = {}
				GameManager.held_item_changed.emit({})
				AudioManager.play_sfx("select")
				return true
			elif GameManager.held_item.is_empty():
				if GameManager.animals.take_bushel_from_barn():
					player.pickup_crop("animal_fodder")
					return true
				DialogueBox.open("", "There is no Animal Fodder\nin the Fodder Bin.")
				return true
		elif held_id == "animal_fodder":
			var animals: Array = st.barn.get("animals", [])
			for i in range(animals.size()):
				if GameManager.animals.feed_barn_animal(i):
					GameManager.held_item = {}
					GameManager.held_item_changed.emit({})
					AudioManager.play_sfx("select")
					return true

	return false

func _format_object_text(raw: String) -> String:
	if raw == "":
		return ""
	var st = GameManager.story
	if raw.begins_with("Amount of Chicken Feed"):
		var cnt: int = int(st.coop.get("stored_bushel_count", 0)) if st else 0
		return "Amount of Chicken Feed\n%d bushels" % cnt
	if raw.begins_with("Amount of Animal Fodder"):
		var cnt: int = int(st.barn.get("stored_bushel_count", 0)) if st else 0
		return "Amount of Animal Fodder\n%d bushels" % cnt
	if raw.begins_with("Pieces of Lumber"):
		return "Pieces of Lumber\n%d boards" % GameManager.lumber
	return raw

func _find_press_door_in_front() -> Dictionary:
	var f := Vector2(player.facing_vector)
	var perp := Vector2(-f.y, f.x)
	# Testa à frente do jogador (alcance de 6..20 px) cobrindo largura de 8 px para portas 16-32 px.
	for dist: float in [10.0, 16.0, 6.0, 20.0]:
		for lat: float in [0.0, -4.0, 4.0]:
			var pt: Vector2 = player.global_position + f * dist + perp * lat
			var d := MapDatabase.door_at(map_id, pt.x, pt.y)
			if not d.is_empty():
				return d
	return {}

func _play_arrival_fade_in() -> void:
	if player:
		player.is_acting = true
		player.velocity = Vector2.ZERO
	await HUD.fade_in(0.45, true)
	if is_inside_tree() and player and is_instance_valid(player):
		player.is_acting = false


func _set_player_idle_frozen() -> void:
	if player == null:
		return
	player.is_acting = true
	player.velocity = Vector2.ZERO
	var idle_prefix := "carry_idle_" if not GameManager.held_item.is_empty() else "idle_"
	player.set_anim(idle_prefix + player.get_facing_str())


func _enter_door(door: Dictionary) -> void:
	if _traveling or player.is_acting:
		return
	_traveling = true
	_set_player_idle_frozen()
	AudioManager.play_sfx("door_open")
	await HUD.fade_out(0.45, true)

	var raw_to := int(door.get("to", 0))
	var door_map := MapDatabase.resolve_season_map(raw_to)
	var sp: Array = door.get("spawn", [0, 0])
	var door_spawn := MapDatabase.find_spawn_point(
		door_map, Vector2(float(sp[0]), float(sp[1])))
	GameManager.set_meta("pending_facing", int(door.get("facing", 0)))
	print("[WorldMap] porta(A): %d -> %d em %s" % [map_id, door_map, str(door_spawn)])
	GameManager.travel_to(door_map, door_spawn)

func _enter_hot_spring() -> void:
	if _traveling or player.is_acting:
		return
	player.is_acting = true
	player.velocity = Vector2.ZERO
	AudioManager.play_sfx("door_open")
	await HUD.fade_out(0.30)
	GameManager.stamina = GameManager.max_stamina
	GameManager.fatigue = 0.0
	GameManager.stamina_changed.emit(GameManager.stamina, GameManager.fatigue)
	player.global_position = Vector2(856, 536)
	player.apply_facing_from_vec(Vector2i(0, 1))
	player.set_anim("idle_down")
	await HUD.fade_in(0.30)
	player.is_acting = false
	DialogueBox.open("", "Você tomou um banho quente no Ofurô!\nStamina totalmente restaurada.")

# --- Transições --------------------------------------------------------------

# --- Transições --------------------------------------------------------------

## Escolhe o destino quando o script tem vários warps. A regra é conservadora:
## usa o primeiro destino, e só troca se ele for a variante de INVERNO de um mapa
## externo (id ímpar) estando fora do inverno — aí procura a versão normal.
func _pick_destination(trigger: Dictionary) -> Array:
	var alts: Array = trigger.get("alts", [])
	if alts.is_empty():
		var spawn_raw: Array = trigger.get("spawn", [0, 0])
		return [int(trigger.get("to", 0)), spawn_raw[0], spawn_raw[1]]

	var first = alts[0]
	var is_winter: bool = GameManager.SEASON_FULL_NAMES[GameManager.season] == "Winter"
	if is_winter:
		return first

	var first_map := int(first[0])
	var is_winter_variant: bool = first_map <= MapDatabase.OUTDOOR_MAX_ID and first_map % 2 == 1
	if not is_winter_variant:
		return first

	for alt in alts:
		if not (alt is Array) or alt.size() < 3:
			continue
		var target := int(alt[0])
		if target > MapDatabase.OUTDOOR_MAX_ID or target % 2 == 0:
			return alt

	return first

func _physics_process(delta: float) -> void:
	if player == null or _traveling or player.is_acting:
		return

	if _spawn_grace > 0.0:
		_spawn_grace -= delta
		return

	# 1. Triggers STEP exatos do ROM (estradas, cavernas das minas, escadas, saidas de interiores)
	var trig := MapLinks.trigger_at(map_id, player.global_position, 7.0)
	if not trig.is_empty():
		var sp_arr: Array = trig.get("spawn", [0, 0])
		var dest_map := MapDatabase.resolve_season_map(int(trig.get("to", 0)))
		var dest_spawn := MapDatabase.find_spawn_point(
			dest_map, Vector2(float(sp_arr[0]), float(sp_arr[1])))
		if dest_map != map_id:
			_traveling = true
			_set_player_idle_frozen()
			GameManager.set_meta("pending_facing", int(trig.get("facing", 0)))
			var is_exiting_interior := MapDatabase.is_outdoor(dest_map) and not MapDatabase.is_outdoor(map_id)
			if is_exiting_interior:
				GameManager.set_meta("is_exiting_exterior", true)
				AudioManager.play_sfx("door_open")
			print("[WorldMap] step trigger: %d -> %d em %s" % [map_id, dest_map, str(dest_spawn)])
			await HUD.fade_out(0.45, true)
			GameManager.travel_to(dest_map, dest_spawn)
			return

	# 2. Saída de borda (fallback derivado dos triggers externos do ROM)
	var link := MapLinks.transition_for(map_id, player.global_position, size_px)
	if link.is_empty():
		return

	_traveling = true
	_set_player_idle_frozen()
	var target_map := MapDatabase.resolve_season_map(int(link.get("to", 0)))
	var anchor: Array = link.get("anchor", [0, 0])
	var spawn := MapDatabase.find_spawn_point(
		target_map, Vector2(float(anchor[0]), float(anchor[1])))
	GameManager.set_meta("pending_facing", int(link.get("facing", 0)))

	print("[WorldMap] saindo de %d para %d em %s" % [map_id, target_map, str(spawn)])
	await HUD.fade_out(0.38, true)
	GameManager.travel_to(target_map, spawn)

# --- Animais (Coop 36/37 & Barn 38/39) --------------------------------------

var _egg_nodes: Array = []

func _spawn_animals() -> void:
	_egg_nodes.clear()
	if ysort_entities == null or GameManager.story == null:
		return

	if map_id in [36, 37]:
		var chickens: Array = GameManager.story.coop.get("chickens", [])
		for i in range(chickens.size()):
			var actor := ANIMAL_ACTOR_SCENE.instantiate()
			actor.species = "chicken"
			actor.animal_index = i
			actor.position = Vector2(72 + (i % 4) * 28, 88 + int(i / 4) * 32)
			ysort_entities.add_child(actor)

		var eggs: Array = GameManager.story.coop.get("eggs", [])
		for e_idx in range(eggs.size()):
			var egg_def: Dictionary = GameManager.get_item_def("regular_quality_egg")
			var icon_path := GameManager.get_item_icon_path(int(egg_def.get("icon_id", 133)))
			var sp := Sprite2D.new()
			if ResourceLoader.exists(icon_path):
				sp.texture = load(icon_path)
			sp.position = Vector2(64 + (e_idx % 4) * 24, 112 + int(e_idx / 4) * 20)
			sp.set_meta("egg_idx", e_idx)
			sp.add_to_group("coop_eggs")
			ysort_entities.add_child(sp)
			_egg_nodes.append(sp)

	elif map_id in [38, 39]:
		var animals: Array = GameManager.story.barn.get("animals", [])
		for i in range(animals.size()):
			var a: Dictionary = animals[i]
			var actor := ANIMAL_ACTOR_SCENE.instantiate()
			actor.species = String(a.get("species", "cow"))
			actor.animal_index = i
			actor.position = Vector2(68 + (i % 4) * 36, 92 + int(i / 4) * 38)
			ysort_entities.add_child(actor)

func _find_animal_in_front() -> Node:
	if player == null:
		return null
	var probe := player.global_position + Vector2(player.facing_vector) * 18.0
	var best: Node = null
	var best_d := 24.0
	for node in get_tree().get_nodes_in_group("animals"):
		if not is_instance_valid(node):
			continue
		var d := probe.distance_to(node.global_position)
		if d < best_d:
			best_d = d
			best = node
	return best

func _find_egg_in_front() -> Node:
	if player == null:
		return null
	var probe := player.global_position + Vector2(player.facing_vector) * 16.0
	for node in _egg_nodes:
		if is_instance_valid(node) and probe.distance_to(node.global_position) <= 20.0:
			return node
	return null


## Supermarket (Map 25, Script #0478 em 0x08310E88): compra de Rucksack (3000G -> 4 slots, 5000G -> 8 slots).
func _try_handle_rucksack_shop(tx: int, ty: int) -> bool:
	if map_id != 25:
		return false
	if MapDatabase.interaction_script(map_id, tx, ty) != 478:
		return false
	_open_rucksack_shop()
	return true


func _open_rucksack_shop() -> void:
	var vm_cls = load("res://scripts/rom_script_engine.gd")
	var vm = vm_cls.new()
	var choice_cb := func(speaker: String, prompt: String, opt0: String, opt1: String) -> int:
		DialogueBox.open(speaker, prompt, speaker.to_lower())
		DialogueBox.hold_open = true
		var bought: bool = await _run_shop_buy_choice(opt0, opt1)
		DialogueBox.hold_open = false
		if DialogueBox.is_open:
			DialogueBox.close()
		return 1 if bought else 2
	await vm.run_script(479, {"npc_state": 15, "choice_cb": choice_cb}, 0x1E9D)


func _run_shop_buy_choice(opt0: String = "Buy", opt1: String = "Don't buy") -> bool:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)

	var box := NinePatchRect.new()
	box.texture = load("res://assets/ui/naming_rom/panel_9patch.png")
	box.position = Vector2(146, 26)
	box.size = Vector2(84, 42)
	box.patch_margin_left = 8
	box.patch_margin_top = 8
	box.patch_margin_right = 8
	box.patch_margin_bottom = 8
	layer.add_child(box)

	var font_res: Font = load("res://assets/fonts/m5x7.ttf")
	var opt_buy := Label.new()
	opt_buy.text = opt0
	opt_buy.position = Vector2(20, 6)
	opt_buy.add_theme_font_override("font", font_res)
	opt_buy.add_theme_font_size_override("font_size", 16)
	opt_buy.add_theme_color_override("font_color", Color(0.22, 0.12, 0.05))
	box.add_child(opt_buy)

	var opt_no := Label.new()
	opt_no.text = opt1
	opt_no.position = Vector2(20, 21)
	opt_no.add_theme_font_override("font", font_res)
	opt_no.add_theme_font_size_override("font_size", 16)
	opt_no.add_theme_color_override("font_color", Color(0.22, 0.12, 0.05))
	box.add_child(opt_no)

	var hand := TextureRect.new()
	hand.stretch_mode = TextureRect.STRETCH_KEEP
	hand.texture = load("res://assets/ui/cursor/hand_cursor_f0.png")
	hand.position = Vector2(6, 7)
	box.add_child(hand)

	var cursor := 0
	var done := false
	while not done and is_inside_tree():
		hand.position = Vector2(6, 7 + cursor * 15)
		await get_tree().process_frame
		if Input.is_action_just_pressed("ui_up") or Input.is_action_just_pressed("ui_down"):
			cursor = 1 - cursor
			AudioManager.play_sfx("cursor")
		elif Input.is_action_just_pressed("btn_a") or Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_ENTER) or Input.is_key_pressed(KEY_SPACE):
			done = true
			AudioManager.play_sfx("select")
		elif Input.is_action_just_pressed("btn_b") or Input.is_key_pressed(KEY_X) or Input.is_key_pressed(KEY_ESCAPE):
			cursor = 1
			done = true
			AudioManager.play_sfx("cancel")

	layer.queue_free()
	return cursor == 0
