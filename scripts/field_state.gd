class_name FieldState
extends RefCounted

## FieldState - Estado persistente da fazenda (grade 43x25 de 16x16 px).
##
## Vive no GameManager para sobreviver a troca de cenas: antes deste modulo o
## FarmField recriava a grade inteira em _ready(), ou seja, entrar na casa e
## voltar apagava tudo que o jogador tinha arado/plantado.
##
## Regras autenticas implementadas:
##  * Enxada so ara terra limpa (nao ara sobre mato/pedra/galho/cultura).
##  * Regador so molha terra arada / culturas.
##  * Foice corta mato e cultura; Machado derruba galho; Martelo quebra pedra.
##  * Cultura so cresce no dia em que foi regada (chuva rega de graca).
##  * Cultura da estacao errada seca e morre na virada da estacao.
##  * Cultura sem agua por 4 dias seguidos seca e morre.
##  * Culturas rebrotaveis (cucumber, strawberry, tomato, corn, ...) voltam a
##    um estagio anterior apos a colheita e amadurecem de novo.

const COLS: int = 43
const ROWS: int = 25
const TILE: int = 16
const ORIGIN_X: int = 272
const ORIGIN_Y: int = 176

enum PlotState {
	UNTILLED,
	TILLED,
	WATERED,
	WEED,
	STONE,
	BRANCH,
	SEEDED,
	GROWING,
	RIPE,
	WITHERED
}

var plots: Array = []
var initialized: bool = false

# --- Inicializacao -----------------------------------------------------------

func ensure_initialized() -> void:
	if initialized:
		return
	_build_demo_field()
	initialized = true

func initialize_new_game() -> void:
	plots.clear()
	plots.resize(COLS * ROWS)
	for y in range(ROWS):
		for x in range(COLS):
			var plot := new_plot()
			var hash_val := (x * 37 + y * 59 + x * y * 13) % 100
			if hash_val < 9:
				plot["state"] = PlotState.WEED
			elif hash_val < 17:
				plot["state"] = PlotState.STONE
			elif hash_val < 25:
				plot["state"] = PlotState.BRANCH
			plots[y * COLS + x] = plot
	initialized = true

func new_plot() -> Dictionary:
	return {
		"state": PlotState.UNTILLED,
		"crop_id": "",
		"stage": 0,
		"growth": 0,
		"watered": false,
		"withered": false,
		"dry_days": 0,
		"demo": false
	}

## Cenario inicial: fazenda com entulho espalhado + canteiros de demonstracao.
## Os canteiros levam a flag "demo" para sobreviverem a virada de estacao
## (sao um mostruario visual, nao parte do ciclo economico).
func _build_demo_field() -> void:
	plots.clear()
	plots.resize(COLS * ROWS)

	for y in range(ROWS):
		for x in range(COLS):
			var idx := y * COLS + x
			var plot := new_plot()

			# Entulho autentico espalhado pela fazenda
			var hash_val := (x * 37 + y * 59 + x * y * 13) % 100
			if hash_val < 9:
				plot["state"] = PlotState.WEED
			elif hash_val < 17:
				plot["state"] = PlotState.STONE
			elif hash_val < 25:
				plot["state"] = PlotState.BRANCH

			# Corredores livres ao redor dos canteiros de demonstracao
			if x <= 11 and y <= 7:
				plot["state"] = PlotState.UNTILLED

			# Cluster de entulho ao lado do spawn para testar ferramentas ja
			if x == 12 and y == 0:
				plot["state"] = PlotState.WEED
			elif x == 13 and y == 0:
				plot["state"] = PlotState.BRANCH
			elif x == 14 and y == 0:
				plot["state"] = PlotState.STONE
			elif x == 12 and y == 1:
				plot["state"] = PlotState.BRANCH
			elif x == 13 and y == 1:
				plot["state"] = PlotState.STONE
			elif x == 14 and y == 1:
				plot["state"] = PlotState.WEED

			# --- Canteiros de demonstracao (3x3 cada) ---
			if x >= 0 and x <= 2 and y >= 0 and y <= 2:
				_set_demo_crop(plot, "turnip", PlotState.RIPE, true)
			elif x >= 4 and x <= 6 and y >= 0 and y <= 2:
				_set_demo_crop(plot, "strawberry", PlotState.RIPE, true)
			elif x >= 8 and x <= 10 and y >= 0 and y <= 2:
				_set_demo_crop(plot, "moondrop_flower", PlotState.RIPE, true)
			elif x >= 0 and x <= 2 and y >= 4 and y <= 6:
				_set_demo_crop(plot, "pink_cat_flower", PlotState.RIPE, false)
			elif x >= 4 and x <= 6 and y >= 4 and y <= 6:
				_set_demo_crop(plot, "blue_magic_grass" if x == 4 else "red_magic_grass", PlotState.RIPE, true)
			elif x >= 8 and x <= 10 and y >= 4 and y <= 6:
				if x == 8:
					_set_demo_crop(plot, "corn", PlotState.GROWING, true, 0)
				elif x == 9:
					_set_demo_crop(plot, "corn", PlotState.GROWING, true, 1 if y < 5 else 2)
				else:
					_set_demo_crop(plot, "corn", PlotState.RIPE, true)
			elif x == 3 and y == 0:
				plot["state"] = PlotState.WEED
			elif x == 3 and y == 1:
				plot["state"] = PlotState.BRANCH
			elif x == 3 and y == 2:
				plot["state"] = PlotState.STONE

			plots[idx] = plot

func _set_demo_crop(plot: Dictionary, crop_id: String, state: int, watered: bool, stage: int = -1) -> void:
	var crop := CropsDB.get_crop(crop_id)
	if crop.is_empty():
		return

	var n := CropsDB.stages(crop_id)
	var d := CropsDB.days_to_grow(crop_id)

	plot["crop_id"] = crop_id
	plot["watered"] = watered
	plot["demo"] = true
	plot["state"] = state

	if state == PlotState.RIPE or stage < 0 or stage >= n:
		plot["growth"] = d
	else:
		# growth minimo que produz exatamente `stage`
		var growth := int(ceil(float(d) * float(stage) / float(n - 1)))
		plot["growth"] = clampi(growth, 0, d - 1)

	sync(plot)

# --- Coordenadas -------------------------------------------------------------

func index_of(gx: int, gy: int) -> int:
	if gx < 0 or gx >= COLS or gy < 0 or gy >= ROWS:
		return -1
	return gy * COLS + gx

func coords_of(idx: int) -> Vector2i:
	if idx < 0 or idx >= plots.size():
		return Vector2i(-1, -1)
	return Vector2i(idx % COLS, idx / COLS)

## Indice da celula da grade de plantio que contem `pos` no mundo (-1 se fora).
func index_at_world(pos: Vector2) -> int:
	var gx := int(floor((pos.x - float(ORIGIN_X)) / float(TILE)))
	var gy := int(floor((pos.y - float(ORIGIN_Y)) / float(TILE)))
	return index_of(gx, gy)

func plot_at_world(pos: Vector2) -> Dictionary:
	var idx := index_at_world(pos)
	if idx < 0:
		return {}
	return plots[idx]

func is_blocking(state: int) -> bool:
	return state in [
		PlotState.WEED,
		PlotState.STONE,
		PlotState.BRANCH,
		PlotState.GROWING,
		PlotState.RIPE,
		PlotState.WITHERED
	]

# --- Sincronizacao estagio/estado a partir do crescimento --------------------

## Recalcula `stage` e `state` a partir de `growth`/`watered`.
func sync(plot: Dictionary) -> void:
	var crop_id := String(plot.get("crop_id", ""))
	if crop_id == "" or not CropsDB.has(crop_id):
		return

	var d := CropsDB.days_to_grow(crop_id)
	var growth := int(plot.get("growth", 0))
	plot["stage"] = CropsDB.stage_for(crop_id, growth)

	if int(plot.get("state", 0)) == PlotState.WITHERED:
		return

	if growth >= d:
		plot["state"] = PlotState.RIPE
	elif growth > 0:
		plot["state"] = PlotState.GROWING
	else:
		plot["state"] = PlotState.SEEDED

# --- Ferramentas -------------------------------------------------------------

func till(idx: int) -> bool:
	if idx < 0 or idx >= plots.size():
		return false
	var plot: Dictionary = plots[idx]
	# Enxada so ara terra limpa: nao ara sobre mato, pedra, galho ou cultura.
	if int(plot["state"]) != PlotState.UNTILLED:
		return false
	plot["state"] = PlotState.TILLED
	plot["crop_id"] = ""
	plot["growth"] = 0
	plot["stage"] = 0
	plot["watered"] = false
	plot["dry_days"] = 0
	return true

func water(idx: int) -> bool:
	if idx < 0 or idx >= plots.size():
		return false
	var plot: Dictionary = plots[idx]
	var state := int(plot["state"])
	if state in [PlotState.UNTILLED, PlotState.WEED, PlotState.STONE, PlotState.BRANCH, PlotState.WITHERED]:
		return false
	plot["watered"] = true
	if state == PlotState.TILLED:
		plot["state"] = PlotState.WATERED
	return true

func sickle(idx: int) -> bool:
	if idx < 0 or idx >= plots.size():
		return false
	var plot: Dictionary = plots[idx]
	var state := int(plot["state"])

	if state == PlotState.WEED:
		plots[idx] = new_plot()
		return true

	if state in [PlotState.GROWING, PlotState.RIPE, PlotState.WITHERED]:
		plot["state"] = PlotState.TILLED
		plot["crop_id"] = ""
		plot["growth"] = 0
		plot["stage"] = 0
		plot["dry_days"] = 0
		plot["demo"] = false
		return true

	return false

func axe(idx: int) -> bool:
	if idx < 0 or idx >= plots.size():
		return false
	if int(plots[idx]["state"]) != PlotState.BRANCH:
		return false
	plots[idx] = new_plot()
	return true

func hammer(idx: int) -> bool:
	if idx < 0 or idx >= plots.size():
		return false
	var plot: Dictionary = plots[idx]
	var state := int(plot["state"])
	if state in [PlotState.STONE, PlotState.TILLED, PlotState.WATERED, PlotState.SEEDED]:
		plots[idx] = new_plot()
		return true
	return false

# --- Plantio -----------------------------------------------------------------

## Terra pronta para receber semente?
func can_plant(idx: int) -> bool:
	if idx < 0 or idx >= plots.size():
		return false
	var state := int(plots[idx]["state"])
	return state in [PlotState.TILLED, PlotState.WATERED]

## Semeia em area 3x3 centrada em `center_idx` (autentico FoMT: uma sacola
## cobre 3x3, e so a terra arada recebe a semente).
## Retorna quantas celulas foram plantadas.
func plant(crop_id: String, center_idx: int, season_name: String) -> int:
	if not CropsDB.has(crop_id):
		return 0
	if season_name == "Winter":
		return 0

	var crop := CropsDB.get_crop(crop_id)
	var planted := 0
	var center := coords_of(center_idx)
	if center.x < 0:
		return 0

	# 1/16 de chance da Magic Grass virar Red Magic Grass (autentico FoMT)
	var spawn_id := crop_id
	var red_variant = crop.get("magic_red_variant", null)
	if red_variant != null and randf() < float(crop.get("magic_red_chance", 0.0)):
		spawn_id = String(red_variant)

	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var idx := index_of(center.x + dx, center.y + dy)
			if idx < 0 or not can_plant(idx):
				continue
			var plot: Dictionary = plots[idx]
			plot["crop_id"] = spawn_id
			plot["growth"] = 0
			plot["stage"] = 0
			plot["state"] = PlotState.SEEDED
			plot["dry_days"] = 0
			plot["demo"] = false
			plot["withered"] = false
			planted += 1

	return planted

# --- Colheita ----------------------------------------------------------------

## Colhe a cultura madura em `idx` e devolve o id do item colhido ("" se nada).
func harvest(idx: int) -> String:
	if idx < 0 or idx >= plots.size():
		return ""
	var plot: Dictionary = plots[idx]
	if int(plot["state"]) != PlotState.RIPE:
		return ""

	var crop_id := String(plot.get("crop_id", ""))
	if crop_id == "":
		return ""

	var item_id := CropsDB.harvest_of(crop_id)
	if item_id == "":
		return ""

	plot["demo"] = false

	if CropsDB.is_regrowable(crop_id):
		var d := CropsDB.days_to_grow(crop_id)
		plot["growth"] = maxi(0, d - CropsDB.regrow_days(crop_id))
		plot["state"] = PlotState.GROWING
		plot["dry_days"] = 0
		sync(plot)
	else:
		plot["state"] = PlotState.TILLED
		plot["crop_id"] = ""
		plot["growth"] = 0
		plot["stage"] = 0
		plot["dry_days"] = 0

	return item_id

# --- Virada do dia -----------------------------------------------------------

## Aplica o crescimento do dia que terminou, depois seca a terra e, se estiver
## chovendo, rega tudo de novo para o dia que comecou.
func advance_day(season_name: String, weather: String) -> void:
	for idx in range(plots.size()):
		var plot: Dictionary = plots[idx]
		var state := int(plot["state"])

		if state in [PlotState.SEEDED, PlotState.GROWING, PlotState.RIPE]:
			var crop_id := String(plot.get("crop_id", ""))
			if crop_id == "" or not CropsDB.has(crop_id):
				continue

			# Mostruario visual nao participa das regras de estacao/secagem
			if bool(plot.get("demo", false)):
				continue

			# Virada de estacao: cultura fora de estacao morre
			if String(CropsDB.season(crop_id)) != season_name:
				_wither(plot)
				continue

			if state == PlotState.RIPE:
				continue

			if bool(plot["watered"]):
				plot["growth"] = int(plot["growth"]) + 1
				plot["dry_days"] = 0
				sync(plot)
			else:
				plot["dry_days"] = int(plot.get("dry_days", 0)) + 1
				if int(plot["dry_days"]) >= CropsDB.wither_after_unwatered_days:
					_wither(plot)

	# A terra seca com o amanhecer
	dry_all()

	# Chuva rega tudo automaticamente
	if weather in ["Rainy", "Typhoon"]:
		apply_rain_watering()

func _wither(plot: Dictionary) -> void:
	plot["state"] = PlotState.WITHERED
	plot["withered"] = true
	plot["watered"] = false

func dry_all() -> void:
	for plot in plots:
		var state := int(plot["state"])
		if state == PlotState.WATERED:
			plot["state"] = PlotState.TILLED
		if state in [PlotState.TILLED, PlotState.WATERED, PlotState.SEEDED,
				PlotState.GROWING, PlotState.RIPE, PlotState.WITHERED]:
			plot["watered"] = false

func apply_rain_watering() -> int:
	var count := 0
	for plot in plots:
		var state := int(plot["state"])
		if state in [PlotState.TILLED, PlotState.WATERED, PlotState.SEEDED,
				PlotState.GROWING, PlotState.RIPE]:
			plot["watered"] = true
			if state == PlotState.TILLED:
				plot["state"] = PlotState.WATERED
			count += 1
	return count

# --- Utilidades de leitura ---------------------------------------------------

func count_ripe() -> int:
	var n := 0
	for plot in plots:
		if int(plot["state"]) == PlotState.RIPE:
			n += 1
	return n

func count_growing() -> int:
	var n := 0
	for plot in plots:
		if int(plot["state"]) in [PlotState.SEEDED, PlotState.GROWING]:
			n += 1
	return n

# --- Serializacao ------------------------------------------------------------

## Formato compacto por celula: [estado, cultura, crescimento, regada, dias_seco, demo]
## Mantem o save pequeno (1075 celulas) e independente dos nomes dos campos.
func to_save_array() -> Array:
	var out: Array = []
	out.resize(plots.size())
	for i in range(plots.size()):
		var plot: Dictionary = plots[i]
		out[i] = [
			int(plot["state"]),
			String(plot.get("crop_id", "")),
			int(plot.get("growth", 0)),
			1 if bool(plot.get("watered", false)) else 0,
			int(plot.get("dry_days", 0)),
			1 if bool(plot.get("demo", false)) else 0
		]
	return out

## Restaura a grade a partir do array salvo. Devolve false se o tamanho nao bate.
func load_from_save_array(data: Array) -> bool:
	if data.size() != COLS * ROWS:
		push_warning("[FieldState] Save com %d celulas (esperado %d); mantendo o campo atual." % [data.size(), COLS * ROWS])
		return false

	plots.clear()
	plots.resize(data.size())

	for i in range(data.size()):
		var row = data[i]
		var plot := new_plot()
		if row is Array and row.size() >= 6:
			plot["state"] = int(row[0])
			plot["crop_id"] = String(row[1])
			plot["growth"] = int(row[2])
			plot["watered"] = int(row[3]) != 0
			plot["dry_days"] = int(row[4])
			plot["demo"] = int(row[5]) != 0
			plot["withered"] = int(row[0]) == PlotState.WITHERED

		plot["stage"] = 0
		if String(plot["crop_id"]) != "":
			sync(plot)
		plots[i] = plot

	initialized = true
	return true
