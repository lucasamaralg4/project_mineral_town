extends RefCounted
class_name StoryState

## StoryState - Estado de progresso de história, flags de eventos, upgrades,
## ferramentas, casa, celeiros, pets, receitas e estatísticas de envio (1:1 ROM).
##
## Baseado em:
## - `farmer.hh` (`ToolLevel[6]`, `step_count`, `ate_mysterious_berry`, `birthday`)
## - `farm_house.hh` (`upgrade_level`, móveis, cozinha, `Fridge`, `Shelf`, `ToolChest`)
## - `coop.hh` & `barn.hh` (`upgrade_level`, `stored_bushel_count`, animais)
## - `dog.hh` & `horse.hh`
## - `shipping_bin.hh` (`product_stats`)
## - `func_0809C6BC` (`+0x214C` flags de história/eventos)
## - `func_0809A8AC` (`+0x2214` receitas)

const TOOL_ORDER := ["Hoe", "Sickle", "Axe", "Hammer", "WateringCan", "FishingRod"]

var farmer_birthday: Dictionary = {"season": 0, "day": 1}
var farm_name: String = "Farm"
var ate_mysterious_berry: bool = false
var step_count: int = 0

## ToolLevel[6] (farmer.hh): idx 0=Hoe, 1=Sickle, 2=Axe, 3=Hammer, 4=WateringCan, 5=FishingRod
var tool_levels: Array = []

## FarmHouse (farm_house.hh)
var farm_house: Dictionary = {}

## Coop (coop.hh) & Barn (barn.hh)
var coop: Dictionary = {}
var barn: Dictionary = {}

## Pets (dog.hh, horse.hh, farm.hh)
var has_horse: bool = false
var horse: Dictionary = {}
var dog: Dictionary = {}

## ShippingBin::StatEnt (shipping_bin.hh): product_id -> {amount_shipped, display_enabled}
var shipping_stats: Dictionary = {}

## Receitas aprendidas (func_0809A8AC)
var recipes: Dictionary = {}

## Marcos financeiros (func_0809AB8C)
var economy_milestones: Dictionary = {
	"earned_99k": false,
	"earned_99m": false,
	"medals": 0,
	"total_earnings": 0,
}

## Razao financeiro diario da estacao (Earnings Report: 30 dias + totais da estacao)
var daily_ledger: Array = []
var season_income: int = 0
var season_expenses: int = 0

## Flags de história e eventos (`func_0809C6BC`, +0x214C)
var seen_events: Dictionary = {}
var progress_counters: Dictionary = {
	"goddess_offerings": 0,
	"festivals_won": 0,
	"fish_caught_count": 0,
	"truth_jewels": 0,
	"goddess_jewels": 0,
	"kappa_jewels": 0,
}

func _init() -> void:
	reset()

func reset() -> void:
	farmer_birthday = {"season": 0, "day": 1}
	farm_name = "Farm"
	ate_mysterious_berry = false
	step_count = 0

	tool_levels.clear()
	for tool_id in TOOL_ORDER:
		tool_levels.append({
			"id": tool_id,
			"exp": 0,
			"level": 0,
		})

	farm_house = {
		"upgrade_level": 0,
		"window_style": 0,
		"mailbox_style": 0,
		"doghouse_style": 0,
		"has_bathroom": false,
		"has_fridge": false,
		"has_shelf": false,
		"has_record_player": false,
		"has_large_bed": false,
		"has_carpet": false,
		"has_vase": false,
		"vase_article_id": 0,
		"vase_article_lifespan": 0,
		"has_mirror": false,
		"has_clock": false,
		"has_stocking": false,
		"stocking_article_id": 0,
		"fireplace_lighted": false,
		"has_kitchen": false,
		"has_kitchen_knife": false,
		"has_kitchen_frying_pan": false,
		"has_kitchen_pot": false,
		"has_kitchen_mixer": false,
		"has_kitchen_whisk": false,
		"has_kitchen_rolling_pin": false,
		"has_kitchen_oven": false,
		"has_kitchen_seasoning_set": false,
		"record_player": {"has_album": false, "album_id": 0},
		"fridge": [],      # até 64 FoodStack {id, amount, stamina_bonus, fatigue_bonus}
		"shelf": [],       # até 64 ArticleStack {id, amount}
		"tool_chest": [],  # até 64 ToolStack {id, amount}
	}

	coop = {
		"upgrade_level": 0,
		"stored_bushel_count": 0,
		"chickens": [],
		"eggs": [],
		"incubators": [
			{"occupied": false, "days_left": 0},
			{"occupied": false, "days_left": 0},
		],
	}

	barn = {
		"upgrade_level": 0,
		"stored_bushel_count": 0,
		"animals": [],
		"pregnancy_stalls": [-1, -1],
	}

	has_horse = false
	horse = {
		"name": "Horse",
		"friendship": 0,
		"age": 0,
		"growth_stage": 0,
	}
	dog = {
		"name": "Dog",
		"friendship": 0,
		"age": 0,
		"growth_stage": 0,
		"frisbee_record": 0,
		"frisbee_gauge_limit": 10,
	}

	shipping_stats.clear()
	recipes.clear()
	economy_milestones = {
		"earned_99k": false,
		"earned_99m": false,
		"medals": 0,
		"total_earnings": 0,
	}
	reset_season_ledger()
	seen_events.clear()
	progress_counters = {
		"goddess_offerings": 0,
		"festivals_won": 0,
		"fish_caught_count": 0,
		"truth_jewels": 0,
		"goddess_jewels": 0,
		"kappa_jewels": 0,
	}

func has_seen_event(event_id: String) -> bool:
	return bool(seen_events.get(event_id, false))

func mark_event_seen(event_id: String) -> void:
	if event_id != "":
		seen_events[event_id] = true

func add_tool_exp(tool_id: String, amount: int) -> void:
	for entry in tool_levels:
		if String(entry.get("id", "")) == tool_id:
			entry["exp"] = clampi(int(entry.get("exp", 0)) + amount, 0, 0xFFFF)
			return

func set_tool_level(tool_id: String, level: int) -> void:
	for entry in tool_levels:
		if String(entry.get("id", "")) == tool_id:
			entry["level"] = clampi(level, 0, 5)
			return

func get_tool_level(tool_id: String) -> int:
	for entry in tool_levels:
		if String(entry.get("id", "")) == tool_id:
			return int(entry.get("level", 0))
	return 0

func record_shipped_item(product_id: String, amount: int = 1) -> void:
	if product_id == "":
		return
	var stat: Dictionary = shipping_stats.get(product_id, {"amount_shipped": 0, "display_enabled": false})
	stat["amount_shipped"] = mini(1000000000, int(stat.get("amount_shipped", 0)) + maxi(1, amount))
	stat["display_enabled"] = true
	shipping_stats[product_id] = stat

func learn_recipe(recipe_id: String) -> void:
	if recipe_id != "":
		recipes[recipe_id] = true

func to_save_dict() -> Dictionary:
	return {
		"farmer_birthday": farmer_birthday.duplicate(true),
		"farm_name": farm_name,
		"ate_mysterious_berry": ate_mysterious_berry,
		"step_count": step_count,
		"tool_levels": tool_levels.duplicate(true),
		"farm_house": farm_house.duplicate(true),
		"coop": coop.duplicate(true),
		"barn": barn.duplicate(true),
		"has_horse": has_horse,
		"horse": horse.duplicate(true),
		"dog": dog.duplicate(true),
		"shipping_stats": shipping_stats.duplicate(true),
		"recipes": recipes.duplicate(true),
		"economy_milestones": economy_milestones.duplicate(true),
		"daily_ledger": daily_ledger.duplicate(true),
		"season_income": season_income,
		"season_expenses": season_expenses,
		"seen_events": seen_events.duplicate(true),
		"progress_counters": progress_counters.duplicate(true),
	}

func load_from_save_dict(data: Dictionary) -> void:
	reset()
	if data.is_empty():
		return

	var bday = data.get("farmer_birthday", {})
	if bday is Dictionary:
		farmer_birthday["season"] = int(bday.get("season", 0))
		farmer_birthday["day"] = int(bday.get("day", 1))

	farm_name = String(data.get("farm_name", "Farm"))
	ate_mysterious_berry = bool(data.get("ate_mysterious_berry", false))
	step_count = clampi(int(data.get("step_count", 0)), 0, 1000000000)

	var saved_tools = data.get("tool_levels", [])
	if saved_tools is Array and not saved_tools.is_empty():
		for st in saved_tools:
			if not (st is Dictionary):
				continue
			var tid := String(st.get("id", ""))
			for entry in tool_levels:
				if String(entry["id"]) == tid:
					entry["exp"] = clampi(int(st.get("exp", 0)), 0, 0xFFFF)
					entry["level"] = clampi(int(st.get("level", 0)), 0, 5)
					break

	_merge_dict(farm_house, data.get("farm_house", {}))
	_merge_dict(coop, data.get("coop", {}))
	_merge_dict(barn, data.get("barn", {}))

	has_horse = bool(data.get("has_horse", false))
	_merge_dict(horse, data.get("horse", {}))
	_merge_dict(dog, data.get("dog", {}))

	var s_stats = data.get("shipping_stats", {})
	if s_stats is Dictionary:
		shipping_stats = s_stats.duplicate(true)

	var s_recipes = data.get("recipes", {})
	if s_recipes is Dictionary:
		recipes = s_recipes.duplicate(true)

	_merge_dict(economy_milestones, data.get("economy_milestones", {}))

	reset_season_ledger()
	var s_ledger = data.get("daily_ledger", [])
	if s_ledger is Array:
		for i in range(mini(30, s_ledger.size())):
			var row = s_ledger[i]
			if row is Dictionary:
				daily_ledger[i] = {
					"income": maxi(0, int(row.get("income", 0))),
					"expense": maxi(0, int(row.get("expense", 0))),
				}
	season_income = maxi(0, int(data.get("season_income", 0)))
	season_expenses = maxi(0, int(data.get("season_expenses", 0)))

	var s_events = data.get("seen_events", {})
	if s_events is Dictionary:
		seen_events = s_events.duplicate(true)

	_merge_dict(progress_counters, data.get("progress_counters", {}))

func _ensure_ledger_size() -> void:
	while daily_ledger.size() < 30:
		daily_ledger.append({"income": 0, "expense": 0})

func reset_season_ledger() -> void:
	daily_ledger.clear()
	_ensure_ledger_size()
	season_income = 0
	season_expenses = 0

func record_ledger(day_num: int, income: int = 0, expense: int = 0) -> void:
	_ensure_ledger_size()
	var idx: int = clampi(day_num - 1, 0, 29)
	var row: Dictionary = daily_ledger[idx]
	if income > 0:
		row["income"] = int(row.get("income", 0)) + income
		season_income += income
	if expense > 0:
		row["expense"] = int(row.get("expense", 0)) + expense
		season_expenses += expense
	daily_ledger[idx] = row

func _merge_dict(dst: Dictionary, src) -> void:
	if not (src is Dictionary):
		return
	for k in dst.keys():
		if src.has(k):
			if dst[k] is Dictionary and src[k] is Dictionary:
				_merge_dict(dst[k], src[k])
			else:
				dst[k] = src[k]
