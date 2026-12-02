class_name MapLinks
extends RefCounted

## MapLinks - Ligações de borda entre mapas (data/map_links.json).
##
## O ROM guarda os warps dentro dos scripts de evento, que ainda não foram
## decodificados. Até lá, estas ligações foram montadas a mão usando as
## aberturas reais medidas na grade de colisão de cada mapa.

const LINKS_DB := "res://data/map_links.json"
const TRIGGERS_DB := "res://data/map_triggers.json"

static var _edges: Array = []
static var _triggers: Dictionary = {}   # map_id -> Array[{x, y, to, spawn}]
static var _overrides: Dictionary = {}  # map_id -> Array[{x, y, to, spawn}] (à mão)
static var _loaded: bool = false
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true

	_load_edges()
	_load_triggers()

static func _load_edges() -> void:
	if not FileAccess.file_exists(LINKS_DB):
		push_warning("[MapLinks] %s nao encontrado" % LINKS_DB)
		return

	var file := FileAccess.open(LINKS_DB, FileAccess.READ)
	var json := JSON.new()
	var ok := json.parse(file.get_as_text()) == OK
	file.close()
	if not ok or not (json.data is Dictionary):
		push_warning("[MapLinks] JSON invalido em %s" % LINKS_DB)
		return

	_edges = json.data.get("edges", [])

	# `overrides`: triggers por tile escritos à mão para o que o ROM não expõe
	# (as saídas da fazenda não usam script de tile).
	for t in json.data.get("overrides", []):
		var map_id := int(t.get("map", -1))
		if map_id < 0:
			continue
		if not _overrides.has(map_id):
			_overrides[map_id] = []
		_overrides[map_id].append(t)

static func _load_triggers() -> void:
	if not FileAccess.file_exists(TRIGGERS_DB):
		return

	var file := FileAccess.open(TRIGGERS_DB, FileAccess.READ)
	var json := JSON.new()
	var ok := json.parse(file.get_as_text()) == OK
	file.close()
	if not ok or not (json.data is Dictionary):
		return

	for t in json.data.get("triggers", []):
		var map_id := int(t.get("map", -1))
		if map_id < 0:
			continue
		if not _triggers.has(map_id):
			_triggers[map_id] = []
		_triggers[map_id].append(t)

	var total := 0
	for key in _triggers:
		total += _triggers[key].size()
	print("[MapLinks] %d ligacoes de borda, %d tiles de transicao do ROM." % [_edges.size(), total])

## Transição exata do ROM: o jogador pisou num tile de saída de área?
static func trigger_at(map_id: int, pos: Vector2, radius: float = 7.0) -> Dictionary:
	ensure_loaded()

	# Overrides têm prioridade: são as saídas específicas de tile.
	for t in _overrides.get(map_id, []):
		if absf(float(t.get("x", 0)) - pos.x) <= radius and absf(float(t.get("y", 0)) - pos.y) <= radius:
			return t

	if not _triggers.has(map_id):
		return {}
	for t in _triggers[map_id]:
		var dx: float = absf(float(t.get("x", 0)) - pos.x)
		var dy: float = absf(float(t.get("y", 0)) - pos.y)
		if dx <= radius and dy <= radius:
			return t
	return {}

## Devolve a ligação que sai de `map_id` pela `edge` na coordenada `coord`.
## `edge` é "north" | "south" | "east" | "west".
static func find(map_id: int, edge: String, coord: float) -> Dictionary:
	ensure_loaded()
	for link in _edges:
		if not (link is Dictionary):
			continue
		if int(link.get("map", -1)) != map_id:
			continue
		if String(link.get("edge", "")) != edge:
			continue
		var span: Array = link.get("from_px", [])
		if span.size() != 2:
			continue
		if coord >= float(span[0]) and coord <= float(span[1]):
			return link
	return {}

## Detecta se o jogador saiu do mapa e devolve {"edge", "coord"} ou {}.
static func edge_of(pos: Vector2, size_px: Vector2) -> Dictionary:
	if pos.y >= size_px.y:
		return {"edge": "south", "coord": pos.x}
	if pos.y <= 0.0:
		return {"edge": "north", "coord": pos.x}
	if pos.x <= 0.0:
		return {"edge": "west", "coord": pos.y}
	if pos.x >= size_px.x:
		return {"edge": "east", "coord": pos.y}
	return {}

## Atalho: resolve a transição para uma posição, se houver.
static func transition_for(map_id: int, pos: Vector2, size_px: Vector2) -> Dictionary:
	var edge_info := edge_of(pos, size_px)
	if edge_info.is_empty():
		return {}
	return find(map_id, String(edge_info["edge"]), float(edge_info["coord"]))
