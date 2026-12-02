extends Node

# Global Game Manager - Harvest Moon: Friends of Mineral Town (1:1 Native Architecture)

signal time_tick(season, day, weekday, hour, minute)
signal gold_changed(new_gold)
signal map_changed(map_name)
signal held_item_changed(new_held_item)
signal inventory_changed()
signal tool_equipped_changed(new_tool)
signal weather_changed(new_weather)
signal new_day_started(season, day, weather)
signal stamina_changed(new_stamina, new_fatigue)
signal shipping_pending_changed(pending_value)
signal sleep_completed(report)

enum Season { SPRING, SUMMER, FALL, WINTER }
const SEASON_NAMES = ["SP", "SU", "FA", "WI"]
const SEASON_FULL_NAMES = ["Spring", "Summer", "Fall", "Winter"]
const WEEKDAY_NAMES = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

# Custo de stamina por uso de ferramenta (FoMT: ferramentas basicas gastam 2)
const TOOL_STAMINA_COST = {
	"Hoe": 2,
	"WateringCan": 2,
	"Sickle": 1,
	"Axe": 2,
	"Hammer": 2,
	"FishingRod": 1,
	"Brush": 1
}

# Date & Time (starts Year 1, Spring 2, Monday, 6:00 AM)
var in_cutscene: bool = false
var year: int = 1
var season: Season = Season.SPRING
var day: int = 2
var weekday: int = 1 # Monday
var hour: int = 6
var minute: int = 0
var weather: String = "Sunny"
var tomorrow_weather: String = "Sunny"

# Player Stats
var player_name: String = "Pete"
var gold: int = 500
var stamina: int = 150
var max_stamina: int = 150
var fatigue: int = 0
var power_berries: int = 0

# Maquinas compraveis com Adamantite no Saibara (comecam ocultas ate serem compradas)
var has_mayo_maker: bool = false
var has_cheese_maker: bool = false
var has_yarn_maker: bool = false

# Casas desbloqueaveis do protagonista (nao existem no inicio do jogo na ROM)
const TOWN_COTTAGE_PRICE: int = 10000000
var has_town_cottage: bool = false
var has_mountain_cottage: bool = false
var has_beach_cottage: bool = false

# NPCs com quem o jogador ja conversou pela primeira vez (mostram intro apenas 1 vez)
var met_npcs: Dictionary = {}

# Coletaveis sazonais e obstaculos externos (gUnk_081043BC / func_080A1A4C)
var forageables_db: Dictionary = {}
var forage_cleared_today: Dictionary = {}
var honey_picked_today: bool = false
var lumber: int = 0

# Rucksack (Mochila) System - Authentic GBA FoMT Structure
# Level 0 (Basic): 2 Tools, 2 Items + 1 Equipped Tool, 1 Held Item
# Level 1 (Medium): 4 Tools, 4 Items
# Level 2 (Large): 8 Tools, 8 Items
enum RucksackLevel { LEVEL_0 = 0, LEVEL_1 = 1, LEVEL_2 = 2 }
const TOOL_CHEST_CAPACITY := 64
var rucksack_level: int = RucksackLevel.LEVEL_0

var items_db: Dictionary = {}

const RelationshipStateScript := preload("res://scripts/relationship_state.gd")
const StoryStateScript := preload("res://scripts/story_state.gd")
const AnimalManagerScript := preload("res://scripts/animal_manager.gd")

# Estado persistente da fazenda, relacionamentos e história (sobrevive a troca de cenas)
var field: FieldState = null
var relationships = RelationshipStateScript.new()
var story = StoryStateScript.new()
var animals = AnimalManagerScript.new()

# Mapa em que o jogador esta (usado pelo save para reabrir no lugar certo)
var current_map_name: String = "Farm Field"
## Id do mapa atual no banco do ROM (0 = fazenda, 18+ = interiores)
var current_map_id: int = 0
var current_map_is_interior: bool = false

# Viagem pendente: a proxima cena (world_map) le estes campos no _ready
var pending_map_id: int = 0
var pending_spawn: Vector2 = Vector2.ZERO
var has_pending_travel: bool = false

# Envio: o shipping bin paga no dia seguinte (autentico FoMT), nao na hora
var pending_shipping: int = 0
var pending_items: Array = []
var last_shipping: int = 0
var last_shipping_items: Array = []

var equipped_tool: Dictionary = {}
var rucksack_tools: Array = []

var held_item: Dictionary = {}
var rucksack_items: Array = []

# Time advancement timer (ROM game_state.s:08017E34: 25 frames @ 59.7275 Hz = 1 min; 250 frames ≈ 4.186s = 10 min)
var time_accumulator: float = 0.0
const SECONDS_PER_10_MINUTES: float = 250.0 / 59.7275
var time_frozen: bool = false
var is_inventory_open: bool = false
var show_clock: bool = true
var show_portrait: bool = true
var show_name: bool = true
var button_mode: int = 1

func _ready():
	animals.bind_story(story)
	load_items_db()
	load_forageables_db()
	initialize_inventory()

	# Base de culturas + estado persistente da fazenda
	CropsDB.ensure_loaded()
	field = FieldState.new()
	field.initialize_new_game()
	if weather in ["Rainy", "Typhoon"]:
		field.apply_rain_watering()

	tomorrow_weather = generate_weather(season, day + 1)
	print("[GameManager] Initialized. Spring 2, Mon AM 6:00. Gold: 500G. Today's weather: %s, Tomorrow: %s" % [weather, tomorrow_weather])

	# Rastreia o mapa atual para o sistema de save
	map_changed.connect(func(new_map): current_map_name = new_map)

func load_items_db():
	var path = "res://data/items_db.json"
	if FileAccess.file_exists(path):
		var file = FileAccess.open(path, FileAccess.READ)
		var json = JSON.new()
		var parse_err = json.parse(file.get_as_text())
		if parse_err == OK:
			items_db = json.data
			print("[GameManager] Items database loaded successfully: %d items." % items_db.size())
		file.close()
	else:
		print("[GameManager] Warning: items_db.json not found!")

func load_forageables_db():
	var path = "res://data/forageables_db.json"
	if FileAccess.file_exists(path):
		var file = FileAccess.open(path, FileAccess.READ)
		var json = JSON.new()
		if json.parse(file.get_as_text()) == OK and json.data is Dictionary:
			forageables_db = json.data
			print("[GameManager] Forageables database loaded: %d slots." % forageables_db.get("slots", []).size())
		file.close()

func get_active_forageables_for_map(map_id: int) -> Array:
	var result: Array = []
	if forageables_db.is_empty():
		load_forageables_db()
	var season_name: String = SEASON_FULL_NAMES[season]
	for slot in forageables_db.get("slots", []):
		var slot_id := int(slot.get("slot_id", -1))
		if forage_cleared_today.has(str(slot_id)) or forage_cleared_today.has(slot_id):
			continue
		var slot_season := String(slot.get("season", "All"))
		if slot_season != "All" and slot_season != season_name:
			continue
		var maps: Array = slot.get("maps", [])
		var map_match := false
		for m in maps:
			if int(m) == map_id:
				map_match = true
				break
		if not map_match:
			continue
		result.append(slot)
	# Honey na macieira da Fazenda (Map 0, Spring..Autumn)
	var honey: Dictionary = forageables_db.get("honey_spot", {})
	if not honey.is_empty() and int(honey.get("map_id", -1)) == map_id and not honey_picked_today:
		var honey_seasons: Array = honey.get("seasons", [])
		if honey_seasons.has(season_name):
			var h_slot := honey.duplicate()
			h_slot["slot_id"] = -100
			h_slot["kind"] = -1
			h_slot["is_obstacle"] = false
			h_slot["tool"] = ""
			h_slot["min_power"] = 0
			h_slot["lumber"] = 0
			h_slot["width"] = 16
			h_slot["height"] = 16
			result.append(h_slot)
	return result

func mark_forage_cleared(slot_id: int) -> void:
	if slot_id == -100:
		honey_picked_today = true
	else:
		forage_cleared_today[str(slot_id)] = true

func add_lumber(amount: int) -> void:
	lumber = mini(999, lumber + maxi(0, amount))

func get_item_def(id: String) -> Dictionary:
	if items_db.has(id):
		return items_db[id].duplicate(true)
	return {"id": id, "name": id.capitalize(), "type": "misc", "icon_id": 457, "price": 10, "desc": id}

func get_rucksack_capacity() -> int:
	match rucksack_level:
		RucksackLevel.LEVEL_0: return 2
		RucksackLevel.LEVEL_1: return 4
		RucksackLevel.LEVEL_2: return 8
	return 2

func initialize_inventory():
	var cap = get_rucksack_capacity()

	# Autentico GBA FoMT (rucksack.cc & tool_chest.cc):
	# Rucksack::Rucksack() inicia com 2 slots de ferramentas e 2 slots de itens vazios,
	# e ToolChest::ToolChest() inicia com as 6 ferramentas iniciais no bau da casa:
	# Sickle, Axe, Hoe, Hammer, Watering Can e Pedometer.
	equipped_tool = {}

	rucksack_tools.clear()
	for i in range(cap):
		rucksack_tools.append({})

	held_item = {}
	rucksack_items.clear()
	for i in range(cap):
		rucksack_items.append({})

	initialize_tool_chest()
	tool_equipped_changed.emit(equipped_tool)
	held_item_changed.emit(held_item)
	inventory_changed.emit()


func initialize_tool_chest() -> void:
	if story == null:
		return
	var chest: Array = []
	var starter_ids := ["Sickle", "Axe", "Hoe", "Hammer", "WateringCan", "pedometer"]
	for tid in starter_ids:
		var def := get_item_def(tid)
		if not def.is_empty():
			def["amount"] = 1
			chest.append(def)
		else:
			chest.append({})
	while chest.size() < TOOL_CHEST_CAPACITY:
		chest.append({})
	story.farm_house["tool_chest"] = chest

func _process(delta: float):
	# No FoMT original, o relogio para completamente dentro de interiores e minas.
	if time_frozen or current_map_is_interior:
		return
	
	time_accumulator += delta
	if time_accumulator >= SECONDS_PER_10_MINUTES:
		time_accumulator -= SECONDS_PER_10_MINUTES
		advance_time(10)

func advance_time(mins: int):
	minute += mins
	if minute >= 60:
		minute = 0
		hour += 1
		if hour >= 24:
			hour = 0
			advance_day()
	
	time_tick.emit(SEASON_NAMES[season], day, WEEKDAY_NAMES[weekday], hour, minute)

func advance_day():
	day += 1
	weekday = (weekday + 1) % 7
	if day > 30:
		day = 1
		season = (season + 1) % 4
		if season == Season.SPRING:
			year += 1
		if story:
			story.reset_season_ledger()
	
	# Weather natural progression (FoMT authentic):
	# Tomorrow's forecasted weather becomes today's active weather
	weather = tomorrow_weather
	tomorrow_weather = generate_weather(season, day + 1)

	# Crescimento das culturas: roda no GameManager para acontecer mesmo
	# quando o jogador dorme dentro da casa (FarmField fora da arvore).
	if field:
		field.advance_day(SEASON_FULL_NAMES[season], weather)

	# Reset diario de coletaveis e obstaculos externos (func_080A1A4C)
	forage_cleared_today.clear()
	honey_picked_today = false

	# Atualização diária de relacionamentos (npc.cc / bachelorette.cc / harvest_sprite.cc)
	if relationships:
		relationships.day_update()
	if animals:
		animals.day_update()

	weather_changed.emit(weather)
	new_day_started.emit(season, day, weather)
	print("[GameManager] New day! %s %d (%s). Weather: %s (Forecast tomorrow: %s)" % [
		SEASON_NAMES[season], day, WEEKDAY_NAMES[weekday], weather, tomorrow_weather
	])

func generate_weather(target_season: int, target_day: int) -> String:
	# Year 1, Spring 1 and 2 are guaranteed Sunny in FoMT
	if year == 1 and target_season == Season.SPRING and target_day <= 2:
		return "Sunny"
	
	var roll = randf() * 100.0
	match target_season:
		Season.SPRING:
			# 80% Sunny, 20% Rainy
			if roll < 20.0:
				return "Rainy"
			return "Sunny"
		Season.SUMMER:
			# 70% Sunny, 20% Rainy, 10% Typhoon (from day 3 onwards)
			if target_day > 2 and roll < 10.0:
				return "Typhoon"
			elif roll < 30.0:
				return "Rainy"
			return "Sunny"
		Season.FALL:
			# 75% Sunny, 20% Rainy, 5% Typhoon
			if roll < 5.0:
				return "Typhoon"
			elif roll < 25.0:
				return "Rainy"
			return "Sunny"
		Season.WINTER:
			# 70% Sunny, 25% Snowy, 5% Blizzard
			if roll < 5.0:
				return "Blizzard"
			elif roll < 30.0:
				return "Snowy"
			return "Sunny"
	return "Sunny"

func set_weather(new_weather: String):
	weather = new_weather
	weather_changed.emit(weather)
	print("[GameManager] Weather manually set to: ", weather)

func set_tomorrow_weather(new_weather: String):
	tomorrow_weather = new_weather
	print("[GameManager] Tomorrow's forecasted weather set to: ", tomorrow_weather)

func get_equipped_tool() -> String:
	return equipped_tool.get("id", "")

func cycle_tool(forward: bool = true):
	# Rotação circular fiel à ROM (`Rucksack::CycleToolFront` / `CycleToolBack`):
	# empurra a ferramenta equipada para o fim (ou início) da fila ativa e puxa a próxima.
	var cap := get_rucksack_capacity()
	while rucksack_tools.size() < cap:
		rucksack_tools.append({})

	var active: Array[Dictionary] = []
	for i in range(cap):
		if not rucksack_tools[i].is_empty():
			active.append(rucksack_tools[i])

	if active.is_empty() and equipped_tool.is_empty():
		return

	if forward:
		if not equipped_tool.is_empty():
			active.append(equipped_tool)
		equipped_tool = active.pop_front() if not active.is_empty() else {}
	else:
		if not equipped_tool.is_empty():
			active.push_front(equipped_tool)
		equipped_tool = active.pop_back() if not active.is_empty() else {}

	for i in range(cap):
		rucksack_tools[i] = active[i] if i < active.size() else {}

	tool_equipped_changed.emit(equipped_tool)
	inventory_changed.emit()
	print("[GameManager] Cycled equipped tool: ", get_equipped_tool())

func cycle_item(forward: bool = true):
	# Rotação circular fiel à ROM (`Rucksack::CycleItemFront` / `CycleItemBack`).
	var cap := get_rucksack_capacity()
	while rucksack_items.size() < cap:
		rucksack_items.append({})

	var active: Array[Dictionary] = []
	for i in range(cap):
		if not rucksack_items[i].is_empty():
			active.append(rucksack_items[i])

	if active.is_empty() and held_item.is_empty():
		return

	if forward:
		if not held_item.is_empty():
			active.append(held_item)
		held_item = active.pop_front() if not active.is_empty() else {}
	else:
		if not held_item.is_empty():
			active.push_front(held_item)
		held_item = active.pop_back() if not active.is_empty() else {}

	for i in range(cap):
		rucksack_items[i] = active[i] if i < active.size() else {}

	held_item_changed.emit(held_item)
	inventory_changed.emit()

func add_gold(amount: int):
	gold = max(0, gold + amount)
	gold_changed.emit(gold)
	if story and amount != 0:
		if amount > 0:
			story.record_ledger(day, amount, 0)
		else:
			story.record_ledger(day, 0, -amount)

func get_item_icon_path(icon_id: int) -> String:
	return "res://assets/sprites/items/item_%03d.png" % icon_id

# --- Rucksack Manipulation Methods ---

func upgrade_rucksack() -> bool:
	if rucksack_level >= RucksackLevel.LEVEL_2:
		return false
	rucksack_level += 1
	var cap := get_rucksack_capacity()
	while rucksack_tools.size() < cap:
		rucksack_tools.append({})
	while rucksack_items.size() < cap:
		rucksack_items.append({})
	inventory_changed.emit()
	return true

## Fiel à ROM (`Rucksack::AddAmountOfFood` / `AddAmountOfArticle`):
## Itens e comidas NÃO empilham em `rucksack_items` — cada unidade ocupa 1 slot livre.
func add_item_to_rucksack(item_data: Dictionary) -> bool:
	var item_id := String(item_data.get("id", ""))
	if item_id == "":
		return false
	if CropsDB.is_seed(item_id) or String(item_data.get("type", "")) == "tool":
		return add_tool_to_rucksack(item_data)

	var cap := get_rucksack_capacity()
	while rucksack_items.size() < cap:
		rucksack_items.append({})

	var needed := maxi(1, int(item_data.get("amount", 1)))
	var free_slots: Array[int] = []
	for i in range(cap):
		if rucksack_items[i].is_empty():
			free_slots.append(i)

	if free_slots.size() < needed:
		return false

	for k in range(needed):
		var single := item_data.duplicate(true)
		single["amount"] = 1
		rucksack_items[free_slots[k]] = single

	inventory_changed.emit()
	return true

## Fiel à ROM (`Rucksack::AddAmountOfTool`):
## Ferramentas/sementes/poções empilham até 99 em `rucksack_tools`.
func add_tool_to_rucksack(tool_data: Dictionary) -> bool:
	var tool_id := String(tool_data.get("id", ""))
	if tool_id == "":
		return false

	var cap := get_rucksack_capacity()
	while rucksack_tools.size() < cap:
		rucksack_tools.append({})

	var remaining := maxi(1, int(tool_data.get("amount", 1)))
	# 1. Empilha em slots existentes com o mesmo ID (até 99)
	for i in range(cap):
		if remaining <= 0:
			break
		var slot: Dictionary = rucksack_tools[i]
		if not slot.is_empty() and String(slot.get("id", "")) == tool_id:
			var cur := int(slot.get("amount", 1))
			if cur < 99:
				var add_now := mini(remaining, 99 - cur)
				slot["amount"] = cur + add_now
				remaining -= add_now

	# 2. Preenche slots vazios
	for i in range(cap):
		if remaining <= 0:
			break
		if rucksack_tools[i].is_empty():
			var add_now := mini(remaining, 99)
			var new_tool := tool_data.duplicate(true)
			new_tool["amount"] = add_now
			rucksack_tools[i] = new_tool
			remaining -= add_now

	if remaining < maxi(1, int(tool_data.get("amount", 1))):
		inventory_changed.emit()
	return remaining == 0

func stow_held_item() -> bool:
	if held_item.is_empty():
		return false
	
	var success = add_item_to_rucksack(held_item)
	if success:
		held_item = {}
		held_item_changed.emit({})
		return true
	return false

func hold_item_from_rucksack(slot_idx: int) -> bool:
	if slot_idx < 0 or slot_idx >= rucksack_items.size():
		return false
	
	var slot_item = rucksack_items[slot_idx]
	if held_item.is_empty():
		if not slot_item.is_empty():
			held_item = slot_item
			rucksack_items[slot_idx] = {}
			held_item_changed.emit(held_item)
			inventory_changed.emit()
			return true
	else:
		if slot_item.is_empty():
			rucksack_items[slot_idx] = held_item
			held_item = {}
			held_item_changed.emit({})
			inventory_changed.emit()
			return true
		else:
			# Swap items between hand and slot
			var temp = held_item
			held_item = slot_item
			rucksack_items[slot_idx] = temp
			held_item_changed.emit(held_item)
			inventory_changed.emit()
			return true
	return false

func equip_tool_from_rucksack(slot_idx: int) -> bool:
	if slot_idx < 0 or slot_idx >= rucksack_tools.size():
		return false
	
	var slot_tool = rucksack_tools[slot_idx]
	var prev = equipped_tool
	equipped_tool = slot_tool
	rucksack_tools[slot_idx] = prev
	tool_equipped_changed.emit(equipped_tool)
	inventory_changed.emit()
	return true


## Retorna o array de 64 slots do Tool Box (ToolChest::CAPACITY = 0x40), normalizado.
func get_tool_chest() -> Array:
	if story == null:
		return []
	var raw = story.farm_house.get("tool_chest", [])
	if not (raw is Array):
		raw = []
	var chest: Array = raw
	for i in range(chest.size()):
		var entry = chest[i]
		if entry is Dictionary and not entry.is_empty():
			if not entry.has("icon_id") or not entry.has("name"):
				chest[i] = item_from_save(entry)
		elif not (entry is Dictionary):
			chest[i] = {}
	while chest.size() < TOOL_CHEST_CAPACITY:
		chest.append({})
	if chest.size() > TOOL_CHEST_CAPACITY:
		chest.resize(TOOL_CHEST_CAPACITY)
	story.farm_house["tool_chest"] = chest
	return chest


## Troca ou move uma ferramenta entre a mochila/mao (`rucksack_slot_idx == -1` para `equipped_tool`,
## `0..cap-1` para `rucksack_tools`) e o Tool Box (`chest_slot_idx`).
## Se `chest_slot_idx < 0`, escolhe o primeiro slot empilhavel ou livre do Tool Box.
func swap_tool_with_chest(rucksack_slot_idx: int, chest_slot_idx: int = -1) -> bool:
	var chest := get_tool_chest()
	if chest.is_empty():
		return false

	var cap := get_rucksack_capacity()
	while rucksack_tools.size() < cap:
		rucksack_tools.append({})

	var r_tool: Dictionary = {}
	if rucksack_slot_idx == -1:
		r_tool = equipped_tool
	elif rucksack_slot_idx >= 0 and rucksack_slot_idx < cap:
		r_tool = rucksack_tools[rucksack_slot_idx]
	else:
		return false

	if chest_slot_idx < 0:
		if r_tool.is_empty():
			return false
		var r_id := String(r_tool.get("id", ""))
		var r_amt := int(r_tool.get("amount", 1))
		if _is_stackable_tool_id(r_id):
			for i in range(chest.size()):
				var c: Dictionary = chest[i]
				if not c.is_empty() and String(c.get("id", "")) == r_id:
					var c_amt := int(c.get("amount", 1))
					if c_amt < 99:
						var add_n := mini(r_amt, 99 - c_amt)
						c["amount"] = c_amt + add_n
						chest[i] = c
						r_amt -= add_n
						if r_amt <= 0:
							r_tool = {}
							break
						r_tool["amount"] = r_amt
		if not r_tool.is_empty():
			var free_idx := -1
			for i in range(chest.size()):
				if chest[i].is_empty():
					free_idx = i
					break
			if free_idx < 0:
				return false
			chest[free_idx] = r_tool.duplicate(true)
			r_tool = {}
	else:
		if chest_slot_idx >= chest.size():
			return false
		var c_tool: Dictionary = chest[chest_slot_idx]
		if r_tool.is_empty() and c_tool.is_empty():
			return false
		if not r_tool.is_empty() and not c_tool.is_empty() and String(r_tool.get("id", "")) == String(c_tool.get("id", "")) and _is_stackable_tool_id(String(r_tool.get("id", ""))):
			var c_amt := int(c_tool.get("amount", 1))
			var r_amt := int(r_tool.get("amount", 1))
			if c_amt < 99:
				var add_n := mini(r_amt, 99 - c_amt)
				c_tool["amount"] = c_amt + add_n
				chest[chest_slot_idx] = c_tool
				r_amt -= add_n
				if r_amt <= 0:
					r_tool = {}
				else:
					r_tool["amount"] = r_amt
		else:
			chest[chest_slot_idx] = r_tool.duplicate(true) if not r_tool.is_empty() else {}
			r_tool = c_tool.duplicate(true) if not c_tool.is_empty() else {}

	if rucksack_slot_idx == -1:
		equipped_tool = r_tool
		tool_equipped_changed.emit(equipped_tool)
	else:
		rucksack_tools[rucksack_slot_idx] = r_tool
	inventory_changed.emit()
	return true


func _is_stackable_tool_id(tool_id: String) -> bool:
	return CropsDB.is_seed(tool_id) or tool_id.ends_with("_seeds")

func ship_held_item() -> int:
	if held_item.is_empty():
		return 0

	var unit_price = held_item.get("price", 0)
	var amount = held_item.get("amount", 1)
	var total = unit_price * amount

	# Autentico FoMT: o dinheiro do envio so cai na conta no dia seguinte.
	pending_shipping += total
	pending_items.append({
		"id": held_item.get("id", ""),
		"name": held_item.get("name", ""),
		"amount": amount,
		"value": total
	})
	shipping_pending_changed.emit(pending_shipping)

	held_item = {}
	held_item_changed.emit({})
	return total

## Paga o que foi enviado e zera a fila. Retorna o total pago.
func collect_shipping() -> int:
	var total := pending_shipping
	if total > 0:
		add_gold(total)
		if story:
			var prev_total := int(story.economy_milestones.get("total_earnings", 0))
			var new_total := mini(1000000000, prev_total + total)
			story.economy_milestones["total_earnings"] = new_total
			if new_total > 99999:
				story.economy_milestones["earned_99k"] = true
			if gold > 99999999:
				story.economy_milestones["earned_99m"] = true
	if story:
		for entry in pending_items:
			if entry is Dictionary:
				story.record_shipped_item(String(entry.get("id", "")), int(entry.get("amount", 1)))
	last_shipping = total
	last_shipping_items = pending_items.duplicate(true)
	pending_shipping = 0
	pending_items.clear()
	shipping_pending_changed.emit(0)
	return total

# --- Stamina / fadiga --------------------------------------------------------

func tool_stamina_cost(tool_id: String) -> int:
	return int(TOOL_STAMINA_COST.get(tool_id, 2))

## O fazendeiro consegue trabalhar? (fadiga cheia = precisa dormir)
func can_work() -> bool:
	return fatigue < 100

## Gasta stamina; o excedente vira fadiga (trabalhar no limite machuca).
func consume_stamina(amount: int) -> void:
	var remaining := maxi(0, amount)
	if stamina > 0:
		var used := mini(stamina, remaining)
		stamina -= used
		remaining -= used
	if remaining > 0:
		fatigue = mini(100, fatigue + remaining)
	stamina_changed.emit(stamina, fatigue)

func restore_stamina() -> void:
	stamina = max_stamina
	fatigue = 0
	stamina_changed.emit(stamina, fatigue)

# --- Dormir / virada de dia --------------------------------------------------

## Encerra o dia: paga o envio pendente, avanca a data, acorda as 06:00 com a
## stamina cheia. Devolve o relatorio usado pela tela de fim de dia.
func sleep_to_next_day() -> Dictionary:
	var report := {
		"earnings": pending_shipping,
		"items": pending_items.duplicate(true),
		"gold_before": gold
	}

	collect_shipping()
	advance_day()

	hour = 6
	minute = 0
	time_accumulator = 0.0
	restore_stamina()

	report["season"] = SEASON_NAMES[season]
	report["day"] = day
	report["weekday"] = WEEKDAY_NAMES[weekday]
	report["weather"] = weather
	report["gold_after"] = gold
	report["ripe"] = field.count_ripe() if field else 0
	report["growing"] = field.count_growing() if field else 0

	time_tick.emit(SEASON_NAMES[season], day, WEEKDAY_NAMES[weekday], hour, minute)
	sleep_completed.emit(report)

	print("[GameManager] Slept. %s %d (%s) 06:00 | Envio pago: %d G | Ouro: %d G | Maduras: %d | Crescendo: %d" % [
		SEASON_NAMES[season], day, WEEKDAY_NAMES[weekday], report["earnings"], gold,
		report["ripe"], report["growing"]
	])

	# Salvamento automatico ao dormir: nunca se perde um dia inteiro de trabalho
	var save_system = get_node_or_null("/root/SaveSystem")
	if save_system:
		save_system.save_game()

	return report

# --- Helpers de save / load --------------------------------------------------

## Reconstroi um item a partir de {id, amount} gravado no arquivo de save.
func item_from_save(data) -> Dictionary:
	if not (data is Dictionary):
		return {}
	var id := String(data.get("id", ""))
	if id == "":
		return {}
	if not items_db.has(id):
		push_warning("[GameManager] Item '%s' do save nao existe mais no items_db; ignorando." % id)
		return {}
	var item := get_item_def(id)
	item["amount"] = maxi(1, int(data.get("amount", 1)))
	if bool(data.get("wrapped", false)):
		item["wrapped"] = true
	if data.has("stamina_bonus"):
		item["stamina_bonus"] = int(data.get("stamina_bonus", 0))
	if data.has("fatigue_bonus"):
		item["fatigue_bonus"] = int(data.get("fatigue_bonus", 0))
	return item

# --- Mapas / viagem ----------------------------------------------------------

func is_outdoor_map() -> bool:
	return current_map_id >= 0 and current_map_id <= MapDatabase.OUTDOOR_MAX_ID

## Troca de mapa. O mapa 0 (fazenda) tem cena propria; os demais usam a cena
## generica world_map.tscn, que monta fundo e colisao a partir do ROM.
func travel_to(map_id: int, spawn: Vector2) -> void:
	current_map_id = map_id
	current_map_is_interior = not is_outdoor_map()

	# A cena de destino precisa clarear a tela (a origem escureceu no fade out)
	set_meta("fade_in_on_load", true)

	if map_id == 0:
		has_pending_travel = false
		pending_map_id = 0
		set_meta("field_spawn_pos", spawn)
		get_tree().change_scene_to_file("res://scenes/farm_field.tscn")
		return

	pending_map_id = map_id
	pending_spawn = spawn
	has_pending_travel = true
	get_tree().change_scene_to_file("res://scenes/world_map.tscn")

## Reemite todos os sinais para UI e iluminacao se atualizarem depois de um load.
func emit_state_refreshed() -> void:
	gold_changed.emit(gold)
	stamina_changed.emit(stamina, fatigue)
	tool_equipped_changed.emit(equipped_tool)
	held_item_changed.emit(held_item)
	inventory_changed.emit()
	weather_changed.emit(weather)
	time_tick.emit(SEASON_NAMES[season], day, WEEKDAY_NAMES[weekday], hour, minute)
	new_day_started.emit(season, day, weather)

## Volta tudo ao estado inicial de um jogo novo.
func reset_new_game() -> void:
	year = 1
	season = Season.SPRING
	day = 2
	weekday = 1
	hour = 6
	minute = 0
	time_accumulator = 0.0
	weather = "Sunny"
	tomorrow_weather = generate_weather(season, day + 1)

	gold = 500
	max_stamina = 150
	stamina = max_stamina
	fatigue = 0
	power_berries = 0
	has_mayo_maker = false
	has_cheese_maker = false
	has_yarn_maker = false
	has_town_cottage = false
	has_mountain_cottage = false
	has_beach_cottage = false
	met_npcs.clear()
	if relationships:
		relationships.reset()
	if story:
		story.reset()
	rucksack_level = RucksackLevel.LEVEL_0

	pending_shipping = 0
	pending_items.clear()
	last_shipping = 0
	last_shipping_items.clear()

	initialize_inventory()

	field = FieldState.new()
	field.initialize_new_game()
	if weather in ["Rainy", "Typhoon"]:
		field.apply_rain_watering()

	emit_state_refreshed()
	print("[GameManager] Novo jogo iniciado.")
