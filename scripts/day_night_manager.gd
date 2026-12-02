extends Node

# ==============================================================================
# DayNightManager — Harvest Moon: Friends of Mineral Town (1:1 Native Architecture)
# ==============================================================================
# Implements authentic time-of-day lighting and atmosphere derived directly from
# FoMT GBA ROM decompilation (ROM offsets 0x105708, 0x105748, 0x105848, 0x1058C4,
# and midnight blue constant 0x6A32 / BGR555).
# ==============================================================================

signal period_changed(period_name: String)
signal ambient_color_changed(color: Color)
signal window_light_changed(intensity: float)

enum TimePeriod {
	NIGHT_DEEP,     # 00:00 - 03:00 (Madrugada profunda, escuridão constante)
	DAWN,           # 03:00 - 05:50 (Aurora / clareamento gradual)
	SUNRISE,        # 05:50 - 06:30 (Nascer do sol / alvorecer dourado suave)
	MORNING,        # 06:30 - 10:00 (Manhã clareando até o sol pleno)
	DAY,            # 10:00 - 16:30 (Dia pleno / meio-dia, luz solar pura)
	GOLDEN_HOUR,    # 16:30 - 18:00 (Fim de tarde / hora dourada)
	SUNSET,         # 18:00 - 19:30 (Pôr do sol autêntico / entardecer alaranjado)
	DUSK,           # 19:30 - 20:00 (Crepúsculo / transição para o azul noturno)
	NIGHT           # 20:00 - 23:59 (Noite plena / tom azul-marinho GBA 0x6A32)
}

const PERIOD_NAMES = {
	TimePeriod.NIGHT_DEEP: "Deep Night",
	TimePeriod.DAWN: "Dawn",
	TimePeriod.SUNRISE: "Sunrise",
	TimePeriod.MORNING: "Morning",
	TimePeriod.DAY: "Day",
	TimePeriod.GOLDEN_HOUR: "Golden Hour",
	TimePeriod.SUNSET: "Sunset",
	TimePeriod.DUSK: "Dusk",
	TimePeriod.NIGHT: "Night"
}

# Authentic FoMT GBA color keyframes:
# 0x6A32 in GBA BGR555 is (18, 17, 26) -> Deep midnight blue of Mineral Town
const COLOR_NIGHT_DEEP = Color(0.40, 0.42, 0.70, 1.0)
const COLOR_NIGHT = Color(0.45, 0.48, 0.75, 1.0)
const COLOR_DUSK = Color(0.68, 0.55, 0.68, 1.0)
const COLOR_SUNSET = Color(1.00, 0.72, 0.50, 1.0)
const COLOR_GOLDEN_HOUR = Color(1.00, 0.88, 0.72, 1.0)
const COLOR_DAY = Color(1.00, 1.00, 1.00, 1.0)
const COLOR_MORNING = Color(0.98, 0.96, 0.94, 1.0)
const COLOR_SUNRISE = Color(0.95, 0.92, 0.88, 1.0)
const COLOR_DAWN = Color(0.60, 0.58, 0.75, 1.0)

# Interior maps (is_interior == true in ROM): Cozy warm indoor lighting, never night-darkened
const COLOR_INTERIOR = Color(1.0, 1.0, 1.0, 1.0)

# 24-Hour Timeline Keyframes: [Hour (float), Color]
const TIMELINE_KEYFRAMES: Array = [
	[0.0,   COLOR_NIGHT_DEEP],
	[3.0,   COLOR_NIGHT_DEEP],
	[5.0,   COLOR_DAWN],
	[5.833, COLOR_SUNRISE],       # 05:50
	[6.5,   COLOR_MORNING],       # 06:30
	[10.0,  COLOR_DAY],           # 10:00
	[16.5,  COLOR_DAY],           # 16:30
	[17.5,  COLOR_GOLDEN_HOUR],   # 17:30
	[18.5,  COLOR_SUNSET],        # 18:30
	[19.5,  COLOR_DUSK],          # 19:30
	[20.0,  COLOR_NIGHT],         # 20:00 - Night falls completely
	[22.0,  COLOR_NIGHT_DEEP],    # 22:00
	[24.0,  COLOR_NIGHT_DEEP]     # Midnight wrap
]

# Set of interior map identifiers (matching is_interior flag in GBA ROM)
const INTERIOR_MAPS = [
	"farm house",
	"barn",
	"chicken coop",
	"supermarket",
	"clinic",
	"church",
	"inn",
	"mine",
	"lake mine",
	"spring mine",
	"blacksmith",
	"library",
	"mayor",
	"winery",
	"cellar",
	"yodel ranch",
	"poultry farm",
	"woodcutter",
	"gotz"
]

var active_modulate: CanvasModulate = null
var current_period: TimePeriod = TimePeriod.DAY
var current_color: Color = COLOR_DAY
var target_color: Color = COLOR_DAY
var is_interior: bool = false
var fast_forward: bool = false

# Transition smoothing speed (lerp rate per second)
const COLOR_LERP_SPEED: float = 4.0

func _get_game_manager() -> Node:
	return get_node_or_null("/root/GameManager")

func _get_audio_manager() -> Node:
	return get_node_or_null("/root/AudioManager")

func _ready():
	var gm = _get_game_manager()
	if gm:
		gm.time_tick.connect(_on_time_tick)
		gm.map_changed.connect(_on_map_changed)
		gm.weather_changed.connect(_on_weather_changed)
		gm.new_day_started.connect(_on_new_day_started)
	
	# Detect active scene and initialize
	get_tree().scene_changed.connect(_on_scene_changed)
	call_deferred("_setup_current_scene")
	print("[DayNightManager] Initialized. Authentic 24h lighting curve ready.")

func get_active_world_scene() -> Node:
	if get_tree().current_scene and not get_tree().current_scene is CanvasLayer:
		return get_tree().current_scene
	for child in get_tree().root.get_children():
		if child is CanvasLayer or child.name in ["GameManager", "AudioManager", "DayNightManager", "HUD", "WeatherEffects"]:
			continue
		return child
	return null

func _setup_current_scene():
	var current_scene = get_active_world_scene()
	if current_scene:
		var sname = current_scene.name.to_lower()
		var scene_is_interior = false
		for interior_name in INTERIOR_MAPS:
			if interior_name in sname:
				scene_is_interior = true
				break
		# A cena generica de mapas informa o tipo pelo id do ROM
		is_interior = scene_is_interior or GameManager.current_map_is_interior
		_ensure_canvas_modulate(current_scene)
		update_lighting(true)

func _on_scene_changed(new_scene: Node = null):
	call_deferred("_setup_current_scene")

func _on_map_changed(map_name: String):
	var mname = map_name.to_lower()
	is_interior = GameManager.current_map_is_interior
	for interior_name in INTERIOR_MAPS:
		if interior_name in mname:
			is_interior = true
			break
	
	print("[DayNightManager] Map changed: %s (is_interior = %s)" % [map_name, str(is_interior)])
	_setup_current_scene()
	update_lighting(true)
	
	# Update music according to interior/outdoor and day/night state
	_update_ambient_music()

func _ensure_canvas_modulate(target_scene: Node = null):
	if target_scene == null or target_scene is CanvasLayer:
		target_scene = get_active_world_scene()
	if not target_scene or target_scene is CanvasLayer:
		return
	
	# Look for existing CanvasModulate
	var found = target_scene.find_child("DayNightModulate", true, false)
	if found and found is CanvasModulate:
		active_modulate = found
		return
	
	# Check if any CanvasModulate exists
	for child in target_scene.get_children():
		if child is CanvasModulate:
			active_modulate = child
			return
	
	# Create a dedicated CanvasModulate node in the scene
	active_modulate = CanvasModulate.new()
	active_modulate.name = "DayNightModulate"
	target_scene.add_child(active_modulate)
	print("[DayNightManager] Attached DayNightModulate to scene: ", target_scene.name)

func _process(delta: float):
	# Debug hotkeys for fast testing
	_handle_debug_inputs()
	
	var gm = _get_game_manager()
	# Fast-forward mode for rapid cycle testing
	if fast_forward and gm and not gm.time_frozen:
		gm.advance_time(10)
	
	# Smoothly interpolate active CanvasModulate color toward target
	if is_instance_valid(active_modulate):
		if current_color != target_color:
			current_color = current_color.lerp(target_color, delta * COLOR_LERP_SPEED)
			active_modulate.color = current_color
			ambient_color_changed.emit(current_color)

func _on_time_tick(season_str: String, day_val: int, weekday_str: String, hour_val: int, minute_val: int):
	update_lighting(false)

func _on_weather_changed(new_weather: String):
	update_lighting(false)
	_update_ambient_music()

func update_lighting(instant: bool = false):
	var gm = _get_game_manager()
	var h = gm.hour if gm else 6
	var m = gm.minute if gm else 0
	var new_period = get_time_period(h, m)
	
	if new_period != current_period:
		current_period = new_period
		var pname = PERIOD_NAMES.get(current_period, "Unknown")
		period_changed.emit(pname)
		print("[DayNightManager] Period changed to: %s (%02d:%02d)" % [pname, h, m])
		_update_ambient_music()
	
	if is_interior:
		target_color = COLOR_INTERIOR
	else:
		var base_color = calculate_ambient_color(h, m)
		var weather_mult = get_weather_color_multiplier()
		target_color = base_color * weather_mult
	
	if instant:
		current_color = target_color
		if is_instance_valid(active_modulate):
			active_modulate.color = current_color
		ambient_color_changed.emit(current_color)
	
	# Update building window illumination
	var win_intensity = get_window_light_intensity()
	window_light_changed.emit(win_intensity)
	if get_tree():
		get_tree().call_group("WindowLights", "set_intensity", win_intensity)

func get_window_light_intensity() -> float:
	var gm = _get_game_manager()
	if not gm:
		return 0.0
	var t = gm.hour + (gm.minute / 60.0)
	# 18:00 (Sunset) -> 18:30: smoothly turn lights on
	if t >= 18.0 and t < 18.5:
		return (t - 18.0) / 0.5
	# 18:30 -> 24:00 or 00:00 -> 05:30: full night illumination
	elif t >= 18.5 or t < 5.5:
		return 1.0
	# 05:30 -> 06:00 (Dawn/Sunrise): smoothly turn lights off
	elif t >= 5.5 and t < 6.0:
		return 1.0 - ((t - 5.5) / 0.5)
	# 06:00 -> 18:00: Daytime (lights off)
	else:
		return 0.0

func calculate_ambient_color(hour: int, minute: int) -> Color:
	var t = hour + (minute / 60.0)
	
	for i in range(TIMELINE_KEYFRAMES.size() - 1):
		var t0: float = TIMELINE_KEYFRAMES[i][0]
		var c0: Color = TIMELINE_KEYFRAMES[i][1]
		var t1: float = TIMELINE_KEYFRAMES[i + 1][0]
		var c1: Color = TIMELINE_KEYFRAMES[i + 1][1]
		
		if t >= t0 and t <= t1:
			var factor = (t - t0) / (t1 - t0)
			return c0.lerp(c1, factor)
	
	return COLOR_NIGHT_DEEP

func get_time_period(hour: int, minute: int) -> TimePeriod:
	var t = hour + (minute / 60.0)
	if t < 3.0:
		return TimePeriod.NIGHT_DEEP
	elif t < 5.833:
		return TimePeriod.DAWN
	elif t < 6.5:
		return TimePeriod.SUNRISE
	elif t < 10.0:
		return TimePeriod.MORNING
	elif t < 16.5:
		return TimePeriod.DAY
	elif t < 18.0:
		return TimePeriod.GOLDEN_HOUR
	elif t < 19.5:
		return TimePeriod.SUNSET
	elif t < 20.0:
		return TimePeriod.DUSK
	else:
		return TimePeriod.NIGHT

func get_weather_color_multiplier() -> Color:
	var gm = _get_game_manager()
	var w = gm.weather.to_lower() if gm else "sunny"
	match w:
		"rainy", "rain":
			return Color(0.65, 0.70, 0.82, 1.0)
		"storm", "stormy", "typhoon":
			return Color(0.44, 0.46, 0.55, 1.0)
		"snow", "snowy":
			return Color(0.85, 0.88, 0.95, 1.0)
		"blizzard":
			return Color(0.62, 0.65, 0.76, 1.0)
		_:
			return Color(1.0, 1.0, 1.0, 1.0)

func is_night_time() -> bool:
	var gm = _get_game_manager()
	var h = gm.hour if gm else 6
	return h >= 20 or h < 6

## Forca interior/exterior (usado pela cena generica de mapas).
func set_interior(value: bool) -> void:
	is_interior = value
	update_lighting(true)
	_update_ambient_music()

func _on_new_day_started(_s, _d, _w) -> void:
	_update_ambient_music()

# Grupos exatos da jump table 0x0801DA20 em func_0801D9BC (baserom.gba)
const ROM_BEACH_BGM_MAPS: Array[int] = [8, 9, 27, 28, 54]
const ROM_FARM_MOUNTAIN_BGM_MAPS: Array[int] = [
	0, 1, 12, 13, 14, 15, 16, 17,
	36, 37, 38, 39, 40, 41, 42, 43,
	53, 60, 61
]

func get_rom_bgm_key(map_id: int) -> String:
	var gm = _get_game_manager()
	if not gm:
		return "spring"

	# Prioridade 1 (0x0801D9CA): clima (chuva / tempestade)
	var w := String(gm.weather).to_lower()
	if w in ["rainy", "rain"]:
		return "rain"
	elif w in ["storm", "stormy", "typhoon"]:
		return "storm"

	# Prioridade 2 (0x0801DA20): grupo Praia toca dia e noite
	if ROM_BEACH_BGM_MAPS.has(map_id):
		return "beach"

	# Prioridade 3: noite (20:00..05:59) -> "night"
	if is_night_time():
		return "night"

	# Prioridade 4: Fazenda/Montanha -> estacao; Mineral Town/Interiores -> "mineral_town"
	if ROM_FARM_MOUNTAIN_BGM_MAPS.has(map_id):
		var current_season := String(gm.SEASON_NAMES[gm.season]).to_lower()
		match current_season:
			"su": return "summer"
			"fa": return "autumn"
			"wi": return "winter"
			_:    return "spring"

	return "mineral_town"

func _update_ambient_music():
	var gm = _get_game_manager()
	if gm and gm.in_cutscene:
		return
	var cur := get_tree().current_scene if get_tree() else null
	if cur != null and cur.name == "IntroCutscene":
		return
	var am = _get_audio_manager()
	if not am or not gm:
		return

	var target_bgm := get_rom_bgm_key(gm.current_map_id)
	if am.current_bgm_key != target_bgm:
		print("[DayNightManager] Switching BGM (map %d): %s -> %s" % [gm.current_map_id, am.current_bgm_key, target_bgm])
		am.play_bgm(target_bgm, true, 1.0)

func set_time(hour_val: int, minute_val: int):
	var gm = _get_game_manager()
	if not gm:
		return
	gm.hour = clampi(hour_val, 0, 23)
	gm.minute = clampi(minute_val, 0, 59)
	gm.time_accumulator = 0.0
	update_lighting(true)
	gm.time_tick.emit(
		gm.SEASON_NAMES[gm.season],
		gm.day,
		gm.WEEKDAY_NAMES[gm.weekday],
		gm.hour,
		gm.minute
	)
	print("[DayNightManager] Time manually set to %02d:%02d" % [gm.hour, gm.minute])

func _handle_debug_inputs():
	# F1: 06:00 (Morning)
	if Input.is_physical_key_pressed(KEY_F1):
		set_time(6, 0)
	# F2: 12:00 (Midday Sun)
	elif Input.is_physical_key_pressed(KEY_F2):
		set_time(12, 0)
	# F3: 18:30 (Peak Sunset)
	elif Input.is_physical_key_pressed(KEY_F3):
		set_time(18, 30)
	# F4: 20:30 (Deep Blue Night)
	elif Input.is_physical_key_pressed(KEY_F4):
		set_time(20, 30)
	# F5: 00:00 (Midnight)
	elif Input.is_physical_key_pressed(KEY_F5):
		set_time(0, 0)
	# F6: Toggle fast-forward time
	if Input.is_key_pressed(KEY_F6):
		if not has_meta("_f6_pressed"):
			set_meta("_f6_pressed", true)
			fast_forward = !fast_forward
			print("[DayNightManager] Fast-forward time: ", fast_forward)
	else:
		remove_meta("_f6_pressed")
