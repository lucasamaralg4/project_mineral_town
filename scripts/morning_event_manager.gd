extends Node

## MorningEventManager - Gerencia eventos matinais na porta da casa da fazenda
## extraidos de script_0357 (0x082DED94) da ROM.

const EVENTS_DB := "res://data/morning_door_events.json"
static var _events_cache: Array = []
static var _events_loaded: bool = false

var _choice_active: bool = false
var _choice_cursor: int = 0
var _choice_done: bool = false

var _walk_spr: Sprite2D = null
var _walk_anims: Dictionary = {}
var _walk_anim_name: String = ""
var _walk_timer: float = 0.0
var _walk_frame: int = 0


static func _load_events() -> Array:
	if _events_loaded:
		return _events_cache
	_events_loaded = true
	if not FileAccess.file_exists(EVENTS_DB):
		return _events_cache
	var f := FileAccess.open(EVENTS_DB, FileAccess.READ)
	if f == null:
		return _events_cache
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		var arr = parsed.get("events", [])
		if arr is Array:
			_events_cache = arr
	return _events_cache


func find_pending_event() -> Dictionary:
	var gm = get_node_or_null("/root/GameManager")
	if gm == null or gm.story == null:
		return {}
	if gm.hour >= 12:
		return {}

	var day_key := "%d_%d_%d" % [gm.year, int(gm.season), gm.day]
	if String(gm.get_meta("morning_door_checked_day", "")) == day_key:
		return {}

	var events := _load_events()
	var global_day: int = (int(gm.year) - 1) * 120 + int(gm.season) * 30 + int(gm.day)
	for ev in events:
		if not (ev is Dictionary):
			continue
		var eid := String(ev.get("id", ""))
		if eid == "":
			continue
		if bool(ev.get("once", true)) and gm.story.has_seen_event(eid):
			continue
		if gm.year < int(ev.get("min_year", 1)):
			continue
		if global_day < int(ev.get("min_day_global", 1)):
			continue
		var req_season := int(ev.get("season", -1))
		if req_season >= 0 and int(gm.season) != req_season:
			continue
		var req_day := int(ev.get("day", -1))
		if req_day >= 1 and gm.day != req_day:
			continue
		if bool(ev.get("require_no_horse", false)) and bool(gm.story.has_horse):
			continue
		if bool(ev.get("require_horse", false)) and not bool(gm.story.has_horse):
			continue
		var req_met := String(ev.get("require_met", ""))
		if req_met != "" and (gm.relationships == null or not gm.relationships.has_met(req_met)):
			continue
		return ev
	return {}


func try_run_pending_event(farm_scene: Node) -> bool:
	var gm = get_node_or_null("/root/GameManager")
	if gm == null or gm.story == null:
		return false
	var ev := find_pending_event()
	if ev.is_empty():
		return false

	var day_key := "%d_%d_%d" % [gm.year, int(gm.season), gm.day]
	gm.set_meta("morning_door_checked_day", day_key)

	var was_cutscene := bool(gm.in_cutscene)
	var was_frozen := bool(gm.time_frozen)
	gm.in_cutscene = true
	gm.time_frozen = true

	var npc_id := String(ev.get("npc_id", "thomas"))
	var npc_name := String(ev.get("npc_name", "Villager"))
	var emo := String(ev.get("emotion", "neutral"))
	var anim_data := _load_npc_anims(npc_id)
	var visitor := _spawn_visitor_sprite(farm_scene, npc_id, Vector2(319, 0), anim_data, "idle_down")
	if visitor != null:
		await _walk_visitor(visitor, anim_data, "walk_down", "idle_down", Vector2(319, 0), Vector2(319, 145), 1.50)
		await _walk_visitor(visitor, anim_data, "walk_left", "idle_up", Vector2(319, 145), Vector2(228, 145), 0.95)

	var dlg = get_node_or_null("/root/DialogueBox")
	var horse_name := String(gm.story.horse.get("name", "Horse"))
	var pages: Array = ev.get("pages", [])
	for p in pages:
		var txt := String(p).replace("{player}", gm.player_name).replace("{horse}", horse_name)
		if dlg:
			dlg.open(npc_name, txt, npc_id, emo)
			await dlg.finished

	var choice_prompt := String(ev.get("choice_prompt", ""))
	var accepted := true
	if choice_prompt != "" and dlg:
		dlg.open(npc_name, choice_prompt, npc_id, emo)
		dlg.hold_open = true
		await dlg.finished
		accepted = await _run_yes_no_choice()
		dlg.close()

	_apply_event_effect(farm_scene, ev, accepted)
	if bool(ev.get("once", true)):
		gm.story.mark_event_seen(String(ev.get("id", "")))

	if visitor != null and is_instance_valid(visitor):
		await _walk_visitor(visitor, anim_data, "walk_right", "idle_right", Vector2(228, 145), Vector2(319, 145), 0.95)
		await _walk_visitor(visitor, anim_data, "walk_up", "idle_up", Vector2(319, 145), Vector2(319, 0), 1.50)
		if is_instance_valid(visitor):
			visitor.queue_free()

	gm.in_cutscene = was_cutscene
	gm.time_frozen = was_frozen
	return true


func _apply_event_effect(farm_scene: Node, ev: Dictionary, accepted: bool) -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm == null or gm.story == null:
		return
	var eff := String(ev.get("effect", "none"))
	if eff == "give_horse":
		gm.story.has_horse = true
		gm.story.horse["name"] = "Horse"
		if farm_scene != null and farm_scene.has_method("_spawn_farm_pets"):
			farm_scene._spawn_farm_pets()
	elif eff == "buy_item" and accepted:
		var cost: int = int(ev.get("choice_cost", 0))
		var item_id: String = String(ev.get("choice_item", ""))
		if int(gm.gold) >= cost and item_id != "":
			var item_def: Dictionary = gm.get_item_def(item_id)
			if not item_def.is_empty():
				gm.gold = int(gm.gold) - cost
				gm.add_item_to_rucksack(item_def)
	elif eff == "buy_vase" and accepted:
		var cost: int = int(ev.get("choice_cost", 0))
		if int(gm.gold) >= cost:
			gm.gold = int(gm.gold) - cost
			gm.story.farm_house["has_vase"] = true


func _load_npc_anims(npc_id: String) -> Dictionary:
	var anim_path := "res://assets/sprites/characters/%s/animations.json" % npc_id
	if not FileAccess.file_exists(anim_path):
		return {}
	var f := FileAccess.open(anim_path, FileAccess.READ)
	if f == null:
		return {}
	var data = JSON.parse_string(f.get_as_text())
	if data is Dictionary:
		return data
	return {}


func _apply_npc_frame(spr: Sprite2D, npc_data: Dictionary, anim_name: String, frame_idx: int) -> void:
	var anims: Dictionary = npc_data.get("animations", {})
	var frames: Array = anims.get(anim_name, anims.get("idle_up", anims.get("idle_down", [])))
	if frames.is_empty():
		return
	var cs: Array = npc_data.get("cell_size", [64, 64])
	var cw: float = float(cs[0]) if cs.size() >= 2 else 64.0
	var ch: float = float(cs[1]) if cs.size() >= 2 else 64.0
	var fd = frames[frame_idx % frames.size()]
	if fd is Dictionary:
		var col: float = float(fd.get("col", 0))
		var row: float = float(fd.get("row", 0))
		spr.region_rect = Rect2(col * cw, row * ch, cw, ch)


func _spawn_visitor_sprite(farm_scene: Node, npc_id: String, pos: Vector2, npc_data: Dictionary, start_anim: String) -> Sprite2D:
	if farm_scene == null:
		return null
	var sheet_path := "res://assets/sprites/characters/%s/sheet.png" % npc_id
	if not ResourceLoader.exists(sheet_path):
		return null
	var spr := Sprite2D.new()
	spr.name = "MorningVisitor_%s" % npc_id
	spr.texture = load(sheet_path)
	spr.centered = false
	var anc: Array = npc_data.get("anchor", [32, 48])
	spr.offset = Vector2(-float(anc[0]), -float(anc[1])) if anc.size() >= 2 else Vector2(-32, -48)
	spr.position = pos
	spr.z_index = 2
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.region_enabled = true
	spr.region_rect = Rect2(0, 0, 64, 64)
	_apply_npc_frame(spr, npc_data, start_anim, 0)
	farm_scene.add_child(spr)
	return spr


func _process(delta: float) -> void:
	if _walk_spr != null and is_instance_valid(_walk_spr):
		_walk_timer += delta
		if _walk_timer >= 0.14:
			_walk_timer = 0.0
			_walk_frame += 1
			_apply_npc_frame(_walk_spr, _walk_anims, _walk_anim_name, _walk_frame)


func _walk_visitor(spr: Sprite2D, anims: Dictionary, walk_anim: String, idle_anim: String, from_pos: Vector2, to_pos: Vector2, duration: float) -> void:
	if not is_instance_valid(spr):
		return
	spr.position = from_pos
	_walk_spr = spr
	_walk_anims = anims
	_walk_anim_name = walk_anim
	_walk_timer = 0.0
	_walk_frame = 0
	_apply_npc_frame(spr, anims, walk_anim, 0)
	var tw := create_tween()
	tw.tween_property(spr, "position", to_pos, duration)
	await tw.finished
	_walk_spr = null
	if is_instance_valid(spr):
		spr.position = to_pos
		_apply_npc_frame(spr, anims, idle_anim, 0)


func _run_yes_no_choice() -> bool:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)

	var box := NinePatchRect.new()
	var box_tex = load("res://assets/ui/naming_rom/panel_9patch.png")
	box.texture = box_tex
	box.position = Vector2(156, 26)
	box.size = Vector2(72, 42)
	box.patch_margin_left = 8
	box.patch_margin_top = 8
	box.patch_margin_right = 8
	box.patch_margin_bottom = 8
	layer.add_child(box)

	var overlay := _YesNoOverlay.new()
	overlay.size = Vector2(72, 42)
	box.add_child(overlay)

	var hand := TextureRect.new()
	hand.stretch_mode = TextureRect.STRETCH_KEEP
	var htex = load("res://assets/ui/cursor/hand_cursor_f0.png")
	if htex:
		hand.texture = htex
	hand.position = Vector2(6, 7)
	box.add_child(hand)

	_choice_active = true
	_choice_cursor = 0
	_choice_done = false
	while not _choice_done:
		hand.position = Vector2(6, 7 + _choice_cursor * 16)
		await get_tree().process_frame

	_choice_active = false
	layer.queue_free()
	return _choice_cursor == 0


func _unhandled_input(event: InputEvent) -> void:
	if not _choice_active:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_W, KEY_UP, KEY_S, KEY_DOWN]:
			_choice_cursor = 1 - _choice_cursor
			var am = get_node_or_null("/root/AudioManager")
			if am: am.play_sfx("cursor")
			get_viewport().set_input_as_handled()
		elif event.keycode in [KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			_choice_done = true
			var am = get_node_or_null("/root/AudioManager")
			if am: am.play_sfx("select")
			get_viewport().set_input_as_handled()
		elif event.keycode in [KEY_X, KEY_ESCAPE]:
			_choice_cursor = 1
			_choice_done = true
			var am = get_node_or_null("/root/AudioManager")
			if am: am.play_sfx("cancel")
			get_viewport().set_input_as_handled()


class _YesNoOverlay extends Control:
	func _draw() -> void:
		var font_tex: Texture2D = load("res://assets/ui/naming_rom/rom_font.png")
		if font_tex == null:
			return
		for word_i in range(2):
			var word := "Yes" if word_i == 0 else "No"
			var wy := 7.0 + float(word_i) * 16.0
			for ci in range(word.length()):
				var code: int = word.unicode_at(ci) & 0xFF
				var gx := float((code % 16) * 8)
				var gy := float((code / 16) * 12)
				draw_texture_rect_region(font_tex, Rect2(22.0 + float(ci) * 8.0, wy, 8, 12), Rect2(gx, gy, 8, 12))
