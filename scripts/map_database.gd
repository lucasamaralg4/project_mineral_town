extends Node

## MapDatabase - Banco de mapas do FoMT extraido do ROM.
##
## Combina tres fontes:
##   * data/maps_collision.json   -> grade de solidos + pontos de interacao (do ROM)
##   * assets/tilesets/world/world_manifest.json     -> map_id -> PNG externo
##   * assets/tilesets/interiors/interiors_manifest.json -> map_id -> PNG interno
##
## Os mapas externos tem variante de inverno: ids pares sao a versao normal,
## o id+1 e a mesma area no inverno.

const COLLISION_DB := "res://data/maps_collision.json"
const DOORS_DB := "res://data/map_doors.json"
const WARPS_DB := "res://data/map_warps.json"
const OBJECTS_DB := "res://data/map_objects.json"
const DIALOGUES_DB := "res://data/dialogues_clean.json"
const WORLD_MANIFEST := "res://assets/tilesets/world/world_manifest.json"
const INTERIORS_MANIFEST := "res://assets/tilesets/interiors/interiors_manifest.json"
const WORLD_DIR := "res://assets/tilesets/world/"
const INTERIORS_DIR := "res://assets/tilesets/interiors/"
const OUTDOOR_MAX_ID := 17

var maps: Dictionary = {}        # "0" -> {name, width, height, solid, interactions}
var backgrounds: Dictionary = {} # int map_id -> res path
var foregrounds: Dictionary = {} # int map_id -> res path (BG1 overlay)

## Índice rápido: map_id -> {tile_index_8px: script_id}
var _interactions: Dictionary = {}
var _warps: Dictionary = {}
var _exec_calls: Dictionary = {}
var _dialogues: Dictionary = {}
var _warps_loaded: bool = false
var _dialogues_loaded: bool = false

var _loaded: bool = false

func _ready() -> void:
	ensure_loaded()

func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true

	_load_collision_db()
	_load_manifests()

	print("[MapDatabase] %d mapas, %d backgrounds." % [maps.size(), backgrounds.size()])

func _load_collision_db() -> void:
	if not FileAccess.file_exists(COLLISION_DB):
		push_error("[MapDatabase] %s nao encontrado" % COLLISION_DB)
		return

	var file := FileAccess.open(COLLISION_DB, FileAccess.READ)
	var json := JSON.new()
	var ok := json.parse(file.get_as_text()) == OK
	file.close()
	if not ok:
		push_error("[MapDatabase] JSON invalido em %s" % COLLISION_DB)
		return

	var raw = json.data
	if not (raw is Dictionary):
		return

	var raw_maps: Dictionary = raw.get("maps", {})
	for key in raw_maps:
		var entry: Dictionary = raw_maps[key]
		var map_id := int(entry.get("id", int(key)))
		var interactions: Array = entry.get("interactions", [])
		maps[key] = {
			"id": map_id,
			"name": String(entry.get("name", "Map %s" % key)),
			"width": int(entry.get("width", 0)),
			"height": int(entry.get("height", 0)),
			"solid": Marshalls.base64_to_raw(String(entry.get("solid_b64", ""))),
			"water": Marshalls.base64_to_raw(String(entry.get("water_b64", ""))),
			"interactions": interactions
		}

		# Índice tile(8px) -> script, para achar a interação em frente ao jogador
		var index: Dictionary = {}
		for item in interactions:
			if item is Array and item.size() >= 3:
				index[int(item[0]) + int(item[1]) * 4096] = int(item[2])
		_interactions[map_id] = index

func _load_manifests() -> void:
	_load_manifest(WORLD_MANIFEST, WORLD_DIR)
	_load_manifest(INTERIORS_MANIFEST, INTERIORS_DIR)

func _load_manifest(path: String, dir: String) -> void:
	if not FileAccess.file_exists(path):
		push_warning("[MapDatabase] manifest ausente: %s" % path)
		return

	var file := FileAccess.open(path, FileAccess.READ)
	var json := JSON.new()
	var ok := json.parse(file.get_as_text()) == OK
	file.close()
	if not ok or not (json.data is Dictionary):
		push_warning("[MapDatabase] manifest invalido: %s" % path)
		return

	var data: Dictionary = json.data
	for key in data:
		var info = data[key]
		if not (info is Dictionary):
			continue
		var map_id := int(info.get("map_id", -1))
		if map_id < 0:
			continue
		backgrounds[map_id] = dir + String(key)
		if info.has("fg_file"):
			foregrounds[map_id] = dir + String(info["fg_file"])

# --- Consultas ---------------------------------------------------------------

func has_map(map_id: int) -> bool:
	ensure_loaded()
	return maps.has(str(map_id))

func get_map(map_id: int) -> Dictionary:
	ensure_loaded()
	return maps.get(str(map_id), {})

func map_name(map_id: int) -> String:
	return String(get_map(map_id).get("name", "Map %d" % map_id))

func map_size_px(map_id: int) -> Vector2:
	var info := get_map(map_id)
	return Vector2(int(info.get("width", 0)) * 8, int(info.get("height", 0)) * 8)

func is_outdoor(map_id: int) -> bool:
	return map_id >= 0 and map_id <= OUTDOOR_MAX_ID

# --- Interações (portas, placas) ---------------------------------------------

## Script que dispara ao interagir com o tile 8x8 (0 = nenhum).
func interaction_script(map_id: int, tx: int, ty: int) -> int:
	ensure_loaded()
	if not _interactions.has(map_id):
		return 0
	return int(_interactions[map_id].get(tx + ty * 4096, 0))

func _ensure_warps_loaded() -> void:
	if _warps_loaded:
		return
	_warps_loaded = true

	if not FileAccess.file_exists(WARPS_DB):
		push_warning("[MapDatabase] %s ausente: portas nao vao funcionar." % WARPS_DB)
		return

	var file := FileAccess.open(WARPS_DB, FileAccess.READ)
	var json := JSON.new()
	var ok := json.parse(file.get_as_text()) == OK
	file.close()
	if not ok or not (json.data is Dictionary):
		return

	_warps = json.data.get("warps", {})
	_exec_calls = json.data.get("exec_calls", {})
	print("[MapDatabase] %d scripts com warp, %d com Execute_Script." % [_warps.size(), _exec_calls.size()])

## Destinos de um script de porta: [[mapa, x, y], ...]
func warps_for_script(script_id: int) -> Array:
	_ensure_warps_loaded()
	return _warps.get(str(script_id), [])

func _ensure_dialogues_loaded() -> void:
	if _dialogues_loaded:
		return
	_dialogues_loaded = true

	if not FileAccess.file_exists(DIALOGUES_DB):
		return

	var file := FileAccess.open(DIALOGUES_DB, FileAccess.READ)
	var json := JSON.new()
	var ok := json.parse(file.get_as_text()) == OK
	file.close()
	if not ok or not (json.data is Dictionary):
		return

	var scripts: Dictionary = json.data.get("scripts", {})
	for key in scripts:
		_dialogues[int(key)] = scripts[key].get("lines", [])

## Falas de um script (usado por placas e letreiros).
func dialogue_for_script(script_id: int) -> Array:
	_ensure_dialogues_loaded()
	return _dialogues.get(script_id, [])

# --- Objetos examináveis -----------------------------------------------------

var _objects: Dictionary = {}       # map_id -> {tile_index: texto}
var _objects_loaded: bool = false

func _ensure_objects_loaded() -> void:
	if _objects_loaded:
		return
	_objects_loaded = true

	if not FileAccess.file_exists(OBJECTS_DB):
		push_warning("[MapDatabase] %s ausente: objetos sem descricao." % OBJECTS_DB)
		return

	var file := FileAccess.open(OBJECTS_DB, FileAccess.READ)
	var json := JSON.new()
	var ok := json.parse(file.get_as_text()) == OK
	file.close()
	if not ok or not (json.data is Dictionary):
		return

	var sources: Dictionary = json.data.get("objects", {})
	var total := 0
	for key in sources:
		var index: Dictionary = {}
		for row in sources[key]:
			if row is Array and row.size() >= 4:
				index[int(row[0]) + int(row[1]) * 4096] = String(row[3])
				total += 1
		_objects[int(key)] = index

	print("[MapDatabase] %d objetos examinaveis." % total)

## Descrição do objeto no tile 8x8 ("" se o tile não for um objeto).
func object_text(map_id: int, tx: int, ty: int) -> String:
	_ensure_objects_loaded()
	if not _objects.has(map_id):
		return ""
	return String(_objects[map_id].get(tx + ty * 4096, ""))

var _doors: Dictionary = {}          # map_id -> Array[Dictionary]
var _doors_loaded: bool = false

func _ensure_doors_loaded() -> void:
	if _doors_loaded:
		return
	_doors_loaded = true

	if not FileAccess.file_exists(DOORS_DB):
		return

	var file := FileAccess.open(DOORS_DB, FileAccess.READ)
	var json := JSON.new()
	var ok := json.parse(file.get_as_text()) == OK
	file.close()
	if not ok or not (json.data is Dictionary):
		return

	for d in json.data.get("doors", []):
		if not (d is Dictionary):
			continue
		var mid := int(d.get("map", -1))
		if mid < 0:
			continue
		if not _doors.has(mid):
			_doors[mid] = []
		_doors[mid].append(d)

## Retorna o dicionario completo da porta/ponto interativo PRESS em `(px, py)` ou `{}`.
func door_at(map_id: int, px: float, py: float) -> Dictionary:
	_ensure_doors_loaded()
	var lookup_id := map_id
	if is_outdoor(map_id) and map_id % 2 == 1:
		lookup_id = map_id - 1

	# Portas condicionais das 3 casas extras do protagonista (ROM scripts 529, 91, 107)
	if lookup_id == 6 and GameManager.has_town_cottage \
	and px >= 536.0 and px <= 560.0 and py >= 88.0 and py <= 112.0:
		return {"map": 6, "to": 55, "spawn": [120, 208], "facing": 1}
	if lookup_id == 14 and GameManager.has_mountain_cottage \
	and px >= 348.0 and px <= 372.0 and py >= 120.0 and py <= 146.0:
		return {"map": 14, "to": 53, "spawn": [120, 208], "facing": 1}
	if lookup_id == 8 and GameManager.has_beach_cottage \
	and px >= 248.0 and px <= 272.0 and py >= 480.0 and py <= 508.0:
		return {"map": 8, "to": 54, "spawn": [120, 208], "facing": 1}

	for d in _doors.get(lookup_id, []):
		if px >= float(d.get("x0", 0)) and px <= float(d.get("x1", 0)) \
		and py >= float(d.get("y0", 0)) and py <= float(d.get("y1", 0)):
			return d

	return {}

## Destino de porta do tile: [mapa, x, y] ou [] se o tile não for porta.
func door_destination(map_id: int, tx: int, ty: int) -> Array:
	var d := door_at(map_id, float(tx * 8 + 4), float(ty * 8 + 4))
	if d.is_empty():
		return []
	var sp: Array = d.get("spawn", [0, 0])
	return [int(d.get("to", 0)), sp[0], sp[1]]

## Scripts chamados por este via Execute_Script.
func exec_calls_for_script(script_id: int) -> Array:
	_ensure_warps_loaded()
	return _exec_calls.get(str(script_id), [])

func all_map_ids() -> Array:
	ensure_loaded()
	var out: Array = []
	for key in maps:
		out.append(int(key))
	out.sort()
	return out

## Somente mapas que têm imagem renderizada (alguns pisos de mina e a área de
## tutorial não foram renderizados para PNG).
func travelable_map_ids() -> Array:
	ensure_loaded()
	var out: Array = []
	for key in maps:
		var map_id := int(key)
		if backgrounds.has(map_id):
			out.append(map_id)
	out.sort()
	return out

## Caminho do PNG, considerando a variante de inverno para mapas externos,
## as versoes limpas (sem maquinas/casas desbloqueaveis) e interiores de animais.
func background_for(map_id: int, season_name: String = "") -> String:
	var s_name := season_name if season_name != "" else String(GameManager.SEASON_FULL_NAMES[GameManager.season])
	var is_w := (s_name == "Winter")
	match map_id:
		6, 7: return WORLD_DIR + ("town_south_winter_clean.png" if is_w else "town_south_clean.png")
		8, 9: return WORLD_DIR + ("beach_winter_clean.png" if is_w else "beach_clean.png")
		14, 15: return WORLD_DIR + ("mothers_hill_middle_winter_clean.png" if is_w else "mothers_hill_middle_clean.png")
		36: return INTERIORS_DIR + "chicken_coop_clean.png"
		37: return INTERIORS_DIR + "chicken_coop_upgraded_clean.png"
		38: return INTERIORS_DIR + "barn_clean.png"
		39: return INTERIORS_DIR + "barn_upgraded_clean.png"
	return _resolve_season_path(backgrounds, map_id, season_name)


## Caminho do PNG de foreground (camada GBA BG1 transparente), considerando inverno para mapas externos.
func foreground_for(map_id: int, season_name: String = "") -> String:
	var s_name := season_name if season_name != "" else String(GameManager.SEASON_FULL_NAMES[GameManager.season])
	if map_id in [14, 15]:
		return WORLD_DIR + ("mothers_hill_middle_winter_fg_clean.png" if s_name == "Winter" else "mothers_hill_middle_fg_clean.png")
	return _resolve_season_path(foregrounds, map_id, season_name)


func _resolve_season_path(table: Dictionary, map_id: int, season_name: String = "") -> String:
	ensure_loaded()

	if season_name == "":
		season_name = GameManager.SEASON_FULL_NAMES[GameManager.season]

	if is_outdoor(map_id) and season_name == "Winter":
		var winter_id := map_id if map_id % 2 == 1 else map_id + 1
		if table.has(winter_id):
			return String(table[winter_id])

	if table.has(map_id):
		return String(table[map_id])
	return ""

## Um tile 8x8 e solido?
func is_solid(map_id: int, tx: int, ty: int) -> bool:
	var info := get_map(map_id)
	if info.is_empty():
		return true

	var w := int(info["width"])
	var h := int(info["height"])
	if tx < 0 or ty < 0 or tx >= w or ty >= h:
		return true

	# Nos mapas LV2 de galinheiro (37) e celeiro (39), a colisao das maquinas
	# compraveis e gerenciada dinamicamente em WorldMap._build_machines().
	if map_id == 37 and tx >= 2 and tx <= 4 and ty >= 7 and ty <= 8:
		return false
	if map_id == 39 and tx >= 7 and tx <= 14 and ty >= 7 and ty <= 8:
		return false

	var solid: PackedByteArray = info["solid"]
	var index := ty * w + tx
	var byte_index := index >> 3
	if byte_index >= solid.size():
		return true
	return (solid[byte_index] >> (index & 7)) & 1 == 1

func is_solid_px(map_id: int, pos: Vector2) -> bool:
	return is_solid(map_id, int(pos.x) / 8, int(pos.y) / 8)


## Constrói CollisionShape2D retangulares otimizados dentro de `target_body`
## a partir do bitmap de colisão 8x8 da ROM para `map_id`.
func build_solid_colliders(map_id: int, target_body: StaticBody2D) -> int:
	var info := get_map(map_id)
	if info.is_empty() or target_body == null:
		return 0

	var w: int = int(info["width"])
	var h: int = int(info["height"])
	var visited := PackedByteArray()
	visited.resize(w * h)

	var rects: int = 0
	for y in range(h):
		for x in range(w):
			var idx: int = y * w + x
			if visited[idx] == 1 or not is_solid(map_id, x, y):
				continue

			var run: int = 0
			while x + run < w:
				var i: int = y * w + x + run
				if visited[i] == 1 or not is_solid(map_id, x + run, y):
					break
				run += 1

			var rows: int = 1
			while y + rows < h:
				var all_solid := true
				for i in range(run):
					var j: int = (y + rows) * w + x + i
					if visited[j] == 1 or not is_solid(map_id, x + i, y + rows):
						all_solid = false
						break
				if not all_solid:
					break
				rows += 1

			for ry in range(rows):
				for rx in range(run):
					visited[(y + ry) * w + x + rx] = 1

			var shape := RectangleShape2D.new()
			shape.size = Vector2(run * 8, rows * 8)
			var collider := CollisionShape2D.new()
			collider.shape = shape
			collider.position = Vector2(x * 8, y * 8) + shape.size * 0.5
			target_body.add_child(collider)
			rects += 1

	return rects

## Um tile 8x8 e agua (flags & 2)?
func is_water(map_id: int, tx: int, ty: int) -> bool:
	var info := get_map(map_id)
	if info.is_empty():
		return false

	var w := int(info["width"])
	var h := int(info["height"])
	if tx < 0 or ty < 0 or tx >= w or ty >= h:
		return false

	var water: PackedByteArray = info.get("water", PackedByteArray())
	var index := ty * w + tx
	var byte_index := index >> 3
	if byte_index >= water.size():
		return false
	return (water[byte_index] >> (index & 7)) & 1 == 1

## Resolve variante sazonal (Inverno = id+1) para mapas externos (0..17).
func resolve_season_map(map_id: int) -> int:
	if not is_outdoor(map_id):
		return map_id
	var is_winter: bool = String(GameManager.SEASON_FULL_NAMES[GameManager.season]) == "Winter"
	if is_winter:
		return map_id if map_id % 2 == 1 else map_id + 1
	return map_id if map_id % 2 == 0 else map_id - 1

func _body_fits_at(map_id: int, px: float, py: float, w: int, h: int) -> bool:
	if px < 6.0 or py < 6.0 or px > float(w - 6) or py > float(h - 6):
		return false
	for corner in [
		Vector2(px - 5.0, py - 5.0), Vector2(px + 5.0, py - 5.0),
		Vector2(px - 5.0, py + 4.0), Vector2(px + 5.0, py + 4.0)
	]:
		if is_solid_px(map_id, corner):
			return false
	return true

## Preserva a coordenada exata do ROM se o corpo do Pete couber livremente;
## caso contrario procura o pixel livre mais proximo em passos de 8 px.
func find_spawn_point(map_id: int, pos: Vector2, max_radius: int = 16) -> Vector2:
	var info := get_map(map_id)
	if info.is_empty():
		return pos

	var w := int(info["width"]) * 8
	var h := int(info["height"]) * 8
	var clamped := Vector2(clampf(pos.x, 6.0, float(w - 6)), clampf(pos.y, 6.0, float(h - 6)))
	if _body_fits_at(map_id, clamped.x, clamped.y, w, h):
		return clamped

	for radius in range(1, max_radius + 1):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var px := clamped.x + float(dx * 8)
				var py := clamped.y + float(dy * 8)
				if _body_fits_at(map_id, px, py, w, h):
					return Vector2(px, py)

	return clamped
