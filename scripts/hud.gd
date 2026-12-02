extends CanvasLayer

# HUD - Harvest Moon: Friends of Mineral Town (1:1 GBA Interface)

@onready var clock_container: Control = $ClockContainer
@onready var clock_bg: TextureRect = $ClockContainer/ClockBG
@onready var season_label: Label = $ClockContainer.get_node_or_null("SeasonLabel")
@onready var date_label: Label = $ClockContainer/DateLabel
@onready var time_label: Label = $ClockContainer/TimeLabel
@onready var weather_icon: TextureRect = $ClockContainer.get_node_or_null("WeatherIcon")
@onready var tool_icon: TextureRect = $ClockContainer.get_node_or_null("ToolIcon")
@onready var tool_frame: TextureRect = $ClockContainer.get_node_or_null("ToolFrame")
@onready var fade_overlay: ColorRect = $FadeOverlay
@onready var gold_label: Label = $StatusBox/GoldLabel
@onready var stamina_box: Control = $StatusBox/StaminaBox
@onready var stamina_fill: ColorRect = $StatusBox/StaminaBox/StaminaFill
@onready var fatigue_fill: ColorRect = $StatusBox/StaminaBox/FatigueFill

const STAMINA_BAR_WIDTH: float = 46.0
const STAMINA_HOLD_TIME: float = 3.0

var _stamina_hold_timer: float = 0.0
var _gold_flash_tween: Tween

var _fade_tween: Tween
var _fade_shader_mat: ShaderMaterial = null
var _fade_progress: float = 0.0
var _fade_mosaic: bool = true

const MOSAIC_FADE_SHADER := preload("res://shaders/mosaic_fade.gdshader")

var inventory_menu_scene = preload("res://scenes/inventory_menu.tscn")
var inventory_menu: Control

func _ready():
	GameManager.time_tick.connect(_on_time_tick)
	GameManager.weather_changed.connect(_on_weather_changed)
	GameManager.tool_equipped_changed.connect(func(_tool): update_tool_display())
	GameManager.inventory_changed.connect(update_tool_display)
	GameManager.gold_changed.connect(_on_gold_changed)
	GameManager.stamina_changed.connect(_on_stamina_changed)
	
	update_time_display(
		GameManager.SEASON_NAMES[GameManager.season],
		GameManager.day,
		GameManager.WEEKDAY_NAMES[GameManager.weekday],
		GameManager.hour,
		GameManager.minute
	)
	_on_weather_changed(GameManager.weather)
	update_tool_display()
	
	# Instantiate Inventory Menu cleanly
	var existing = get_node_or_null("InventoryMenu")
	if existing:
		existing.name = "OldInventoryMenu"
		existing.queue_free()
	
	inventory_menu = inventory_menu_scene.instantiate()
	inventory_menu.name = "InventoryMenu"
	add_child(inventory_menu)
	inventory_menu.visible = false
	inventory_menu.menu_closed.connect(_on_inventory_closed)

	update_gold_display(GameManager.gold)
	update_stamina_display(GameManager.stamina, GameManager.fatigue)
	_setup_fade_overlay()

func _unhandled_input(event: InputEvent):
	var report = get_node_or_null("/root/DayReport")
	if report and report.is_open():
		return
	var pause = get_node_or_null("/root/PauseMenu")
	if pause and pause.is_open:
		return
	var dialogue = get_node_or_null("/root/DialogueBox")
	if dialogue and dialogue.is_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_I, KEY_TAB]:
			toggle_inventory()
			get_viewport().set_input_as_handled()

func toggle_inventory():
	if not is_instance_valid(inventory_menu):
		return
	var weather_node = get_node_or_null("/root/WeatherEffects")
	if inventory_menu.visible:
		inventory_menu.close_menu()
		clock_container.visible = GameManager.show_clock
		if weather_node:
			weather_node.visible = true
	else:
		clock_container.visible = false
		if weather_node:
			weather_node.visible = false
		inventory_menu.open_menu()

func _on_inventory_closed():
	clock_container.visible = GameManager.show_clock
	var weather_node = get_node_or_null("/root/WeatherEffects")
	if weather_node:
		weather_node.visible = true

func _on_time_tick(season: String, day: int, weekday: String, hour: int, minute: int):
	update_time_display(season, day, weekday, hour, minute)

func update_time_display(season: String, day: int, weekday: String, hour: int, minute: int):
	if clock_container and (not is_instance_valid(inventory_menu) or not inventory_menu.visible):
		clock_container.visible = GameManager.show_clock
	# Dynamic seasonal HUD clock texture from authentic ROM
	if clock_bg:
		var season_map = {
			"SP": "spring",
			"SU": "summer",
			"FA": "autumn",
			"WI": "winter"
		}
		var s_name = season_map.get(season, "spring")
		var bg_path = "res://assets/ui/hud/hud_clock_%s.png" % s_name
		if ResourceLoader.exists(bg_path):
			clock_bg.texture = load(bg_path)
	
	# Seasonal font color for season label (authentic GBA: only season code is colored)
	var season_colors = {
		"SP": Color(0.18, 0.48, 0.18, 1.0), # Spring green
		"SU": Color(0.85, 0.18, 0.65, 1.0), # Summer magenta/pink
		"FA": Color(0.80, 0.35, 0.10, 1.0), # Autumn orange/red
		"WI": Color(0.15, 0.35, 0.75, 1.0)  # Winter blue
	}
	if season_label:
		if season_colors.has(season):
			season_label.add_theme_color_override("font_color", season_colors[season])
		season_label.text = season
	elif date_label and season_colors.has(season):
		date_label.add_theme_color_override("font_color", season_colors[season])
	
	if date_label:
		if season_label:
			date_label.text = "%2d %s" % [day, weekday]
		else:
			date_label.text = "%s  %2d %s" % [season, day, weekday]
	
	if time_label:
		var period = "AM" if hour < 12 else "PM"
		var display_hour = hour % 12
		if display_hour == 0:
			display_hour = 12
		time_label.text = "%s %2d %02d" % [period, display_hour, minute]

func update_tool_display():
	if not tool_icon:
		return
	var tool_data = GameManager.equipped_tool
	if tool_data.is_empty():
		tool_icon.visible = false
		tool_icon.texture = null
	else:
		var icon_id = tool_data.get("icon_id", 0)
		var icon_path = GameManager.get_item_icon_path(icon_id)
		if ResourceLoader.exists(icon_path):
			tool_icon.texture = load(icon_path)
			tool_icon.visible = true
		else:
			tool_icon.visible = false

# --- Ouro e stamina ----------------------------------------------------------

func update_gold_display(value: int) -> void:
	if gold_label:
		gold_label.text = "%dG" % value

func _on_gold_changed(new_gold: int) -> void:
	update_gold_display(new_gold)
	# Pulso rápido para o jogador perceber que o dinheiro entrou
	if gold_label:
		if _gold_flash_tween and _gold_flash_tween.is_valid():
			_gold_flash_tween.kill()
		gold_label.modulate = Color(1.6, 1.45, 0.75, 1.0)
		_gold_flash_tween = create_tween()
		_gold_flash_tween.tween_property(gold_label, "modulate", Color(1, 1, 1, 1), 0.7)

func update_stamina_display(value: int, fatigue_value: int) -> void:
	if not stamina_box:
		return

	var max_stamina: int = maxi(1, GameManager.max_stamina)
	var ratio: float = clampf(float(value) / float(max_stamina), 0.0, 1.0)
	var fatigue_ratio: float = clampf(float(fatigue_value) / 100.0, 0.0, 1.0)

	if stamina_fill:
		stamina_fill.size = Vector2(maxf(0.0, STAMINA_BAR_WIDTH * ratio), stamina_fill.size.y)
		# Verde -> amarelo -> vermelho conforme a energia cai
		if ratio > 0.5:
			stamina_fill.color = Color(0.33, 0.78, 0.30, 1.0)
		elif ratio > 0.25:
			stamina_fill.color = Color(0.92, 0.78, 0.22, 1.0)
		else:
			stamina_fill.color = Color(0.88, 0.30, 0.22, 1.0)

	if fatigue_fill:
		fatigue_fill.size = Vector2(maxf(0.0, STAMINA_BAR_WIDTH * fatigue_ratio), fatigue_fill.size.y)

	_stamina_hold_timer = STAMINA_HOLD_TIME
	stamina_box.modulate.a = 1.0

func _on_stamina_changed(new_stamina: int, new_fatigue: int) -> void:
	update_stamina_display(new_stamina, new_fatigue)

func _process(delta: float) -> void:
	if not stamina_box:
		return

	# A barra fica visível só enquanto o Pete não está inteiro (ou há fadiga)
	var needs_bar := GameManager.stamina < GameManager.max_stamina or GameManager.fatigue > 0
	if needs_bar:
		_stamina_hold_timer = STAMINA_HOLD_TIME
		stamina_box.modulate.a = 1.0
		return

	if _stamina_hold_timer > 0.0:
		_stamina_hold_timer -= delta
	elif stamina_box.modulate.a > 0.0:
		stamina_box.modulate.a = maxf(0.0, stamina_box.modulate.a - delta * 1.5)

func _on_weather_changed(new_weather: String):
	if weather_icon:
		var w = new_weather.to_lower()
		var weather_file_map = {
			"sunny": "weather_sunny.png",
			"sun": "weather_sunny.png",
			"rainy": "weather_rainy.png",
			"rain": "weather_rainy.png",
			"typhoon": "weather_typhoon.png",
			"storm": "weather_typhoon.png",
			"snowy": "weather_snowy.png",
			"snow": "weather_snowy.png",
			"blizzard": "weather_blizzard.png"
		}
		var fname = weather_file_map.get(w, "weather_sunny.png")
		var tex_path = "res://assets/ui/hud/weather/%s" % fname
		if ResourceLoader.exists(tex_path):
			weather_icon.texture = load(tex_path)

func _setup_fade_overlay() -> void:
	if not fade_overlay:
		return
	_fade_shader_mat = ShaderMaterial.new()
	_fade_shader_mat.shader = MOSAIC_FADE_SHADER
	fade_overlay.material = _fade_shader_mat
	fade_overlay.color = Color(0, 0, 0, 1)
	fade_overlay.visible = false
	_apply_fade_progress(0.0)


func _apply_fade_progress(p: float) -> void:
	_fade_progress = clampf(p, 0.0, 1.0)
	if _fade_shader_mat:
		# Formula GBA (hardware.s 0x080093AC): mosaic block 1..16 px e brightness fade 0..1
		var block := 1.0 + _fade_progress * 15.0 if _fade_mosaic else 1.0
		_fade_shader_mat.set_shader_parameter("mosaic_block", block)
		_fade_shader_mat.set_shader_parameter("fade_amount", _fade_progress)
	elif fade_overlay:
		fade_overlay.color.a = _fade_progress


func fade_out(duration: float = 0.45, use_mosaic: bool = true) -> void:
	if fade_overlay:
		if _fade_tween:
			_fade_tween.kill()
		_fade_mosaic = use_mosaic
		fade_overlay.visible = true
		_apply_fade_progress(0.0)
		_fade_tween = create_tween()
		_fade_tween.tween_method(_apply_fade_progress, 0.0, 1.0, maxf(0.01, duration))
		await _fade_tween.finished


func fade_in(duration: float = 0.45, use_mosaic: bool = true) -> void:
	if fade_overlay:
		if _fade_tween:
			_fade_tween.kill()
		_fade_mosaic = use_mosaic
		fade_overlay.visible = true
		_apply_fade_progress(1.0)
		_fade_tween = create_tween()
		_fade_tween.tween_method(_apply_fade_progress, 1.0, 0.0, maxf(0.01, duration))
		await _fade_tween.finished
		fade_overlay.visible = false
