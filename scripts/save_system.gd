extends Node

## SaveSystem - Persistencia do remake (1 slot, JSON legivel).
##
## Grava o estado completo do jogo em `user://save_slot_1.json`:
## data/hora, clima, ouro, envio pendente, stamina/fadiga, mochila inteira,
## item na mao, ferramenta equipada e as 1075 celulas da fazenda.
##
## O jogo carrega automaticamente no boot se existir save, e salva sozinho
## toda vez que o Pete dorme.

const SAVE_PATH := "user://save_slot_1.json"
const SAVE_VERSION := 2

var active_slot: int = 1

signal game_saved
signal game_loaded

## Mapa em que o save foi gravado ("Farm Field" / "Farm House"), usado para
## reabrir o jogo no mesmo lugar.
var last_saved_map: String = ""

## Usado uma unica vez no boot: a cena principal (fazenda) consulta isto para
## nao ser construida quando o save era dentro de casa.
var _pending_boot_map: String = ""

func _ready() -> void:
	if String(ProjectSettings.get_setting("application/run/main_scene", "")) == "res://scenes/intro_cutscene.tscn":
		return
	if not has_save():
		print("[SaveSystem] Nenhum save em %s - comecando um jogo novo." % save_path_absolute())
		return

	if load_game():
		print("[SaveSystem] Save carregado de %s" % save_path_absolute())
		_pending_boot_map = last_saved_map
		call_deferred("_restore_map_after_boot")
	else:
		print("[SaveSystem] Save invalido em %s - comecando um jogo novo." % save_path_absolute())

# --- API ---------------------------------------------------------------------

func slot_path(slot: int = -1) -> String:
	var s := active_slot if slot < 1 else clampi(slot, 1, 2)
	return "user://save_slot_%d.json" % s

func has_save(slot: int = -1) -> bool:
	return FileAccess.file_exists(slot_path(slot))

func get_slot_summary(slot: int) -> Dictionary:
	var p := slot_path(slot)
	if not FileAccess.file_exists(p):
		return {"exists": false}
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return {"exists": false}
	var json := JSON.new()
	if json.parse(f.get_as_text()) != OK or not (json.data is Dictionary):
		return {"exists": false}
	var d: Dictionary = json.data
	var t: Dictionary = d.get("time", {})
	var m: Dictionary = d.get("money", {})
	return {
		"exists": true,
		"player_name": String(d.get("player_name", "Pete")),
		"farm_name": String(d.get("farm_name", "Mineral")),
		"year": int(t.get("year", 1)),
		"season": int(t.get("season", 0)),
		"day": int(t.get("day", 1)),
		"weekday": int(t.get("weekday", 0)),
		"gold": int(m.get("gold", 500)),
	}

func save_path_absolute(slot: int = -1) -> String:
	return ProjectSettings.globalize_path(slot_path(slot))

func delete_save(slot: int = -1) -> void:
	if not has_save(slot):
		return
	DirAccess.remove_absolute(save_path_absolute(slot))
	print("[SaveSystem] Save apagado.")

func save_game(slot: int = -1) -> bool:
	var path := slot_path(slot)
	var data := _build_save_dict()
	var text := JSON.stringify(data, "\t")

	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("[SaveSystem] Nao foi possivel abrir %s para escrita." % path)
		return false
	file.store_string(text)
	file.close()

	print("[SaveSystem] Jogo salvo (%d KB) em %s" % [int(text.length() / 1024), save_path_absolute(slot)])
	game_saved.emit()
	return true

func load_game(slot: int = -1) -> bool:
	var path := slot_path(slot)
	if not has_save(slot):
		return false

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("[SaveSystem] Nao foi possivel abrir %s para leitura." % path)
		return false
	var text := file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(text) != OK:
		push_error("[SaveSystem] JSON invalido (linha %d): %s" % [json.get_error_line(), json.get_error_message()])
		return false

	var data = json.data
	if not (data is Dictionary):
		push_error("[SaveSystem] Save nao e um objeto JSON.")
		return false

	var version := int(data.get("version", 0))
	if version != SAVE_VERSION:
		push_warning("[SaveSystem] Save versao %d, esperado %d. Tentando carregar mesmo assim." % [version, SAVE_VERSION])

	last_saved_map = String(data.get("map", "Farm Field"))
	_apply_save_dict(data)
	game_loaded.emit()
	return true

## Troca a cena para o mapa em que o jogo foi salvo (chamado no boot e no menu).
func restore_map() -> void:
	_restore_map(last_saved_map)

## Consome (uma vez) o mapa salvo, para a cena principal decidir se constroi ou nao.
func consume_boot_redirect() -> String:
	var pending := _pending_boot_map
	_pending_boot_map = ""
	return pending

func _restore_map_after_boot() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_restore_map(last_saved_map)

func _restore_map(saved_map: String) -> void:
	var is_house := saved_map.to_lower().begins_with("farm house")
	var map_id := GameManager.current_map_id

	var target := "res://scenes/farm_field.tscn"
	if is_house:
		target = "res://scenes/farm_house.tscn"
	elif map_id != 0 and MapDatabase.has_map(map_id):
		target = "res://scenes/world_map.tscn"
		GameManager.pending_map_id = map_id
		GameManager.has_pending_travel = true
		GameManager.pending_spawn = MapDatabase.find_spawn_point(
			map_id, MapDatabase.map_size_px(map_id) * 0.5)

	var current := ""
	if get_tree().current_scene:
		current = get_tree().current_scene.scene_file_path

	# A cena genérica de mapa precisa ser recarregada mesmo se já for a atual,
	# porque o mapa em si vem de GameManager.pending_map_id.
	var must_change := current != target or target.ends_with("world_map.tscn")
	if not must_change:
		return

	if target.ends_with("farm_house.tscn"):
		GameManager.set_meta("is_entering_interior", true)
		GameManager.set_meta("player_spawn_pos", Vector2(120, 178))

	print("[SaveSystem] Restaurando mapa: %s (id %d)" % [saved_map, map_id])
	get_tree().change_scene_to_file(target)

# --- Serializacao ------------------------------------------------------------

func _item_to_data(item: Dictionary):
	if item == null or item.is_empty():
		return null
	var d := {
		"id": String(item.get("id", "")),
		"amount": int(item.get("amount", 1))
	}
	if bool(item.get("wrapped", false)):
		d["wrapped"] = true
	if item.has("stamina_bonus"):
		d["stamina_bonus"] = int(item.get("stamina_bonus", 0))
	if item.has("fatigue_bonus"):
		d["fatigue_bonus"] = int(item.get("fatigue_bonus", 0))
	return d

func _build_save_dict() -> Dictionary:
	var gm = GameManager

	var tools: Array = []
	for tool in gm.rucksack_tools:
		tools.append(_item_to_data(tool))

	var items: Array = []
	for item in gm.rucksack_items:
		items.append(_item_to_data(item))

	return {
		"version": SAVE_VERSION,
		"saved_at": Time.get_datetime_string_from_system(),
		"player_name": gm.player_name,
		"map": gm.current_map_name,
		"map_id": gm.current_map_id,
		"time": {
			"year": gm.year,
			"season": int(gm.season),
			"day": gm.day,
			"weekday": gm.weekday,
			"hour": gm.hour,
			"minute": gm.minute
		},
		"weather": {
			"today": gm.weather,
			"tomorrow": gm.tomorrow_weather
		},
		"settings": {
			"show_clock": gm.show_clock,
			"show_portrait": gm.show_portrait,
			"show_name": gm.show_name,
			"button_mode": gm.button_mode
		},
		"money": {
			"gold": gm.gold,
			"pending_shipping": gm.pending_shipping,
			"pending_items": gm.pending_items
		},
		"stats": {
			"stamina": gm.stamina,
			"max_stamina": gm.max_stamina,
			"fatigue": gm.fatigue,
			"power_berries": gm.power_berries
		},
		"rucksack": {
			"level": gm.rucksack_level,
			"equipped_tool": String(gm.equipped_tool.get("id", "")),
			"tools": tools,
			"items": items
		},
		"held": _item_to_data(gm.held_item),
		"building_upgrades": {
			"mayo_maker": gm.has_mayo_maker,
			"cheese_maker": gm.has_cheese_maker,
			"yarn_maker": gm.has_yarn_maker,
			"town_cottage": gm.has_town_cottage,
			"mountain_cottage": gm.has_mountain_cottage,
			"beach_cottage": gm.has_beach_cottage
		},
		"met_npcs": gm.met_npcs.duplicate(),
		"forage_cleared_today": gm.forage_cleared_today.duplicate(),
		"honey_picked_today": gm.honey_picked_today,
		"lumber": gm.lumber,
		"field": gm.field.to_save_array() if gm.field else [],
		"relationships": gm.relationships.to_save_dict() if gm.relationships else {},
		"story": gm.story.to_save_dict() if gm.story else {},
	}

func _apply_save_dict(data: Dictionary) -> void:
	var gm = GameManager
	gm.player_name = String(data.get("player_name", "Pete"))

	var t: Dictionary = data.get("time", {})
	gm.year = int(t.get("year", 1))
	gm.season = int(t.get("season", 0))
	gm.day = int(t.get("day", 2))
	gm.weekday = int(t.get("weekday", 1))
	gm.hour = int(t.get("hour", 6))
	gm.minute = int(t.get("minute", 0))
	gm.time_accumulator = 0.0

	var w: Dictionary = data.get("weather", {})
	gm.weather = String(w.get("today", "Sunny"))
	gm.tomorrow_weather = String(w.get("tomorrow", "Sunny"))

	var cfg = data.get("settings", {})
	if cfg is Dictionary and not cfg.is_empty():
		gm.show_clock = bool(cfg.get("show_clock", true))
		gm.show_portrait = bool(cfg.get("show_portrait", true))
		gm.show_name = bool(cfg.get("show_name", true))
		gm.button_mode = clampi(int(cfg.get("button_mode", 1)), 1, 2)
		var hud = get_node_or_null("/root/HUD")
		if hud and hud.get("clock_container"):
			hud.clock_container.visible = gm.show_clock

	gm.current_map_id = int(data.get("map_id", 0))
	gm.current_map_is_interior = not gm.is_outdoor_map()

	var money: Dictionary = data.get("money", {})
	gm.gold = int(money.get("gold", 500))
	gm.pending_shipping = int(money.get("pending_shipping", 0))
	gm.pending_items = money.get("pending_items", [])

	var stats: Dictionary = data.get("stats", {})
	gm.max_stamina = int(stats.get("max_stamina", 150))
	gm.stamina = clampi(int(stats.get("stamina", gm.max_stamina)), 0, gm.max_stamina)
	gm.fatigue = clampi(int(stats.get("fatigue", 0)), 0, 100)
	gm.power_berries = int(stats.get("power_berries", 0))

	var ruck: Dictionary = data.get("rucksack", {})
	gm.rucksack_level = clampi(int(ruck.get("level", 0)), 0, 2)
	gm.equipped_tool = gm.item_from_save({"id": String(ruck.get("equipped_tool", "")), "amount": 1})

	gm.rucksack_tools.clear()
	for entry in (ruck.get("tools", []) as Array):
		gm.rucksack_tools.append(gm.item_from_save(entry))

	gm.rucksack_items.clear()
	for entry in (ruck.get("items", []) as Array):
		var it: Dictionary = gm.item_from_save(entry)
		if not it.is_empty() and (String(it.get("type", "")) == "seed" or String(it.get("id", "")).ends_with("_seeds")):
			gm.add_tool_to_rucksack(it)
			gm.rucksack_items.append({})
		else:
			gm.rucksack_items.append(it)

	# Garante que o tamanho da mochila bate com a capacidade do nivel salvo
	var cap: int = gm.get_rucksack_capacity()
	while gm.rucksack_tools.size() < cap:
		gm.rucksack_tools.append({})
	while gm.rucksack_items.size() < cap:
		gm.rucksack_items.append({})

	gm.held_item = gm.item_from_save(data.get("held", null))

	var upgrades: Dictionary = data.get("building_upgrades", {})
	gm.has_mayo_maker = bool(upgrades.get("mayo_maker", false))
	gm.has_cheese_maker = bool(upgrades.get("cheese_maker", false))
	gm.has_yarn_maker = bool(upgrades.get("yarn_maker", false))
	gm.has_town_cottage = bool(upgrades.get("town_cottage", false))
	gm.has_mountain_cottage = bool(upgrades.get("mountain_cottage", false))
	gm.has_beach_cottage = bool(upgrades.get("beach_cottage", false))

	var saved_met = data.get("met_npcs", {})
	gm.met_npcs = saved_met.duplicate() if saved_met is Dictionary else {}

	var saved_forage = data.get("forage_cleared_today", {})
	gm.forage_cleared_today = saved_forage.duplicate() if saved_forage is Dictionary else {}
	gm.honey_picked_today = bool(data.get("honey_picked_today", false))
	gm.lumber = int(data.get("lumber", 0))

	var saved_field = data.get("field", [])
	if gm.field and saved_field is Array and (saved_field as Array).size() > 0:
		gm.field.load_from_save_array(saved_field)

	if gm.relationships:
		var saved_rel = data.get("relationships", {})
		gm.relationships.load_from_save_dict(
			saved_rel if saved_rel is Dictionary else {},
			gm.met_npcs
		)

	if gm.story:
		var saved_story = data.get("story", {})
		gm.story.load_from_save_dict(
			saved_story if saved_story is Dictionary else {}
		)

	# Reidrata UI, luz e camada visual da fazenda
	gm.emit_state_refreshed()
