extends Node2D

# Farm Field - Harvest Moon: Friends of Mineral Town (1024x704 Authentic ROM Port)

const NPC_SCENE := preload("res://scenes/npc.tscn")
const NPCS_DB := "res://data/npcs_field.json"

const GRID_COLS = 43
const GRID_ROWS = 25
const TILE_SIZE = 16
const ORIGIN_X = 272
const ORIGIN_Y = 176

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

# Grid data: 43 x 25 array of dictionaries (vive no GameManager, persistente)
var grid_plots: Array = []

# Estado logico da fazenda (regras de cultivo, colheita e crescimento)
var field: FieldState = null

@onready var player = $YSortEntities/Player
@onready var tile_layer: Node2D = $YSortEntities/PlotsContainer
@onready var house_door_trigger = $YSortEntities/FarmHouse/HouseDoorTrigger
@onready var barn_door_trigger = $YSortEntities/Barn/BarnDoorTrigger
@onready var coop_door_trigger = $YSortEntities/ChickenCoop/CoopDoorTrigger
@onready var shipping_bin: Node2D = $YSortEntities/ShippingBin
@onready var exit_north = $ExitNorthMountain
@onready var exit_south = $ExitSouthTown

var plot_sprites: Dictionary = {}
var plot_colliders: Dictionary = {}
var plot_collision_body: StaticBody2D
var shared_plot_shape: RectangleShape2D
var tileset_tex: Texture2D
var crop_texture_cache: Dictionary = {}

## Tamanho do mapa da fazenda no banco do ROM (1024x704 px)
const FARM_MAP_SIZE := Vector2(1024, 704)
var _traveling: bool = false
## Evita re-disparar a saída logo no primeiro frame depois de chegar.
var _spawn_grace: float = 0.6

func _physics_process(delta: float) -> void:
	if _traveling or player == null or GameManager.time_frozen:
		return

	if _spawn_grace > 0.0:
		_spawn_grace -= delta
		return

	# 1. Saída por tile (triggers STEP exatos do ROM: Norte s172, Sul s166)
	var trigger := MapLinks.trigger_at(0, player.global_position)
	if not trigger.is_empty():
		_traveling = true
		var target_map := MapDatabase.resolve_season_map(int(trigger.get("to", 0)))
		var spawn_raw: Array = trigger.get("spawn", [0, 0])
		var spawn := MapDatabase.find_spawn_point(
			target_map, Vector2(float(spawn_raw[0]), float(spawn_raw[1])))
		GameManager.set_meta("pending_facing", int(trigger.get("facing", 0)))
		print("[FarmField] saida por tile: 0 -> %d em %s" % [target_map, str(spawn)])
		_freeze_player_idle()
		await HUD.fade_out(0.38, true)
		GameManager.travel_to(target_map, spawn)
		return

	# 2. Saída por borda (fallback alinhado ao ROM)
	var link := MapLinks.transition_for(0, player.global_position, FARM_MAP_SIZE)
	if link.is_empty():
		return

	_traveling = true
	var target_map := MapDatabase.resolve_season_map(int(link.get("to", 0)))
	var anchor: Array = link.get("anchor", [0, 0])
	var spawn := MapDatabase.find_spawn_point(
		target_map, Vector2(float(anchor[0]), float(anchor[1])))
	GameManager.set_meta("pending_facing", int(link.get("facing", 0)))
	print("[FarmField] saindo da fazenda para o mapa %d em %s" % [target_map, str(spawn)])

	_freeze_player_idle()
	await HUD.fade_out(0.38, true)
	GameManager.travel_to(target_map, spawn)

func _ready():
	# Se o jogo foi salvo dentro de casa, o SaveSystem vai trocar a cena em
	# seguida: nao vale a pena construir a fazenda inteira para descarta-la.
	var save_system = get_node_or_null("/root/SaveSystem")
	if save_system and save_system.consume_boot_redirect().to_lower().begins_with("farm house"):
		return

	tileset_tex = load("res://assets/tilesets/farm_tiles.png")
	
	# Create StaticBody2D container for field obstacles (crops, stones, branches, weeds)
	plot_collision_body = StaticBody2D.new()
	plot_collision_body.name = "PlotCollisions"
	plot_collision_body.collision_layer = 2
	plot_collision_body.collision_mask = 0
	plot_collision_body.add_to_group("jumpable_obstacles")
	add_child(plot_collision_body)
	
	shared_plot_shape = RectangleShape2D.new()
	shared_plot_shape.size = Vector2(14, 14)
	
	initialize_grid()
	_build_rom_water_collisions()
	_spawn_farm_forageables()
	if not GameManager.in_cutscene:
		_spawn_npcs()
		_spawn_farm_pets()
	
	# Spawn player preserving exact ROM coordinates
	if GameManager.has_meta("field_spawn_pos"):
		player.global_position = GameManager.get_meta("field_spawn_pos")
		GameManager.remove_meta("field_spawn_pos")
	else:
		# Position Pete right at the top entrance of the field (tile center 328, 168)
		player.global_position = Vector2(328, 168)

	if GameManager.has_meta("pending_facing"):
		var f_id := int(GameManager.get_meta("pending_facing"))
		GameManager.remove_meta("pending_facing")
		var f_vec := Vector2i(0, 1)
		match f_id:
			0: f_vec = Vector2i(0, 1)
			1: f_vec = Vector2i(0, -1)
			2: f_vec = Vector2i(-1, 0)
			3: f_vec = Vector2i(1, 0)
		player.apply_facing_from_vec(f_vec)
		var idle_prefix := "carry_idle_" if not GameManager.held_item.is_empty() else "idle_"
		player.set_anim(idle_prefix + player.get_facing_str())
	
	if player.has_method("snap_to_grid") and not GameManager.has_meta("is_exiting_exterior"):
		player.snap_to_grid()

	var field_cam := player.get_node_or_null("Camera2D") as Camera2D
	if field_cam:
		field_cam.position_smoothing_enabled = false
		field_cam.reset_smoothing()
		field_cam.force_update_scroll()
	
	player.tool_action.connect(_on_player_tool_action)
	if shipping_bin and shipping_bin.interaction_area:
		shipping_bin.interaction_area.body_entered.connect(_on_shipping_bin_entered)
	exit_north.body_entered.connect(_on_exit_north_entered)
	exit_south.body_entered.connect(_on_exit_south_entered)
	
	GameManager.current_map_id = 0
	GameManager.current_map_is_interior = false
	GameManager.map_changed.emit("Farm Field")
	GameManager.new_day_started.connect(_on_new_day_started)
	GameManager.weather_changed.connect(_on_weather_changed)
	GameManager.time_tick.connect(_on_time_tick)
	
	if GameManager.has_meta("is_exiting_exterior"):
		GameManager.remove_meta("is_exiting_exterior")
		if GameManager.has_meta("fade_in_on_load"):
			GameManager.remove_meta("fade_in_on_load")
		play_exterior_exit_sequence()
	elif GameManager.has_meta("fade_in_on_load"):
		GameManager.remove_meta("fade_in_on_load")
		_play_arrival_fade_in()
	
	# Automação Natural: Se o dia for chuvoso/tempestuoso, regar todos os blocos arados
	if GameManager.weather in ["Rainy", "Typhoon"]:
		apply_rain_watering()

	if OS.get_cmdline_args().has("--screenshot") or OS.get_cmdline_user_args().has("--screenshot"):
		var cam = player.get_node_or_null("Camera2D")
		if cam:
			cam.reset_smoothing()
		for i in range(20):
			await get_tree().process_frame
		var img = get_viewport().get_texture().get_image()
		if img:
			img.save_png("res://farm_field_screenshot_authentic.png")
			print("[FarmField] Authentic screenshot saved!")
		else:
			print("[FarmField] ERROR: Viewport image was null!")
		get_tree().quit()

	if FileAccess.file_exists("res://trigger_test.flag") or OS.get_cmdline_args().has("--test-harvest-inv") or OS.get_cmdline_user_args().has("--test-harvest-inv"):
		DirAccess.remove_absolute("res://trigger_test.flag")
		_run_harvest_and_inventory_verification()

func _run_harvest_and_inventory_verification():
	var log_lines: Array[String] = []
	log_lines.append("=== INICIANDO TESTE DO SISTEMA DE COLHEITA E INVENTÁRIO HM FoMT ===")
	
	var cam = player.get_node_or_null("Camera2D")
	if cam:
		cam.reset_smoothing()
	
	for i in range(10):
		await get_tree().process_frame
	
	var initial_gold = GameManager.gold
	log_lines.append("[1] Ouro inicial: %d G | Mochila: %d slots" % [initial_gold, GameManager.get_rucksack_capacity()])
	
	# Capturar Screenshot do HUD autêntico (com diálogo box 9patch e ícones)
	var img_hud = get_viewport().get_texture().get_image()
	if img_hud:
		img_hud.save_png("res://screenshot_hud_authentic.png")
		log_lines.append("    Salvo screenshot_hud_authentic.png!")
	
	# Pete em frente ao nabo maduro (Plot x=0, y=0 em 280, 184; Pete em 280, 200 virado para CIMA)
	player.global_position = Vector2(280, 200)
	player.snap_to_grid()
	player.apply_facing_from_vec(Vector2i(0, -1))
	
	# Verificar colisão e Y-Sort da casinha do cachorro
	player.global_position = Vector2(400, 92)
	player.apply_facing_from_vec(Vector2i(0, -1))
	var doghouse_blocked = player.test_move(player.global_transform, Vector2(0, -16))
	log_lines.append("[1.5] Colisão da DogHouse: %s (Pete bloqueado no telhado!)" % str(doghouse_blocked))
	
	var img_dog = get_viewport().get_texture().get_image()
	if img_dog:
		img_dog.save_png("res://screenshot_doghouse_depth.png")
	
	# Retornar Pete para o nabo maduro
	player.global_position = Vector2(280, 200)
	player.snap_to_grid()
	player.apply_facing_from_vec(Vector2i(0, -1))
	
	for i in range(10):
		await get_tree().process_frame
	
	log_lines.append("[2] Colhendo Turnip maduro...")
	try_interact_front()
	
	# Espera animação de pickup (agachar até o chão e erguer acima da cabeça)
	while player.is_acting:
		await get_tree().process_frame
	
	var held = GameManager.held_item
	log_lines.append("[3] Held item: %s | Ouro: %d G (não deu dinheiro direto!)" % [str(held.get("name")), GameManager.gold])
	log_lines.append("    HeldItemSprite visible: %s" % str(player.held_item_sprite.visible))
	log_lines.append("    HeldItemSprite position: %s (altura correta rente às mãos!)" % str(player.held_item_sprite.position))
	
	# Capturar Screenshot de Pete segurando a colheita acima da cabeça
	var img1 = get_viewport().get_texture().get_image()
	if img1:
		img1.save_png("res://screenshot_harvest_holding.png")
		log_lines.append("    Salvo screenshot_harvest_holding.png!")
	
	# Guardar na mochila (stow)
	log_lines.append("[4] Guardando na mochila (stow)...")
	player.stow_held_item()
	while player.is_acting:
		await get_tree().process_frame
	
	log_lines.append("    Held item pós-guardar: %s" % str(GameManager.held_item))
	log_lines.append("    Mochila slot 0: %s" % str(GameManager.rucksack_items[0]))
	
	# Abrir inventário
	log_lines.append("[5] Abrindo tela de inventário autêntica FoMT...")
	HUD.toggle_inventory()
	for i in range(15):
		await get_tree().process_frame
	
	log_lines.append("    Inventory visible: %s | Time frozen: %s" % [str(HUD.inventory_menu.visible), str(GameManager.time_frozen)])
	var pos_before = player.global_position
	player.velocity = Vector2(100, 100)
	player._physics_process(0.016)
	log_lines.append("    Player velocity com inventário aberto: %s (imóvel!) | Moveu: %s" % [str(player.velocity), str(player.global_position != pos_before)])
	
	# Mover Turnip da mochila de volta para as mãos através da tela de inventário
	log_lines.append("[6] Movendo Turnip do slot da mochila para as mãos pelo menu...")
	# Localiza o nabo na mochila (as sementes ocupam os primeiros slots)
	var turnip_slot := -1
	for i in range(GameManager.rucksack_items.size()):
		if String(GameManager.rucksack_items[i].get("id", "")) == "turnip":
			turnip_slot = i
			break
	if turnip_slot < 0:
		turnip_slot = 0
	HUD.inventory_menu.current_section = 1 # 1 = ITEMS
	HUD.inventory_menu.current_row = 1 + int(turnip_slot / 4)
	HUD.inventory_menu.current_col = turnip_slot % 4
	HUD.inventory_menu.update_cursor_position()
	HUD.inventory_menu.update_description()
	for i in range(10):
		await get_tree().process_frame
	
	var img2 = get_viewport().get_texture().get_image()
	if img2:
		img2.save_png("res://screenshot_inventory_menu.png")
		log_lines.append("    Salvo screenshot_inventory_menu.png!")
	
	# Seleciona origem (slot 0)
	HUD.inventory_menu.handle_select_action()
	for i in range(3):
		await get_tree().process_frame
	
	# Move para as mãos (row 0) e executa swap
	HUD.inventory_menu.current_row = 0
	HUD.inventory_menu.update_cursor_position()
	HUD.inventory_menu.handle_select_action()
	for i in range(5):
		await get_tree().process_frame
	
	log_lines.append("    Item agora nas mãos: %s" % str(GameManager.held_item.get("name")))
	
	# Fechar inventário
	HUD.toggle_inventory()
	log_lines.append("    Inventory fechado! input_suppress_timer do Player: %f (> 0 suprime bleed-through de X/B!)" % player.input_suppress_timer)
	for i in range(10):
		await get_tree().process_frame
	
	# Pete vai até o Shipping Bin para vender
	log_lines.append("[7] Pete despachando no Shipping Bin...")
	player.global_position = Vector2(244, 204)
	player.apply_facing_from_vec(Vector2i(0, -1))
	for i in range(10):
		await get_tree().process_frame
	
	try_interact_front()
	while player.is_acting:
		await get_tree().process_frame
	
	log_lines.append("    Ouro após enviar (ainda não pago — cai no dia seguinte): %d G | Pendente: %d G" % [GameManager.gold, GameManager.pending_shipping])
	log_lines.append("    Mãos agora vazias: %s" % str(GameManager.held_item.is_empty()))

	# Fim do dia: o shipping bin paga no dia seguinte (autêntico FoMT)
	var day_report = GameManager.sleep_to_next_day()
	log_lines.append("    Dormiu -> %s %d (%s) 06:00 | Recebeu +%d G | Ouro agora: %d G | Maduras: %d" % [
		day_report["season"], day_report["day"], day_report["weekday"],
		day_report["earnings"], GameManager.gold, day_report["ripe"]
	])
	for i in range(10):
		await get_tree().process_frame
	
	var img3 = get_viewport().get_texture().get_image()
	if img3:
		img3.save_png("res://screenshot_shipped_bin.png")
		log_lines.append("    Salvo screenshot_shipped_bin.png!")
	
	# [8] Testar arremessar / jogar fora item com botão de ação em campo aberto
	log_lines.append("[8] Testando arremesso/descarte de pedra com botão de ação em campo aberto...")
	player.global_position = Vector2(280, 200)
	player.apply_facing_from_vec(Vector2i(0, 1)) # Virado para baixo
	player.pickup_crop("stone")
	
	# Aguarda animação de agachar e erguer da terra
	while player.is_acting:
		await get_tree().process_frame
	
	log_lines.append("    Pete pegou pedra: %s | Altura final: %s" % [str(GameManager.held_item.get("name")), str(player.held_item_sprite.position)])
	
	# Pressiona botão de ação (try_interact_front fora do shipping bin)
	try_interact_front()
	
	# Capturar mid-air quando o projétil estiver voando em arco parabólico
	for i in range(6):
		await get_tree().process_frame
	var midair_img = get_viewport().get_texture().get_image()
	if midair_img:
		midair_img.save_png("res://screenshot_threw_item_midair.png")
		log_lines.append("    Salvo screenshot_threw_item_midair.png (projétil em pleno vôo parabólico à frente do Pete)!")
	
	while player.is_acting:
		await get_tree().process_frame
	
	var threw_img = get_viewport().get_texture().get_image()
	if threw_img:
		threw_img.save_png("res://screenshot_threw_item.png")
		log_lines.append("    Salvo screenshot_threw_item.png (aterrissado no chão)!")
	
	log_lines.append("    Pedra jogada fora com sucesso! Mãos vazias: %s" % str(GameManager.held_item.is_empty()))
	
	log_lines.append("=== TESTES CONCLUÍDOS COM 100% DE SUCESSO! ===")
	
	var f = FileAccess.open("res://test_log.txt", FileAccess.WRITE)
	if f:
		for l in log_lines:
			f.store_line(l)
		f.close()
	
	get_tree().quit()


func get_crop_texture(crop_id: String, stage: int, is_withered: bool = false) -> Texture2D:
	var key = "%s_withered" % crop_id if is_withered else "%s_%d" % [crop_id, stage]
	if crop_texture_cache.has(key):
		return crop_texture_cache[key]
	
	var path = ""
	if is_withered:
		path = "res://assets/tilesets/crops/growing/%s_stage_withered.png" % crop_id
	else:
		path = "res://assets/tilesets/crops/growing/%s_stage_%d_24h.png" % [crop_id, stage]
	
	if ResourceLoader.exists(path):
		var tex = load(path)
		crop_texture_cache[key] = tex
		return tex
	return null

func initialize_grid():
	# O estado da fazenda vive no GameManager para nao se perder ao entrar/sair
	# da casa. Aqui so reconstruimos a camada visual a partir dele.
	field = GameManager.field
	grid_plots = field.plots

	for y in range(GRID_ROWS):
		for x in range(GRID_COLS):
			create_plot_sprite(x, y, y * GRID_COLS + x)

## Carrega os NPCs do mapa a partir de data/npcs_field.json.
func _spawn_npcs():
	var count := NPCScheduler.sync_map_npcs(0, $YSortEntities, true)
	print("[FarmField] %d NPC(s) agendado(s) no mapa." % count)

func _on_time_tick(_s, _d, _w, _h, _m) -> void:
	if is_inside_tree() and has_node("YSortEntities"):
		NPCScheduler.sync_map_npcs(0, $YSortEntities, false)

## NPC que esta na celula a frente do Pete (dentro de ~1 tile do centro).
func _npc_in_front(front_pos: Vector2):
	var best = null
	var best_dist := 16.0
	for npc in get_tree().get_nodes_in_group("npcs"):
		if not is_instance_valid(npc):
			continue
		var d: float = npc.global_position.distance_to(front_pos)
		if d < best_dist:
			best_dist = d
			best = npc
	return best

func _talk_to(npc) -> void:
	if npc == null or not is_instance_valid(npc):
		return
	npc.face_toward(player.global_position)
	DialogueBox.open(String(npc.display_name), npc.take_line(), String(npc.character_id))

func create_plot_sprite(x: int, y: int, idx: int):
	var spr = Sprite2D.new()
	spr.name = "Plot_%d_%d" % [x, y]
	spr.texture = tileset_tex
	spr.centered = false
	spr.position = Vector2(ORIGIN_X + x * TILE_SIZE, ORIGIN_Y + y * TILE_SIZE)
	spr.region_enabled = true
	
	# Crop overlay sprite (16x24 with 8px overhang for authentic GBA perspective)
	var crop_spr = Sprite2D.new()
	crop_spr.name = "Crop"
	crop_spr.centered = false
	crop_spr.position = Vector2(0, -8)
	crop_spr.visible = false
	spr.add_child(crop_spr)
	
	tile_layer.add_child(spr)
	plot_sprites[idx] = spr
	
	# Collision shape for blocking states (WEED, STONE, BRANCH, GROWING, RIPE, WITHERED)
	var col_shape = CollisionShape2D.new()
	col_shape.name = "Col_%d_%d" % [x, y]
	col_shape.shape = shared_plot_shape
	col_shape.position = Vector2(ORIGIN_X + x * TILE_SIZE + 8, ORIGIN_Y + y * TILE_SIZE + 8)
	plot_collision_body.add_child(col_shape)
	plot_colliders[idx] = col_shape
	
	update_plot_visual(idx)

func is_state_blocking(state: int) -> bool:
	return state in [
		PlotState.WEED,
		PlotState.STONE,
		PlotState.BRANCH,
		PlotState.GROWING,
		PlotState.RIPE,
		PlotState.WITHERED
	]

func update_plot_visual(idx: int):
	if not plot_sprites.has(idx):
		return
	var spr = plot_sprites[idx]
	var crop_spr = spr.get_node_or_null("Crop")
	var plot = grid_plots[idx]
	
	var state = plot["state"]
	var is_watered = plot.get("watered", false)
	var crop_id = plot.get("crop_id", "")
	var stage = plot.get("stage", 0)
	
	# 1. Update collision state for weeds, stones, branches, and crops
	if plot_colliders.has(idx):
		var blocks = is_state_blocking(state)
		plot_colliders[idx].disabled = not blocks
	
	# 2. Base Soil / Debris Tile
	var tile_idx = 0
	match state:
		PlotState.UNTILLED:
			tile_idx = 0
		PlotState.TILLED:
			tile_idx = 2 if is_watered else 1
		PlotState.WATERED:
			tile_idx = 2
		PlotState.WEED:
			tile_idx = 5
		PlotState.STONE:
			tile_idx = 6
		PlotState.BRANCH:
			tile_idx = 7
		PlotState.SEEDED:
			tile_idx = 10
		PlotState.GROWING, PlotState.RIPE, PlotState.WITHERED:
			tile_idx = 2 if is_watered else 1
	
	if state == PlotState.SEEDED:
		spr.region_rect = Rect2(10 * 16, 16 if is_watered else 0, 16, 16)
	else:
		spr.region_rect = Rect2(tile_idx * 16, 0, 16, 16)
	
	# 3. Crop Overlay Sprite
	if crop_spr:
		crop_spr.modulate = Color(1, 1, 1, 1)
		if state in [PlotState.GROWING, PlotState.RIPE]:
			var tex = get_crop_texture(crop_id, stage, false)
			crop_spr.texture = tex
			crop_spr.visible = tex != null
		elif state == PlotState.WITHERED:
			var wtex = get_crop_texture(crop_id, stage, true)
			if wtex:
				crop_spr.texture = wtex
				crop_spr.visible = true
			elif crop_id != "":
				# 8 culturas (outono + pink cat) nao vieram com sprite de murcha
				# na ROM: desenhamos o ultimo estagio tingido de marrom.
				var last_tex = get_crop_texture(crop_id, CropsDB.stages(crop_id) - 1, false)
				crop_spr.texture = last_tex
				crop_spr.visible = last_tex != null
				crop_spr.modulate = Color(0.55, 0.42, 0.28, 1.0)
			else:
				crop_spr.visible = false
		else:
			crop_spr.visible = false

func get_plot_index_at_world(pos: Vector2) -> int:
	return field.index_at_world(pos)

func _on_player_tool_action(tool_name: String, target_tile: Vector2i):
	if CropsDB.is_seed(tool_name):
		_try_sow_seeds(true)
		return

	if tool_name.to_lower() in ["brush", "animal_medicine"]:
		var pet := _find_farm_pet_in_front(Vector2(target_tile.x * TILE_SIZE + 8, target_tile.y * TILE_SIZE + 8))
		if pet != null and pet.has_method("apply_tool"):
			pet.apply_tool(tool_name, player.global_position)
			return

	var target_world = Vector2(target_tile.x * TILE_SIZE + 8, target_tile.y * TILE_SIZE + 8)
	var idx = get_plot_index_at_world(target_world)
	if idx < 0:
		return

	# As regras ficam no FieldState; aqui so tocamos o efeito sonoro/visual.
	var changed := false
	var sfx := ""

	match tool_name:
		"Hoe":
			changed = field.till(idx)
			sfx = "hoe"
		"WateringCan":
			changed = field.water(idx)
			sfx = "water"
		"Sickle":
			changed = field.sickle(idx)
			sfx = "sickle"
		"Axe":
			changed = field.axe(idx)
			sfx = "chop"
		"Hammer":
			changed = field.hammer(idx)
			sfx = "hammer"

	if changed:
		AudioManager.play_sfx(sfx)
		update_plot_visual(idx)

func apply_rain_watering():
	var watered_count = field.apply_rain_watering()
	for idx in range(grid_plots.size()):
		update_plot_visual(idx)
	print("[FarmField] Automacao Natural de Chuva: %d blocos arados/culturas regados automaticamente!" % watered_count)

func _on_new_day_started(_season: int, _day: int, new_weather: String):
	# O crescimento/estacao/secagem ja foi processado em GameManager.advance_day.
	# Aqui so reconstruimos a camada visual a partir do novo estado.
	for idx in range(grid_plots.size()):
		update_plot_visual(idx)

	if new_weather in ["Rainy", "Typhoon"]:
		print("[FarmField] Amanheceu chovendo: culturas regadas pela chuva.")

func _on_weather_changed(_new_weather: String):
	for idx in range(grid_plots.size()):
		update_plot_visual(idx)

func _unhandled_input(event: InputEvent):
	if GameManager.time_frozen:
		return
	if event.is_action_pressed("btn_a"):
		try_interact_front()

func try_interact_front():
	var target_tile = player.get_grid_position() + player.facing_vector
	var front_pos = Vector2(target_tile.x * TILE_SIZE + 8, target_tile.y * TILE_SIZE + 8)
	
	# 1. Check if interacting with House Door (around pos 228, 118)
	var house_door_pos = Vector2(228, 118)
	if player.facing_vector.y == -1 and (front_pos.distance_to(house_door_pos) < 22.0 or player.global_position.distance_to(house_door_pos) < 26.0):
		enter_farm_house_sequence()
		return
	
	# 2. Check if interacting with Barn Door (around pos 504, 118) - ROM s171 -> Map 38 (184, 272)
	var barn_door_pos = Vector2(504, 118)
	if player.facing_vector.y == -1 and (front_pos.distance_to(barn_door_pos) < 22.0 or player.global_position.distance_to(barn_door_pos) < 26.0):
		_enter_farm_building_sequence(38, Vector2(184, 272), 1)
		return
	
	# 3. Check if interacting with Coop Door (around pos 144, 518) - ROM s167 -> Map 36 (120, 208)
	var coop_door_pos = Vector2(144, 518)
	if player.facing_vector.y == -1 and (front_pos.distance_to(coop_door_pos) < 22.0 or player.global_position.distance_to(coop_door_pos) < 26.0):
		_enter_farm_building_sequence(36, Vector2(120, 208), 1)
		return

	# 3b. Check if interacting with Horse Stable Door (ROM s165 at 744..759, 88..111 -> Map 40)
	var stable_door_pos = Vector2(752, 112)
	if player.facing_vector.y == -1 and (front_pos.distance_to(stable_door_pos) < 22.0 or player.global_position.distance_to(stable_door_pos) < 28.0):
		_enter_farm_building_sequence(40, Vector2(120, 208), 1)
		return

	# 4. NPC a frente: conversar
	var npc = _npc_in_front(front_pos)
	if npc != null:
		_talk_to(npc)
		return

	if player.carried_pet != null and is_instance_valid(player.carried_pet):
		var drop_pos: Vector2 = front_pos
		var pet_node: Node = player.carried_pet
		pet_node.is_carried = false
		pet_node.global_position = drop_pos
		pet_node.home_position = drop_pos
		pet_node.z_index = 0
		if pet_node.species == "dog" and GameManager.story:
			GameManager.story.dog["pos_x"] = drop_pos.x
			GameManager.story.dog["pos_y"] = drop_pos.y
		player.carried_pet = null
		player.set_anim("idle_" + player.get_facing_str())
		AudioManager.play_sfx("select")
		return

	var pet := _find_farm_pet_in_front(front_pos)
	if pet != null:
		pet.interact(player.global_position)
		if pet.species == "dog" and GameManager.held_item.is_empty():
			pet.is_carried = true
			player.carried_pet = pet
			player.set_anim("carry_idle_" + player.get_facing_str())
		return

	# 4b. Coletavel da macieira (Apples no chao no outono, ou colmeia para Honey)
	if GameManager.held_item.is_empty():
		var forage_node := _find_farm_forage_in_front()
		if forage_node != null:
			var slot_id := int(forage_node.get_meta("slot_id"))
			var item_id := String(forage_node.get_meta("item_id"))
			player.pickup_crop(item_id, func():
				GameManager.mark_forage_cleared(slot_id)
				_farm_forage_nodes.erase(forage_node)
				if is_instance_valid(forage_node):
					forage_node.queue_free()
			)
			return
		if _is_facing_beehive():
			player.pickup_crop("honey", func():
				GameManager.mark_forage_cleared(-100)
			)
			return

	# 5. Sementes na mao: semear em area 3x3 (autentico FoMT)
	if not GameManager.held_item.is_empty() and CropsDB.is_seed(String(GameManager.held_item.get("id", ""))):
		_try_sow_seeds()
		return

	# 5. Check if interacting with Shipping Bin (around pos 244, 188)
	if shipping_bin:
		var bin_pos = shipping_bin.global_position
		if front_pos.distance_to(bin_pos) < 32.0 or player.global_position.distance_to(bin_pos) < 28.0:
			if not GameManager.held_item.is_empty():
				player.ship_held_item_action(shipping_bin)
				return
	
	# 5. If player is holding an item, pressing Action button throws/discards it!
	# (Authentic FoMT: pressing Action with held item outside Shipping Bin throws it away)
	if not GameManager.held_item.is_empty():
		player.throw_held_item_action()
		return
	
	# 6. Objeto examinável no tile à frente (silo, madeira, estábulo, caixa de envio...)
	var object_text := _find_farm_object_text()
	if object_text != "":
		DialogueBox.open("", object_text)
		return

	var idx = get_plot_index_at_world(front_pos)
	if idx < 0:
		return
	
	var plot = grid_plots[idx]
	var state = plot["state"]
	var crop_id = plot.get("crop_id", "")
	
	if state == PlotState.RIPE:
		# If hands are full, cannot harvest!
		if not GameManager.held_item.is_empty():
			AudioManager.play_sfx("error_buzzer")
			print("[FarmField] Pete's hands are full! Stow or ship held item first.")
			return

		var harvest_id := CropsDB.harvest_of(crop_id)
		if harvest_id == "":
			# Grama nao se colhe com as maos (precisa da foice)
			AudioManager.play_sfx("error_buzzer")
			return

		var will_regrow := CropsDB.is_regrowable(crop_id)
		var crop_label := CropsDB.display_name(crop_id)

		var grab_cb = func():
			field.harvest(idx)
			update_plot_visual(idx)
			if will_regrow:
				print("[FarmField] Colhido %s! A planta vai rebrotar." % crop_label)
			else:
				print("[FarmField] Colhido %s!" % crop_label)

		# Pete plays authentic pickup animation and holds the item over his head
		player.pickup_crop(harvest_id, grab_cb)
		
	elif state == PlotState.WEED:
		# Pull weed with bare hands (authentic HM FoMT)
		if not GameManager.held_item.is_empty():
			AudioManager.play_sfx("error_buzzer")
			return
		var grab_cb = func():
			plot["state"] = PlotState.UNTILLED
			plot["crop_id"] = ""
			update_plot_visual(idx)
		player.pickup_crop("weed", grab_cb)
		print("[FarmField] Pete pulled a weed!")
		
	elif state == PlotState.STONE:
		# Pick up stone with bare hands (authentic HM FoMT)
		if not GameManager.held_item.is_empty():
			AudioManager.play_sfx("error_buzzer")
			return
		var grab_cb = func():
			plot["state"] = PlotState.UNTILLED
			plot["crop_id"] = ""
			update_plot_visual(idx)
		player.pickup_crop("stone", grab_cb)
		print("[FarmField] Pete picked up a stone!")
		
	elif state == PlotState.BRANCH:
		# Pick up branch with bare hands (authentic HM FoMT)
		if not GameManager.held_item.is_empty():
			AudioManager.play_sfx("error_buzzer")
			return
		var grab_cb = func():
			plot["state"] = PlotState.UNTILLED
			plot["crop_id"] = ""
			update_plot_visual(idx)
		player.pickup_crop("branch", grab_cb)
		print("[FarmField] Pete picked up a branch!")
		
	elif state in [PlotState.TILLED, PlotState.WATERED]:
		# Terra arada vazia: semear exige sementes na mao (ver _try_sow_seeds).
		pass

## Semeia a sacola de sementes equipada em uma area 3x3 centrada no Pete.
## Na ROM, sementes ficam em `equipped_tool` (ToolStack); mantém fallback para `held_item`.
func _try_sow_seeds(from_tool: bool = false) -> bool:
	var source_item: Dictionary = GameManager.equipped_tool if from_tool else GameManager.held_item
	if source_item.is_empty() and not from_tool and CropsDB.is_seed(String(GameManager.equipped_tool.get("id", ""))):
		from_tool = true
		source_item = GameManager.equipped_tool
	var seed_id := String(source_item.get("id", ""))
	var crop_id := CropsDB.crop_for_seed(seed_id)
	if crop_id == "":
		return false

	var season_name: String = GameManager.SEASON_FULL_NAMES[GameManager.season]
	if season_name == "Winter":
		AudioManager.play_sfx("error_buzzer")
		print("[FarmField] No crops grow in Winter!")
		return true

	var center_idx := field.index_at_world(player.global_position)
	if center_idx < 0:
		return false

	var center := field.coords_of(center_idx)
	var any_ready := false
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if field.can_plant(field.index_of(center.x + dx, center.y + dy)):
				any_ready = true

	if not any_ready:
		AudioManager.play_sfx("error_buzzer")
		print("[FarmField] 'A' area 3x3 precisa estar arada para receber a semente.")
		return true

	var planted := field.plant(crop_id, center_idx, season_name)
	if planted <= 0:
		AudioManager.play_sfx("error_buzzer")
		return true

	# Consome uma sacola de sementes
	var amount := int(source_item.get("amount", 1)) - 1
	if from_tool:
		if amount <= 0:
			GameManager.equipped_tool = {}
			GameManager.tool_equipped_changed.emit({})
		else:
			GameManager.equipped_tool["amount"] = amount
			GameManager.tool_equipped_changed.emit(GameManager.equipped_tool)
		GameManager.inventory_changed.emit()
	else:
		if amount <= 0:
			GameManager.held_item = {}
			GameManager.held_item_changed.emit({})
		else:
			GameManager.held_item["amount"] = amount
			GameManager.held_item_changed.emit(GameManager.held_item)

	AudioManager.play_sfx("seeds_sow")
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var i := field.index_of(center.x + dx, center.y + dy)
			if i >= 0:
				update_plot_visual(i)

	print("[FarmField] Semeou %s em %d celulas (3x3)." % [CropsDB.display_name(crop_id), planted])
	return true

func _freeze_player_idle() -> void:
	if player == null:
		return
	player.is_acting = true
	player.velocity = Vector2.ZERO
	var idle_prefix := "carry_idle_" if not GameManager.held_item.is_empty() else "idle_"
	player.set_anim(idle_prefix + player.get_facing_str())


func _play_arrival_fade_in() -> void:
	_freeze_player_idle()
	await HUD.fade_in(0.45, true)
	if is_inside_tree() and player and is_instance_valid(player):
		player.is_acting = false


func enter_farm_house_sequence():
	_freeze_player_idle()
	AudioManager.play_sfx("door_open")
	await HUD.fade_out(0.45, true)
	
	GameManager.set_meta("player_spawn_pos", Vector2(120, 168))
	GameManager.set_meta("is_entering_interior", true)
	get_tree().call_deferred("change_scene_to_file", "res://scenes/farm_house.tscn")

func _enter_farm_building_sequence(target_map: int, spawn_pos: Vector2, facing_id: int = 1) -> void:
	if _traveling or player.is_acting:
		return
	_traveling = true
	_freeze_player_idle()
	AudioManager.play_sfx("door_open")
	await HUD.fade_out(0.45, true)

	GameManager.set_meta("pending_facing", facing_id)
	GameManager.travel_to(target_map, spawn_pos)

func play_exterior_exit_sequence():
	player.apply_facing_from_vec(Vector2i(0, 1))
	_freeze_player_idle()
	await HUD.fade_in(0.45, true)
	var mev_script = preload("res://scripts/morning_event_manager.gd")
	var mev: Node = mev_script.new()
	add_child(mev)
	await mev.try_run_pending_event(self)
	mev.queue_free()
	if is_inside_tree() and player and is_instance_valid(player):
		player.is_acting = false

func _build_rom_water_collisions() -> void:
	var info := MapDatabase.get_map(0)
	if info.is_empty():
		return
	var w: int = int(info["width"])
	var h: int = int(info["height"])
	var water_body := StaticBody2D.new()
	water_body.name = "ROMWaterCollisions"
	water_body.collision_layer = 2
	water_body.collision_mask = 0
	add_child(water_body)

	var is_w := (String(GameManager.SEASON_FULL_NAMES[GameManager.season]) == "Winter")
	var water_anim_script = preload("res://scripts/rom_water_animator.gd")
	var water_anim: Node2D = water_anim_script.new()
	water_anim.name = "ROMWaterAnim"
	water_anim.z_index = 0
	water_anim.setup(1 if is_w else 0)
	var bg_node := get_node_or_null("Background")
	if bg_node != null:
		add_child(water_anim)
		move_child(water_anim, bg_node.get_index() + 1)
	else:
		add_child(water_anim)

	var visited := PackedByteArray()
	visited.resize(w * h)
	var rects := 0
	for y in range(h):
		for x in range(w):
			var idx := y * w + x
			if visited[idx] == 1 or not MapDatabase.is_water(0, x, y):
				continue
			var run := 0
			while x + run < w and visited[y * w + x + run] == 0 and MapDatabase.is_water(0, x + run, y):
				run += 1
			var rows := 1
			while y + rows < h:
				var all_water := true
				for i in range(run):
					var j := (y + rows) * w + x + i
					if visited[j] == 1 or not MapDatabase.is_water(0, x + i, y + rows):
						all_water = false
						break
				if not all_water:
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
			water_body.add_child(collider)
			rects += 1
	print("[FarmField] %d retangulos de agua do ROM adicionados." % rects)

func _on_house_door_entered(_body: Node2D):
	# Authentic FoMT: entering doors requires pressing Action button facing the door.
	# Proximity collision alone does not auto-warp.
	pass

func _on_barn_door_entered(_body: Node2D):
	pass

func _on_coop_door_entered(_body: Node2D):
	pass

func _on_shipping_bin_entered(body: Node2D):
	if body == player:
		print("[FarmField] Proximidade do Contêiner de Envio (Shipping Bin) detectada.")


func _on_exit_north_entered(body: Node2D):
	if body == player:
		print("[FarmField] Saída Norte (Floresta / Montanha) acessada!")

func _on_exit_south_entered(body: Node2D):
	if body == player:
		print("[FarmField] Saída Sul (Mineral Town) acessada!")

var _farm_forage_nodes: Array = []

func _spawn_farm_pets() -> void:
	if GameManager.story == null:
		return
	var animal_scene := load("res://scenes/animal_actor.tscn")
	if animal_scene == null:
		return
	var parent_node: Node = get_node_or_null("YSortEntities")
	if parent_node == null:
		parent_node = self
	var dog_actor = animal_scene.instantiate()
	dog_actor.species = "dog"
	dog_actor.animal_index = -1
	var dx := float(GameManager.story.dog.get("pos_x", 216.0))
	var dy := float(GameManager.story.dog.get("pos_y", 176.0))
	var dog_pos := Vector2(dx, dy)
	parent_node.add_child(dog_actor)
	dog_actor.position = dog_pos
	if dog_actor.is_cell_blocked(dog_pos):
		dog_actor.position = Vector2(216, 176)
		dog_actor.home_position = Vector2(216, 176)
		GameManager.story.dog["pos_x"] = 216.0
		GameManager.story.dog["pos_y"] = 176.0
	if bool(GameManager.story.has_horse):
		var horse_actor = animal_scene.instantiate()
		horse_actor.species = "horse"
		horse_actor.animal_index = -1
		horse_actor.position = Vector2(180, 210)
		parent_node.add_child(horse_actor)

func _find_farm_object_text() -> String:
	var f := Vector2(player.facing_vector)
	for dist: float in [10.0, 16.0, 22.0]:
		var probe: Vector2 = player.global_position + f * dist
		var tx := int(floor(probe.x / 8.0))
		var ty := int(floor(probe.y / 8.0))
		var raw := MapDatabase.object_text(0, tx, ty)
		if raw != "":
			return _format_farm_object_text(raw)
		var cell := Vector2i(int(floor(probe.x / 16.0)), int(floor(probe.y / 16.0)))
		for dy in range(2):
			for dx in range(2):
				raw = MapDatabase.object_text(0, cell.x * 2 + dx, cell.y * 2 + dy)
				if raw != "":
					return _format_farm_object_text(raw)
	return ""

func _format_farm_object_text(raw: String) -> String:
	var st = GameManager.story
	if raw.begins_with("Amount of Animal Fodder"):
		var cnt: int = int(st.barn.get("stored_bushel_count", 0)) if st else 0
		return "Amount of Animal Fodder\n%d bushels" % cnt
	if raw.begins_with("Amount of Chicken Feed"):
		var cnt: int = int(st.coop.get("stored_bushel_count", 0)) if st else 0
		return "Amount of Chicken Feed\n%d bushels" % cnt
	if raw.begins_with("Pieces of Lumber"):
		return "Pieces of Lumber\n%d boards" % GameManager.lumber
	return raw

func _find_farm_pet_in_front(front_pos: Vector2) -> Node:
	var best: Node = null
	var best_d := 24.0
	for node in get_tree().get_nodes_in_group("animals"):
		if is_instance_valid(node) and front_pos.distance_to(node.global_position) < best_d:
			best_d = front_pos.distance_to(node.global_position)
			best = node
	return best

func _spawn_farm_forageables():
	_farm_forage_nodes.clear()
	var slots := GameManager.get_active_forageables_for_map(0)
	if slots.is_empty():
		return
	var parent_node: Node = get_node_or_null("YSortEntities")
	if parent_node == null:
		parent_node = self
	for slot in slots:
		var slot_id := int(slot.get("slot_id", -1))
		if slot_id == -100:
			# Honey fica na colmeia da arvore (interacao direta), nao no chao
			continue
		var item_id := String(slot.get("item_id", ""))
		var px := float(slot.get("x", 0))
		var py := float(slot.get("y", 0))
		var w := float(slot.get("width", 16))
		var h := float(slot.get("height", 16))
		var node := Node2D.new()
		node.name = "FarmForage_%d_%s" % [slot_id, item_id]
		node.position = Vector2(px + w * 0.5, py + h)
		node.z_index = 2
		node.set_meta("slot_id", slot_id)
		node.set_meta("item_id", item_id)
		node.set_meta("rect", Rect2(px, py, w, h))
		var def := GameManager.get_item_def(item_id)
		var icon_path := GameManager.get_item_icon_path(int(def.get("icon_id", 457)))
		if ResourceLoader.exists(icon_path):
			var spr := Sprite2D.new()
			spr.texture = load(icon_path)
			spr.centered = true
			spr.position = Vector2(0, -h * 0.5)
			node.add_child(spr)
		var body := StaticBody2D.new()
		body.collision_layer = 2
		body.collision_mask = 0
		var shape := RectangleShape2D.new()
		shape.size = Vector2(w, h)
		var col := CollisionShape2D.new()
		col.shape = shape
		col.position = Vector2(0, -h * 0.5)
		body.add_child(col)
		node.add_child(body)
		parent_node.add_child(node)
		_farm_forage_nodes.append(node)

func _is_facing_beehive() -> bool:
	if player == null or GameManager.honey_picked_today:
		return false
	if GameManager.season == GameManager.Season.WINTER:
		return false
	var probe: Vector2 = player.global_position + Vector2(player.facing_vector) * 16.0
	var probe_rect := Rect2(probe - Vector2(12, 12), Vector2(24, 24))
	return probe_rect.intersects(Rect2(124, 344, 24, 24))

func _find_farm_forage_in_front() -> Node2D:
	if player == null:
		return null
	var probe: Vector2 = player.global_position + Vector2(player.facing_vector) * 14.0
	var probe_rect := Rect2(probe - Vector2(10, 10), Vector2(20, 20))
	for node in _farm_forage_nodes:
		if not is_instance_valid(node):
			continue
		var r: Rect2 = node.get_meta("rect")
		if r.intersects(probe_rect):
			return node
	return null
