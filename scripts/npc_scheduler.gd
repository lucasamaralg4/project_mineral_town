extends Node

## NPCScheduler - Gerenciador de rotinas, NPCs sazonais, festivais e dialogos
## extraidos diretamente da ROM (baserom.gba / fomt_decomp).

const SCHEDULES_DB := "res://data/npc_schedules.json"
const DIALOGUES_DB := "res://data/npc_dialogues.json"
const FESTIVALS_DB := "res://data/festivals.json"
const CHARS_DB := "res://data/characters_database.json"
const NPC_SCENE := preload("res://scenes/npc.tscn")

var schedules: Dictionary = {}   # npc_id -> {variants, selector_lut, festival_overrides}
var dialogues: Dictionary = {}   # npc_id -> {script_ids, lines}
var festivals: Array = []        # [{season, day, name, map_id, start_min, end_min}]
var characters: Dictionary = {}  # npc_id -> {name, ...}

var _loaded: bool = false

func _ready() -> void:
	ensure_loaded()

func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	schedules = _load_json_dict(SCHEDULES_DB).get("npcs", {})
	dialogues = _load_json_dict(DIALOGUES_DB).get("npcs", {})
	festivals = _load_json_dict(FESTIVALS_DB).get("festivals", [])
	characters = _load_json_dict(CHARS_DB)
	print("[NPCScheduler] %d rotinas, %d dialogos, %d festivais carregados." % [
		schedules.size(), dialogues.size(), festivals.size()
	])

func _load_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("[NPCScheduler] Arquivo ausente: %s" % path)
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	var json := JSON.new()
	var ok := json.parse(f.get_as_text()) == OK
	f.close()
	if ok and json.data is Dictionary:
		return json.data
	return {}

## Converte hora/minuto do relogio para minutos a partir das 06:00 AM (padrao ROM).
func minutes_from_6am(hour: int, minute: int) -> int:
	if hour >= 6:
		return (hour - 6) * 60 + minute
	return (hour + 18) * 60 + minute

func weather_bucket(weather_name: String) -> int:
	match weather_name:
		"Sunny": return 0
		"Rainy", "Snowy": return 1
		"Typhoon", "Blizzard": return 2
	return 0

## Retorna o festival da data (ou {} se nao houver).
func festival_on(season: int, day: int) -> Dictionary:
	ensure_loaded()
	for f in festivals:
		if int(f.get("season", -1)) == season and int(f.get("day", -1)) == day:
			return f
	return {}

## Retorna o festival ativo no horario atual (ou {}).
func is_festival_active(season: int, day: int, hour: int, minute: int) -> Dictionary:
	var f := festival_on(season, day)
	if f.is_empty():
		return {}
	var now_min := minutes_from_6am(hour, minute)
	if now_min >= int(f.get("start_min", 0)) and now_min <= int(f.get("end_min", 1440)):
		return f
	return {}

## Retorna o indice da variante de agenda ativa na ROM para o NPC, ou -1 se ausente.
func get_active_schedule_index(npc_id: String, season: int, day: int, weekday: int, weather_name: String) -> int:
	ensure_loaded()
	var data: Dictionary = schedules.get(npc_id, {})
	if data.is_empty():
		return -1

	var fest := festival_on(season, day)
	if not fest.is_empty():
		var f_key := "%d_%d" % [season, day]
		var overrides: Dictionary = data.get("festival_overrides", {})
		if overrides.has(f_key):
			return int(overrides[f_key])

	var wb := weather_bucket(weather_name)
	var lut_key := "%d_%d_%d_%d" % [season, weekday, wb, 1 if not fest.is_empty() else 0]
	var lut: Dictionary = data.get("selector_lut", {})
	return int(lut.get(lut_key, 0))

## Retorna a lista de NPCs presentes em `map_id` no instante atual (ou informado):
## [{id, name, x, y, facing, lines, waypoints}]
func get_npcs_in_map(
	map_id: int,
	season: int = -1,
	day: int = -1,
	weekday: int = -1,
	hour: int = -1,
	minute: int = -1,
	weather_name: String = ""
) -> Array:
	ensure_loaded()
	if season < 0: season = int(GameManager.season)
	if day < 0: day = GameManager.day
	if weekday < 0: weekday = GameManager.weekday
	if hour < 0: hour = GameManager.hour
	if minute < 0: minute = GameManager.minute
	if weather_name == "": weather_name = GameManager.weather

	var lookup_map := map_id
	if MapDatabase.is_outdoor(map_id) and map_id % 2 == 1:
		lookup_map = map_id - 1

	var now_min := minutes_from_6am(hour, minute)
	var out: Array = []

	for npc_id in schedules:
		var s_idx := get_active_schedule_index(npc_id, season, day, weekday, weather_name)
		if s_idx < 0:
			continue
		var variants: Array = schedules[npc_id].get("variants", [])
		if s_idx >= variants.size():
			continue
		var entries: Array = variants[s_idx]
		if entries.is_empty():
			continue

		var active_entry: Dictionary = {}
		for e in entries:
			if int(e.get("time_min", 0)) <= now_min:
				active_entry = e
			else:
				break

		if active_entry.is_empty() or int(active_entry.get("map_id", -1)) != lookup_map:
			continue

		var resolved := _resolve_entry_state(active_entry, lookup_map, now_min)
		out.append({
			"id": npc_id,
			"name": get_display_name(npc_id),
			"x": resolved["pos"].x,
			"y": resolved["pos"].y,
			"entry_key": "%d_%d" % [lookup_map, int(active_entry.get("time_min", 0))],
			"facing": int(active_entry.get("facing", 0)),
			"mode": String(active_entry.get("mode", "static")),
			"lines": get_lines_for(npc_id),
			"path_segments": resolved["path_segments"],
			"patrol_points": resolved["patrol_points"]
		})

	# 7 Duendes da Colheita na Cabana dos Duendes (Map 52)
	if lookup_map == 52:
		var sprites := ["chef", "nappy", "timid", "hoggy", "staid", "bold", "aqua"]
		for i in range(sprites.size()):
			var sid: String = sprites[i]
			var sp_pos := Vector2(56.0 + float(i % 4) * 36.0, 112.0 + float(i / 4) * 32.0)
			out.append({
				"id": sid,
				"name": get_display_name(sid),
				"x": sp_pos.x,
				"y": sp_pos.y,
				"entry_key": "52_0",
				"facing": 0,
				"mode": "static",
				"lines": get_lines_for(sid),
				"path_segments": [],
				"patrol_points": []
			})

	# Gourmet no Cooking Festival (Spring 22, Rose Square = Map 2, 10:00..18:00)
	var fest := is_festival_active(season, day, hour, minute)
	if not fest.is_empty() and season == 0 and day == 22 and lookup_map == 2:
		out.append({
			"id": "gourmet",
			"name": get_display_name("gourmet"),
			"x": 640.0,
			"y": 240.0,
			"entry_key": "2_fest_22",
			"facing": 0,
			"mode": "static",
			"lines": get_lines_for("gourmet"),
			"path_segments": [],
			"patrol_points": []
		})

	return out

func _clamp_to_map(pos: Vector2, map_id: int, margin: float = 16.0) -> Vector2:
	var sz := MapDatabase.map_size_px(map_id)
	if sz != Vector2.ZERO:
		return Vector2(
			clampf(pos.x, margin, maxf(margin, sz.x - margin)),
			clampf(pos.y, margin, maxf(margin, sz.y - margin))
		)
	return pos

## Calcula posicao inicial e segmentos cronometrados [{pos, speed}] a partir
## dos ScriptPoints de 8 bytes da ROM para o instante `now_min`.
func _resolve_entry_state(entry: Dictionary, map_id: int, now_min: int) -> Dictionary:
	var mode := String(entry.get("mode", "static"))
	var margin := 0.0 if mode == "transit" else 16.0
	var cur := _clamp_to_map(Vector2(float(entry.get("x", 0)), float(entry.get("y", 0))), map_id, margin)
	var base_t := int(entry.get("time_min", 0))
	var wps: Array = entry.get("waypoints", [])

	var path_segments: Array = []
	var patrol_points: Array = []
	var sec_per_min: float = 25.0 / 59.7275

	if mode == "transit":
		var running_pos := cur
		var prev_t := base_t
		for wp in wps:
			var wp_t := base_t + int(wp.get("t", 0))
			var coord := float(wp.get("coord", 0))
			var next_pos := running_pos
			if String(wp.get("axis", "x")) == "y":
				next_pos.y = coord
			else:
				next_pos.x = coord
			next_pos = _clamp_to_map(next_pos, map_id, 0.0)

			var dt_min := maxi(1, wp_t - prev_t)
			var dist := running_pos.distance_to(next_pos)
			var seg_speed := clampf(dist / (float(dt_min) * sec_per_min), 34.0, 180.0)

			if wp_t <= now_min:
				cur = next_pos
			elif prev_t < now_min and now_min < wp_t:
				var frac := float(now_min - prev_t) / float(dt_min)
				cur = running_pos.lerp(next_pos, frac)
				path_segments.append({"pos": next_pos, "speed": seg_speed})
			else:
				path_segments.append({"pos": next_pos, "speed": seg_speed})

			running_pos = next_pos
			prev_t = wp_t
	elif mode == "patrol":
		var running_pos := cur
		for wp in wps:
			var coord := float(wp.get("coord", 0))
			var next_pos := running_pos
			if absf(coord - running_pos.x) <= absf(coord - running_pos.y) or (absf(coord - running_pos.x) > 8.0 and absf(coord - running_pos.y) > 220.0):
				next_pos.x = coord
			else:
				next_pos.y = coord
			next_pos = _clamp_to_map(next_pos, map_id, 16.0)
			var wait_sec := clampf(float(wp.get("wait", 60)) / 60.0, 0.5, 4.0)
			patrol_points.append({
				"pos": next_pos,
				"wait": wait_sec,
				"dir": int(wp.get("dir", 0)) & 3
			})
			running_pos = next_pos

	return {
		"pos": cur,
		"path_segments": path_segments,
		"patrol_points": patrol_points
	}

func get_display_name(npc_id: String) -> String:
	ensure_loaded()
	if characters.has(npc_id):
		return String(characters[npc_id].get("name", npc_id.capitalize()))
	return npc_id.capitalize()

func get_intro_for(npc_id: String) -> Array:
	ensure_loaded()
	return dialogues.get(npc_id, {}).get("intro", [])

func get_lines_for(npc_id: String) -> Array:
	ensure_loaded()
	var entry: Dictionary = dialogues.get(npc_id, {})
	var lines: Array = entry.get("daily", entry.get("lines", []))
	if lines.is_empty():
		return ["..."]
	return lines


## Sincroniza os nos NPC dentro de `container` com a agenda atual de `map_id`.
## Adiciona quem chegou, atualiza caminhos apenas na troca de ScheduleEntry
## e conclui o trajeto ate a porta/saida quando o NPC sai do mapa.
func sync_map_npcs(map_id: int, container: Node, _is_initial_load: bool = false) -> int:
	if container == null:
		return 0
	var desired := get_npcs_in_map(map_id)
	var by_id: Dictionary = {}
	for entry in desired:
		by_id[String(entry["id"])] = entry

	var existing: Dictionary = {}
	for child in container.get_children():
		if child.is_in_group("npcs"):
			var cid := String(child.character_id)
			if not by_id.has(cid):
				if not child.is_leaving:
					child.start_leaving_current_path()
			else:
				existing[cid] = child

	for cid in by_id:
		var entry: Dictionary = by_id[cid]
		var target_pos := Vector2(float(entry["x"]), float(entry["y"]))
		var segs: Array = entry.get("path_segments", [])
		var mode := String(entry.get("mode", "static"))
		var patrols: Array = entry.get("patrol_points", [])
		var e_key := String(entry.get("entry_key", ""))

		if existing.has(cid):
			var npc = existing[cid]
			if npc.active_entry_key != e_key:
				npc.active_entry_key = e_key
				npc.is_leaving = false
				npc.auto_wander = false
				npc.schedule_mode = mode
				npc.patrol_points = patrols
				npc.default_facing = int(entry.get("facing", 0))
				if not segs.is_empty():
					npc.set_timed_path(segs, false)
				elif npc.global_position.distance_to(target_pos) > 4.0:
					npc.set_timed_path([{"pos": target_pos, "speed": npc.STEP_SPEED}], false)
		else:
			var npc = NPC_SCENE.instantiate()
			npc.character_id = cid
			npc.display_name = String(entry["name"])
			npc.lines = entry["lines"]
			npc.auto_wander = false
			npc.schedule_mode = mode
			npc.patrol_points = patrols
			npc.default_facing = int(entry.get("facing", 0))
			npc.active_entry_key = e_key
			npc.position = target_pos
			container.add_child(npc)
			if not segs.is_empty():
				npc.set_timed_path(segs, false)
			elif npc.has_method("set_facing_id"):
				npc.set_facing_id(npc.default_facing)

	return by_id.size()


## Procura o NPC mais proximo a frente do jogador para conversar.
func find_npc_in_front(player_pos: Vector2, facing_vec: Vector2i, tree: SceneTree):
	if tree == null:
		return null
	var front_pos := player_pos + Vector2(facing_vec) * 16.0
	var best = null
	var best_dist := 18.0
	for npc in tree.get_nodes_in_group("npcs"):
		if not is_instance_valid(npc):
			continue
		var d: float = (npc as Node2D).global_position.distance_to(front_pos)
		if d < best_dist:
			best_dist = d
			best = npc
	return best
