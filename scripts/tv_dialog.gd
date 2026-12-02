extends CanvasLayer

# TV Dialogue Controller - Harvest Moon: Friends of Mineral Town (1:1 ROM Extraction)
# Displays authentic animated broadcast television screens extracted directly from GBA ROM sprite table 0x71EF00.

signal closed()
signal frame_updated(texture: Texture2D)

@onready var container: Control = $DialogContainer
@onready var nine_patch: Control = $DialogContainer/NinePatchRect
@onready var header_box: Control = $DialogContainer.get_node_or_null("HeaderBox")
@onready var channel_header: Label = $DialogContainer.get_node_or_null("HeaderBox/ChannelHeader") if header_box else $DialogContainer.get_node_or_null("NinePatchRect/ChannelHeader")
@onready var message_label: Label = $DialogContainer/NinePatchRect/MessageLabel

enum TVState { OFF, CHANNEL_SELECT, BROADCAST, NOTICE }
var state: TVState = TVState.OFF

var current_channel: int = 0
var type_timer: float = 0.0
var full_text: String = ""
var displayed_chars: int = 0
var is_typing: bool = false

# Animation playback
var anim_frames: Array[Texture2D] = []
var anim_timer: float = 0.0
var anim_index: int = 0
var frame_duration: float = 0.20 # 12 GBA frames at 60fps = 0.20s

# Pre-cached texture frames
var frames_cache: Dictionary = {}

const MENU_TEXT = "Control Pad: change channels.\n▲: Weather forecast   ▼: Life on Farm\n◄: Variety programs   ►: News\nB Button: Turn off TV"

func _ready():
	visible = false
	container.visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_preload_frames()

func _load_texture(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var res = load(res_path)
		if res is Texture2D:
			return res
	
	var abs_path = ProjectSettings.globalize_path(res_path)
	var img = Image.new()
	var err = img.load(abs_path)
	if err == OK:
		return ImageTexture.create_from_image(img)
	return null

func _preload_frames():
	var anim_keys = {
		"sunny": ["res://assets/ui/tv/sunny_f%d.png", 8],
		"rain": ["res://assets/ui/tv/rain_f%d.png", 4],
		"snow": ["res://assets/ui/tv/snow_f%d.png", 4],
		"typhoon": ["res://assets/ui/tv/typhoon_f%d.png", 6],
		"blizzard": ["res://assets/ui/tv/blizzard_f%d.png", 8],
		"test_bars": ["res://assets/ui/tv/test_bars_f%d.png", 1],
		"news": ["res://assets/ui/tv/news_f%d.png", 5],
		"farm": ["res://assets/ui/tv/farm_f%d.png", 3],
		"mechabot": ["res://assets/ui/tv/mechabot_f%d.png", 3],
		"static": ["res://assets/ui/tv/static_f%d.png", 3]
	}
	
	for key in anim_keys:
		var arr: Array[Texture2D] = []
		var pattern: String = anim_keys[key][0]
		var count: int = anim_keys[key][1]
		for i in range(count):
			var p = pattern % i
			var tex = _load_texture(p)
			if tex:
				arr.append(tex)
		frames_cache[key] = arr
	print("[TVDialog] Preloaded frames. test_bars: %d, sunny: %d, rain: %d, typhoon: %d" % [
		frames_cache.get("test_bars", []).size(),
		frames_cache.get("sunny", []).size(),
		frames_cache.get("rain", []).size(),
		frames_cache.get("typhoon", []).size()
	])

func open_tv():
	state = TVState.CHANNEL_SELECT
	visible = true
	container.visible = true
	GameManager.time_frozen = true
	AudioManager.play_sfx("window_open")
	
	# Ocultar HUD durante o programa de TV (igual ao GBA)
	var hud = get_tree().root.get_node_or_null("HUD")
	if hud and hud.has_node("ClockContainer"):
		hud.get_node("ClockContainer").visible = false
	
	if header_box:
		header_box.visible = true
	if channel_header:
		channel_header.text = "TELEVISION"
	
	# Full-width text box with message starting from top of box
	message_label.position = Vector2(8, 6)
	message_label.size = Vector2(212, 56)
	
	set_animation("test_bars")
	show_text_instant(MENU_TEXT)

func close_tv():
	state = TVState.OFF
	visible = false
	container.visible = false
	if header_box:
		header_box.visible = false
	GameManager.time_frozen = false
	AudioManager.play_sfx("window_close")
	
	# Restaurar HUD ao desligar a TV
	var hud = get_tree().root.get_node_or_null("HUD")
	if hud and hud.has_node("ClockContainer"):
		hud.get_node("ClockContainer").visible = true
	
	closed.emit()

func show_notice(text: String):
	state = TVState.NOTICE
	visible = true
	container.visible = true
	GameManager.time_frozen = true
	
	if header_box:
		header_box.visible = false
	if channel_header:
		channel_header.text = ""
	
	message_label.position = Vector2(8, 6)
	message_label.size = Vector2(212, 56)
	
	show_text_instant(text)

func set_animation(anim_name: String, duration: float = 0.20):
	if frames_cache.has(anim_name):
		anim_frames = frames_cache[anim_name]
	else:
		anim_frames = []
	
	anim_index = 0
	anim_timer = 0.0
	frame_duration = duration
	
	if anim_frames.size() > 0:
		frame_updated.emit(anim_frames[0])

func show_text_instant(text: String):
	full_text = text
	message_label.text = text
	is_typing = false

func play_broadcast(header: String, text: String, anim_name: String):
	state = TVState.BROADCAST
	if header_box:
		header_box.visible = true
	if channel_header:
		channel_header.text = header
	
	message_label.position = Vector2(8, 6)
	message_label.size = Vector2(212, 56)
	
	set_animation(anim_name)
	
	full_text = text
	message_label.text = ""
	displayed_chars = 0
	is_typing = true
	type_timer = 0.0
	AudioManager.play_sfx("text")

func _process(delta: float):
	if state == TVState.OFF:
		return
	
	# Cycle TV animation frames and emit to wall TV
	if (state == TVState.BROADCAST or state == TVState.CHANNEL_SELECT) and anim_frames.size() > 1:
		anim_timer += delta
		if anim_timer >= frame_duration:
			anim_timer -= frame_duration
			anim_index = (anim_index + 1) % anim_frames.size()
			frame_updated.emit(anim_frames[anim_index])
	
	# Typewriter text effect
	if is_typing:
		type_timer += delta
		if type_timer >= 0.025:
			type_timer = 0.0
			if displayed_chars < full_text.length():
				displayed_chars += 1
				message_label.text = full_text.substr(0, displayed_chars)
				if displayed_chars % 2 == 0:
					AudioManager.play_sfx("text")
			else:
				is_typing = false

func _unhandled_input(event: InputEvent):
	if state == TVState.OFF:
		return
	
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		_handle_key(event.keycode)

func _handle_key(key: int):
	# If in notice state (e.g. Typhoon/Blizzard door blockage), dismiss on A or B
	if state == TVState.NOTICE:
		if key in [KEY_Z, KEY_ENTER, KEY_SPACE, KEY_X, KEY_B, KEY_ESCAPE]:
			close_tv()
		return
	
	# Skip typing to full text
	if is_typing and key in [KEY_Z, KEY_ENTER, KEY_SPACE]:
		message_label.text = full_text
		is_typing = false
		return
	
	# Turn off / Back
	if key in [KEY_X, KEY_B, KEY_ESCAPE]:
		if state == TVState.BROADCAST:
			open_tv()
		else:
			close_tv()
		return
	
	# Channel Up: Weather Forecast
	if key in [KEY_UP, KEY_W]:
		play_weather_channel()
		return
	
	# Channel Down: Life on the Farm
	if key in [KEY_DOWN, KEY_S]:
		play_farm_channel()
		return
	
	# Channel Right: News
	if key in [KEY_RIGHT, KEY_D]:
		play_news_channel()
		return
	
	# Channel Left: Variety programs
	if key in [KEY_LEFT, KEY_A]:
		play_variety_channel()
		return
	
	# Action button (A / Z / Enter)
	if key in [KEY_Z, KEY_ENTER, KEY_SPACE]:
		if state == TVState.BROADCAST:
			open_tv()
		elif state == TVState.CHANNEL_SELECT:
			play_weather_channel()

func play_weather_channel():
	current_channel = 1
	var tomorrow_w = GameManager.tomorrow_weather.to_lower()
	var forecast_text = get_weather_forecast_text()
	var anim_name = "sunny"
	
	match tomorrow_w:
		"rainy", "rain":
			anim_name = "rain"
		"typhoon", "storm", "stormy":
			anim_name = "typhoon"
		"snowy", "snow":
			anim_name = "snow"
		"blizzard":
			anim_name = "blizzard"
		_:
			anim_name = "sunny"
	
	play_broadcast("WEATHER FORECAST", forecast_text, anim_name)

func play_farm_channel():
	current_channel = 2
	var text = "Life on the Farm\nCrops grow best with daily watering.\nOn rainy days, the entire farm field is\nwatered naturally!"
	play_broadcast("LIFE ON THE FARM", text, "farm")

func play_news_channel():
	current_channel = 3
	var text = "Mineral Town News\nMayor Thomas reports all is peaceful\nacross Mineral Town today.\nHave a wonderful day!"
	play_broadcast("MINERAL TOWN NEWS", text, "news")

func play_variety_channel():
	current_channel = 4
	var text = "MECHABOT GENESIS: ULTROR ZERO\nEpisode 20: They're Back!\nWill planet Earth survive?\nTo be continued..."
	play_broadcast("MECHABOT ULTROR", text, "mechabot")

func get_weather_forecast_text() -> String:
	# Authentic text extracted from GBA FoMT Script 1056 (0x4C7B80)
	var tomorrow_w = GameManager.tomorrow_weather.to_lower()
	var cur_season = GameManager.season
	
	match cur_season:
		GameManager.Season.SPRING:
			match tomorrow_w:
				"rainy", "rain":
					return "This is tomorrow's forecast!\nIt will begin raining in the morning\nand not stop all day."
				_:
					return "This is tomorrow's forecast!\nIt will be a pleasant\nearly Spring day."
		GameManager.Season.SUMMER:
			match tomorrow_w:
				"typhoon", "storm":
					return "This is tomorrow's forecast!\nA typhoon will be passing through, so lock\nall doors and windows, and put your\nanimals in the Barn!"
				"rainy", "rain":
					return "This is tomorrow's forecast!\nTonight will be cloudy, with rain\nfalling all day tomorrow."
				_:
					return "This is tomorrow's forecast!\nIt will be sunny and a little hot."
		GameManager.Season.FALL:
			match tomorrow_w:
				"typhoon", "storm":
					return "This is tomorrow's forecast!\nA typhoon will be passing through, so lock\nall doors and windows, and put your\nanimals in the Barn!"
				"rainy", "rain":
					return "This is tomorrow's forecast!\nMorning will bring rain, and it will be\na cold day."
				_:
					return "This is tomorrow's forecast!\nIt will be a nice, crisp and clear\nFall day."
		GameManager.Season.WINTER:
			match tomorrow_w:
				"blizzard":
					return "This is tomorrow's forecast!\nA snowstorm will hit, so lock down all\ndoors and windows, and put your animals\nin the Barn!"
				"snowy", "snow":
					return "This is tomorrow's forecast!\nIt will snow, so be careful not to\ncatch cold."
				_:
					return "This is tomorrow's forecast!\nMorning will bring fair skies throughout\nthe entire region."
	
	return "This is tomorrow's forecast!\nFair skies throughout the entire region."
