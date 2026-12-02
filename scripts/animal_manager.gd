extends RefCounted
class_name AnimalManager

## AnimalManager - Lógica 1:1 com a ROM (`animal.cc`, `livestock.cc`, `chicken.cc`,
## `cow.cc`, `sheep.cc`, `coop.cc`, `barn.cc`, `pet.cc`).
##
## Opera diretamente sobre `GameManager.story.coop`, `barn`, `dog` e `horse`,
## garantindo persistência automática no `SaveSystem` v2.

const EGG_BY_RANK := [
	"regular_quality_egg",
	"good_quality_egg",
	"high_quality_egg",
	"golden_egg",
	"p_egg",
	"x_egg",
]
const MILK_BY_RANK := ["milk_s", "milk_m", "milk_l", "milk_g", "milk_p", "milk_x"]
const WOOL_BY_RANK := ["wool_s", "wool_m", "wool_l", "wool_g", "wool_p", "wool_x"]

# Taxas de LivestockDayUpdateInfo (livestock.cc)
const RATE_FED_HAPPY := 50
const RATE_UNFED_UNHAPPY := 60
const RATE_UNHAPPY_SICK := [0, 10, 20, 35, 50, 70, 90]

var _story = null

func bind_story(story_ref) -> void:
	_story = story_ref

func _coop() -> Dictionary:
	return _story.coop if _story else {}

func _barn() -> Dictionary:
	return _story.barn if _story else {}

# --- Capacidades & Adição ----------------------------------------------------

func get_coop_capacity() -> int:
	return 8 if int(_coop().get("upgrade_level", 0)) >= 1 else 4

func get_barn_capacity() -> int:
	return 16 if int(_barn().get("upgrade_level", 0)) >= 1 else 8

func make_chicken(p_name: String = "Chicken", age: int = 0, days_fed: int = 0) -> Dictionary:
	return {
		"species": "chicken",
		"name": p_name,
		"age": clampi(age, 0, 1023),
		"affection": 0,
		"festival_winner": false,
		"brushed": false,
		"talked": false,
		"days_fed": clampi(days_fed, 0, 31),
		"fed": false,
		"unhappy": false,
		"sick": false,
		"days_unhappy": 0,
		"days_sick": 0,
		"current_outdoor_minutes": 0,
		"total_outdoor_minutes": 0,
	}

func make_cow(p_name: String = "Cow", age: int = 0, days_fed: int = 0) -> Dictionary:
	return {
		"species": "cow",
		"name": p_name,
		"age": clampi(age, 0, 1023),
		"affection": 0,
		"festival_winner": false,
		"brushed": false,
		"talked": false,
		"days_fed": clampi(days_fed, 0, 31),
		"fed": false,
		"unhappy": false,
		"sick": false,
		"days_unhappy": 0,
		"days_sick": 0,
		"current_outdoor_minutes": 0,
		"total_outdoor_minutes": 0,
		"pregnant": false,
		"days_pregnant": 0,
		"days_pregnant_healthy": 0,
		"milked": false,
	}

func make_sheep(p_name: String = "Sheep", age: int = 0, days_fed: int = 0) -> Dictionary:
	return {
		"species": "sheep",
		"name": p_name,
		"age": clampi(age, 0, 1023),
		"affection": 0,
		"festival_winner": false,
		"brushed": false,
		"talked": false,
		"days_fed": clampi(days_fed, 0, 31),
		"fed": false,
		"unhappy": false,
		"sick": false,
		"days_unhappy": 0,
		"days_sick": 0,
		"current_outdoor_minutes": 0,
		"total_outdoor_minutes": 0,
		"pregnant": false,
		"days_pregnant": 0,
		"days_pregnant_healthy": 0,
		"days_until_product": 0,
	}

func add_chicken(p_name: String = "Chicken", age: int = 0, days_fed: int = 0) -> int:
	var c := _coop()
	var list: Array = c.get("chickens", [])
	if list.size() >= get_coop_capacity():
		return -1
	list.append(make_chicken(p_name, age, days_fed))
	c["chickens"] = list
	return list.size() - 1

func add_cow(p_name: String = "Cow", age: int = 0, days_fed: int = 0) -> int:
	var b := _barn()
	var list: Array = b.get("animals", [])
	if list.size() >= get_barn_capacity():
		return -1
	list.append(make_cow(p_name, age, days_fed))
	b["animals"] = list
	return list.size() - 1

func add_sheep(p_name: String = "Sheep", age: int = 0, days_fed: int = 0) -> int:
	var b := _barn()
	var list: Array = b.get("animals", [])
	if list.size() >= get_barn_capacity():
		return -1
	list.append(make_sheep(p_name, age, days_fed))
	b["animals"] = list
	return list.size() - 1

# --- Estágios e Rank (cow.cc, sheep.cc, chicken.cc, livestock.cc) ------------

func get_growth_stage(animal: Dictionary) -> int:
	var species := String(animal.get("species", ""))
	var age := int(animal.get("age", 0))
	var days_fed := int(animal.get("days_fed", 0))
	match species:
		"chicken":
			return 0 if age < 7 else 1
		"cow":
			if days_fed < 14 and age < 20:
				return 0
			elif days_fed < 21 and age < 34:
				return 1
			return 2
		"sheep":
			return 0 if (days_fed < 14 and age < 20) else 1
		"dog", "horse":
			return int(animal.get("growth_stage", 0))
	return 0

## `Livestock::GetProductRank()` (livestock.cc:70-94)
func get_product_rank(animal: Dictionary) -> int:
	var affection := int(animal.get("affection", 0))
	if affection <= 100:
		return 0
	if affection <= 200:
		return 1
	if bool(animal.get("festival_winner", false)):
		if int(animal.get("total_outdoor_minutes", 0)) >= 600 * 60:
			return 5 if (randi() % 255) == 0 else 4
		return 3
	return 2

# --- Alimentação, Cuidados e Ferramentas -------------------------------------

func add_affection(animal: Dictionary, amount: int) -> void:
	# animal.cc:88-94 clamp 0..250
	animal["affection"] = clampi(int(animal.get("affection", 0)) + amount, 0, 250)

func feed_chicken(idx: int) -> bool:
	var list: Array = _coop().get("chickens", [])
	if idx < 0 or idx >= list.size():
		return false
	var a: Dictionary = list[idx]
	if bool(a.get("fed", false)):
		return false
	a["fed"] = true
	return true

func feed_barn_animal(idx: int) -> bool:
	var list: Array = _barn().get("animals", [])
	if idx < 0 or idx >= list.size():
		return false
	var a: Dictionary = list[idx]
	if bool(a.get("fed", false)):
		return false
	a["fed"] = true
	return true

func take_bushel_from_coop() -> bool:
	var c := _coop()
	var cnt := int(c.get("stored_bushel_count", 0))
	if cnt <= 0:
		return false
	c["stored_bushel_count"] = cnt - 1
	return true

func take_bushel_from_barn() -> bool:
	var b := _barn()
	var cnt := int(b.get("stored_bushel_count", 0))
	if cnt <= 0:
		return false
	b["stored_bushel_count"] = cnt - 1
	return true

func talk_to_animal(animal: Dictionary) -> String:
	if not bool(animal.get("talked", false)):
		animal["talked"] = true
		add_affection(animal, 1)
	var species := String(animal.get("species", ""))
	var unhappy_or_sick := bool(animal.get("unhappy", false)) or bool(animal.get("sick", false))
	match species:
		"chicken":
			return "chick_chirp" if get_growth_stage(animal) == 0 else "chicken_cluck"
		"cow":
			return "cow_moo_unhappy" if unhappy_or_sick else "cow_moo"
		"sheep":
			return "sheep_baa_unhappy" if unhappy_or_sick else "sheep_baa"
		"dog":
			return "dog_whine" if unhappy_or_sick else ("puppy_bark" if get_growth_stage(animal) == 0 else "dog_bark")
		"horse":
			return "horse_neigh"
	return ""

func brush_animal(animal: Dictionary) -> bool:
	var species := String(animal.get("species", ""))
	if not (species in ["cow", "sheep", "horse"]):
		return false
	if not bool(animal.get("brushed", false)):
		animal["brushed"] = true
		add_affection(animal, 1)
	return true

func milk_cow(cow: Dictionary) -> String:
	if String(cow.get("species", "")) != "cow":
		return ""
	if bool(cow.get("milked", false)) or bool(cow.get("pregnant", false)) or bool(cow.get("sick", false)) or bool(cow.get("unhappy", false)):
		return ""
	if get_growth_stage(cow) != 2:
		return ""
	cow["milked"] = true
	var rank := get_product_rank(cow)
	return MILK_BY_RANK[clampi(rank, 0, MILK_BY_RANK.size() - 1)]

func shear_sheep(sheep: Dictionary) -> String:
	if String(sheep.get("species", "")) != "sheep":
		return ""
	if bool(sheep.get("pregnant", false)) or get_growth_stage(sheep) != 1 or int(sheep.get("days_until_product", 0)) != 0:
		return ""
	sheep["days_until_product"] = 7
	var rank := get_product_rank(sheep)
	return WOOL_BY_RANK[clampi(rank, 0, WOOL_BY_RANK.size() - 1)]

func heal_animal(animal: Dictionary) -> bool:
	if not bool(animal.get("sick", false)):
		return false
	animal["sick"] = false
	animal["days_sick"] = 0
	return true

func impregnate_barn_animal(idx: int, expected_species: String) -> bool:
	var b := _barn()
	var list: Array = b.get("animals", [])
	if idx < 0 or idx >= list.size():
		return false
	var a: Dictionary = list[idx]
	if String(a.get("species", "")) != expected_species:
		return false
	if bool(a.get("pregnant", false)) or bool(a.get("sick", false)):
		return false
	if expected_species == "cow" and get_growth_stage(a) != 2:
		return false
	if expected_species == "sheep":
		if get_growth_stage(a) != 1 or int(a.get("days_until_product", 0)) != 0:
			return false
	var stalls: Array = b.get("pregnancy_stalls", [-1, -1])
	var free_stall := -1
	for s in range(stalls.size()):
		if int(stalls[s]) < 0:
			free_stall = s
			break
	if free_stall < 0:
		return false
	a["pregnant"] = true
	a["days_pregnant"] = 0
	a["days_pregnant_healthy"] = 0
	stalls[free_stall] = idx
	b["pregnancy_stalls"] = stalls
	return true

func collect_coop_egg(egg_idx: int) -> String:
	var c := _coop()
	var eggs: Array = c.get("eggs", [])
	if egg_idx < 0 or egg_idx >= eggs.size():
		return ""
	var egg: Dictionary = eggs[egg_idx]
	eggs.remove_at(egg_idx)
	c["eggs"] = eggs
	var rank := clampi(int(egg.get("quality", 0)), 0, EGG_BY_RANK.size() - 1)
	return EGG_BY_RANK[rank]

func incubate_egg(incubator_idx: int) -> bool:
	var c := _coop()
	var incs: Array = c.get("incubators", [])
	if incubator_idx < 0 or incubator_idx >= incs.size():
		return false
	var inc: Dictionary = incs[incubator_idx]
	if bool(inc.get("occupied", false)):
		return false
	inc["occupied"] = true
	inc["days_left"] = 3
	return true

# --- DayUpdate() Fiel à ROM --------------------------------------------------

func day_update() -> void:
	if _story == null:
		return
	_day_update_coop()
	_day_update_barn()
	_day_update_pet(_story.dog, true)
	if bool(_story.has_horse):
		_day_update_pet(_story.horse, false)

func _day_update_coop() -> void:
	var c := _coop()
	var chickens: Array = c.get("chickens", [])
	var eggs: Array = c.get("eggs", [])

	for i in range(chickens.size()):
		var ch: Dictionary = chickens[i]
		_livestock_day_update(ch)
		# Galinha adulta saudável e feliz bota 1 ovo por dia (até capacidade 8)
		if get_growth_stage(ch) == 1 and not bool(ch.get("sick", false)) and not bool(ch.get("unhappy", false)):
			if eggs.size() < get_coop_capacity():
				eggs.append({
					"slot": i,
					"quality": get_product_rank(ch),
				})
	c["eggs"] = eggs

	# Incubadoras (coop.cc)
	var incs: Array = c.get("incubators", [])
	for inc in incs:
		if bool(inc.get("occupied", false)):
			var left := int(inc.get("days_left", 0))
			if left > 0:
				left -= 1
				inc["days_left"] = left
			if left == 0 and chickens.size() < get_coop_capacity():
				inc["occupied"] = false
				add_chicken("Chick", 0, 0)

func _day_update_barn() -> void:
	var b := _barn()
	var animals: Array = b.get("animals", [])
	var stalls: Array = b.get("pregnancy_stalls", [-1, -1])

	for i in range(animals.size()):
		var a: Dictionary = animals[i]
		_livestock_day_update(a)
		var species := String(a.get("species", ""))
		if species == "cow":
			a["milked"] = false
		elif species == "sheep":
			var dup := int(a.get("days_until_product", 0))
			if dup > 0:
				a["days_until_product"] = dup - 1

		if bool(a.get("pregnant", false)):
			a["days_pregnant"] = mini(31, int(a.get("days_pregnant", 0)) + 1)
			if not bool(a.get("sick", false)):
				a["days_pregnant_healthy"] = mini(31, int(a.get("days_pregnant_healthy", 0)) + 1)

	# Nascimento após 21 dias saudáveis (barn.cc)
	for s in range(stalls.size()):
		var parent_idx := int(stalls[s])
		if parent_idx >= 0 and parent_idx < animals.size():
			var p: Dictionary = animals[parent_idx]
			if bool(p.get("pregnant", false)) and int(p.get("days_pregnant_healthy", 0)) >= 21:
				if animals.size() < get_barn_capacity():
					var sp := String(p.get("species", "cow"))
					if sp == "cow":
						add_cow("Calf", 0, 0)
					else:
						add_sheep("Lamb", 0, 0)
					p["pregnant"] = false
					p["days_pregnant"] = 0
					p["days_pregnant_healthy"] = 0
					stalls[s] = -1
	b["pregnancy_stalls"] = stalls

func _livestock_day_update(a: Dictionary) -> void:
	# animal.cc DayUpdate
	if int(a.get("age", 0)) <= 1022:
		a["age"] = int(a.get("age", 0)) + 1
	a["brushed"] = false
	a["talked"] = false

	# livestock.cc DayUpdate
	var was_fed := bool(a.get("fed", false))
	if was_fed:
		if int(a.get("days_fed", 0)) < 31:
			a["days_fed"] = int(a.get("days_fed", 0)) + 1
		a["fed"] = false

	a["current_outdoor_minutes"] = 0

	var unhappy := bool(a.get("unhappy", false))
	if unhappy:
		if was_fed and (randi() % 100) < RATE_FED_HAPPY:
			unhappy = false
	else:
		if not was_fed and (randi() % 100) < RATE_UNFED_UNHAPPY:
			unhappy = true
	a["unhappy"] = unhappy

	if unhappy:
		a["days_unhappy"] = mini(7, int(a.get("days_unhappy", 0)) + 1)
	else:
		a["days_unhappy"] = 0

	var sick := bool(a.get("sick", false))
	if not sick and unhappy:
		var idx := clampi(maxi(0, int(a.get("days_unhappy", 0)) - 1), 0, 6)
		if (randi() % 100) < RATE_UNHAPPY_SICK[idx]:
			sick = true
	a["sick"] = sick

	if sick:
		a["days_sick"] = mini(7, int(a.get("days_sick", 0)) + 1)
	else:
		a["days_sick"] = 0

func _day_update_pet(pet: Dictionary, disable_decay: bool) -> void:
	if int(pet.get("age", 0)) <= 1022:
		pet["age"] = int(pet.get("age", 0)) + 1
	pet["brushed"] = false
	pet["talked"] = false
	pet["has_played_today"] = false
	pet["has_talked_today"] = false
	if not disable_decay and (randi() % 100) < 10:
		add_affection(pet, -1)
