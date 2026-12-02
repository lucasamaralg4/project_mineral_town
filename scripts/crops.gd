class_name CropsDB
extends RefCounted

## CropsDB - Base de dados de culturas do Harvest Moon: Friends of Mineral Town.
##
## Carrega `res://data/crops_db.json` uma unica vez e expoe as consultas usadas
## pelo motor de crescimento (FieldState) e pela camada visual (FarmField).
##
## Tabela extraida da planilha oficial de culturas do GBA:
##   Turnip 4d | Potato 7d | Cucumber 9d (+5) | Strawberry 8d (+2) | Cabbage 14d
##   Toy Flower 12d | Grass 11d (+11) | Onion 7d | Tomato 9d (+3) | Corn 14d (+3)
##   Pineapple 20d (+5) | Pumpkin 14d | Moondrop 6d | Pink Cat 6d
##   Carrot 7d | Eggplant 9d (+3) | Sweet Potato 5d (+2) | Spinach 5d
##   Green Pepper 7d (+2) | Magic Grass 10d
##
## TODO(rom): conferir days_to_grow/regrow_days contra a tabela de culturas da ROM
## (regiao 0x0810EBB8+) numa segunda passada. O motor nao muda, so os numeros.

const DB_PATH := "res://data/crops_db.json"
const TEXTURE_DIR := "res://assets/tilesets/crops/growing/%s_stage_%d_24h.png"
const WITHERED_DIR := "res://assets/tilesets/crops/growing/%s_stage_withered.png"

static var _crops: Dictionary = {}
static var _seed_to_crop: Dictionary = {}
static var _loaded: bool = false

## Quantos dias consecutivos sem regar antes de uma cultura secar e morrer.
static var wither_after_unwatered_days: int = 4

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true

	if not FileAccess.file_exists(DB_PATH):
		push_error("[CropsDB] crops_db.json nao encontrado em %s" % DB_PATH)
		return

	var file := FileAccess.open(DB_PATH, FileAccess.READ)
	if file == null:
		push_error("[CropsDB] Falha ao abrir %s" % DB_PATH)
		return

	var json := JSON.new()
	var err := json.parse(file.get_as_text())
	file.close()
	if err != OK:
		push_error("[CropsDB] JSON invalido em %s (linha %d): %s" % [DB_PATH, json.get_error_line(), json.get_error_message()])
		return

	var root: Dictionary = json.data if json.data is Dictionary else {}
	_crops = root.get("crops", {})

	var meta: Dictionary = root.get("_meta", {})
	wither_after_unwatered_days = int(meta.get("with_after_unwatered_days", 4))

	_seed_to_crop.clear()
	for crop_id in _crops:
		var seed_id = _crops[crop_id].get("seed", null)
		if seed_id != null and not _seed_to_crop.has(seed_id):
			_seed_to_crop[seed_id] = crop_id

	print("[CropsDB] %d culturas carregadas (%d sementes mapeadas)." % [_crops.size(), _seed_to_crop.size()])

# --- Consultas basicas -------------------------------------------------------

static func all_ids() -> Array:
	ensure_loaded()
	return _crops.keys()

static func has(crop_id: String) -> bool:
	ensure_loaded()
	return _crops.has(crop_id)

static func get_crop(crop_id: String) -> Dictionary:
	ensure_loaded()
	if _crops.has(crop_id):
		return _crops[crop_id]
	return {}

static func display_name(crop_id: String) -> String:
	return get_crop(crop_id).get("name", crop_id.capitalize())

static func season(crop_id: String) -> String:
	return get_crop(crop_id).get("season", "")

static func seed_of(crop_id: String) -> String:
	var s = get_crop(crop_id).get("seed", null)
	return "" if s == null else String(s)

static func harvest_of(crop_id: String) -> String:
	var h = get_crop(crop_id).get("harvest", null)
	return "" if h == null else String(h)

static func stages(crop_id: String) -> int:
	return max(2, int(get_crop(crop_id).get("stages", 2)))

static func days_to_grow(crop_id: String) -> int:
	return max(1, int(get_crop(crop_id).get("days_to_grow", 1)))

static func regrow_days(crop_id: String) -> int:
	return max(0, int(get_crop(crop_id).get("regrow_days", 0)))

static func is_regrowable(crop_id: String) -> bool:
	return regrow_days(crop_id) > 0

static func shippable(crop_id: String) -> bool:
	return bool(get_crop(crop_id).get("shippable", true))

static func seed_price(crop_id: String) -> int:
	return int(get_crop(crop_id).get("seed_price", 0))

## Cultura plantada por uma semente ("" se a semente nao for conhecida).
static func crop_for_seed(seed_id: String) -> String:
	ensure_loaded()
	return String(_seed_to_crop.get(seed_id, ""))

static func is_seed(item_id: String) -> bool:
	ensure_loaded()
	return _seed_to_crop.has(item_id)

static func crops_for_season(season_name: String) -> Array:
	ensure_loaded()
	var out: Array = []
	for crop_id in _crops:
		if String(_crops[crop_id].get("season", "")) == season_name:
			out.append(crop_id)
	out.sort()
	return out

# --- Progressao / estagio visual --------------------------------------------

## Estagio visual (0..stages-1) correspondente a `growth` dias regados acumulados.
static func stage_for(crop_id: String, growth: int) -> int:
	var n := stages(crop_id)
	var d := days_to_grow(crop_id)
	if growth <= 0:
		return 0
	if growth >= d:
		return n - 1
	return clampi(int(floor(float(growth) * float(n - 1) / float(d))), 0, n - 1)

## Dias regados necessarios para sair do estagio 0 (usado no relatorio/HUD).
static func days_to_ripe(crop_id: String, current_growth: int = 0) -> int:
	return max(0, days_to_grow(crop_id) - current_growth)

static func stage_texture_path(crop_id: String, stage: int) -> String:
	return TEXTURE_DIR % [crop_id, clampi(stage, 0, stages(crop_id) - 1)]

static func withered_texture_path(crop_id: String) -> String:
	return WITHERED_DIR % crop_id

## A ROM nao trouxe sprite de murcha para 8 culturas (outono + pink cat).
## Nesse caso a camada visual desenha o ultimo estagio tingido de marrom.
static func has_withered_texture(crop_id: String) -> bool:
	return ResourceLoader.exists(withered_texture_path(crop_id))
