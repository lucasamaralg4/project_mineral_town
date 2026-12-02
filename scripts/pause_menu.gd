extends CanvasLayer

## PauseMenu - Menus START e SELECT 1:1 com a ROM (baserom.gba):
## - START (Esc): barra inferior 240x24 (x=0, y=136) com os 7 ícones navegáveis (0x71E7A8) + cursor vermelho.
## - SELECT (M): abre diretamente o menu de estatísticas (Memo).

const OPTIONS := [
	"Diary",
	"Rucksack",
	"World Map",
	"Farm Map",
	"Earnings",
	"Memo",
	"Tutorial",
]

const START_ICON_FILES := [
	"01_diary.png",
	"02_rucksack.png",
	"03_world_map.png",
	"04_farm_map.png",
	"05_earnings.png",
	"06_memo.png",
	"07_tutorial.png",
]

const MEMO_TABS := [
	"Property",
	"List of Chickens",
	"List of Cattle",
	"List of Sheep",
	"Harvest Sprites",
	"Earnings Report",
	"Tool Level List",
]

const TOOL_IDS := ["Hoe", "Sickle", "Axe", "Hammer", "WateringCan", "FishingRod"]
const TOOL_LEVEL_NAMES := ["Normal", "Copper", "Silver", "Gold", "Mystrile", "Mythic"]
const SEASON_NAMES := ["Spring", "Summer", "Fall", "Winter"]
const NOTICE_TIME := 2.5

enum Screen { MAIN, DIARY, WORLD_MAP, FARM_MAP, EARNINGS, MEMO, TUTORIAL }

@onready var dim_rect: ColorRect = $Dim
@onready var panel: NinePatchRect = $Panel
@onready var title_label: Label = $Panel/TitleLabel
@onready var hint_label: Label = $Panel/HintLabel
@onready var status_label: Label = $Panel/StatusLabel

var option_labels: Array = []
var start_bar: Control = null
var start_icon_nodes: Array[TextureRect] = []
var start_cursor_rect: TextureRect = null
var bar_label: Label = null

var sub_container: Control = null
var sub_body_label: Label = null
var map_canvas: Control = null
var report_canvas: Control = null
var tutorial_canvas: Control = null
var memo_list: VBoxContainer = null
var diary_view: Control = null
var diary_desc_label: Label = null
var diary_slot_info_label: Label = null
var diary_row_cursor: TextureRect = null
var diary_val_cursors: Array[TextureRect] = []
var hand_cursor: TextureRect = null
var hand_frames: Array[Texture2D] = []
var hand_anim_timer: float = 0.0

var current_screen: Screen = Screen.MAIN
var opened_via_select: bool = false
var selected: int = 0
var diary_cursor: int = 0        # 0: Diary, 1: Buttons, 2: Clock, 3: Face, 4: Name
var diary_mode: int = 0          # 0: Save, 1: Load
var diary_picking_slot: bool = false
var diary_slot: int = 1
var memo_tab: int = 0
var memo_scroll: int = 0
var tutorial_page: int = 0
var tutorial_topics: Array = []
var tutorial_cursor: int = 0
var tutorial_scroll: int = 0
var tutorial_reading: bool = false
var tutorial_read_scroll: int = 0
var world_map_regions: Array[Dictionary] = []
var world_map_cursor: int = 0
var world_cursor_pos: Vector2 = Vector2(84, 72)
var world_detail_mode: bool = false
var farm_map_cam: Vector2 = Vector2.ZERO

var is_open: bool = false
var _notice: String = ""
var _notice_timer: float = 0.0
var _tex_cache: Dictionary = {}
var _world_markers_cache: Array[Dictionary] = []
var _ui_font: Font = null

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_world_map_regions()
	_setup_ui()
	refresh()

func _load_world_map_regions() -> void:
	world_map_regions.clear()
	var path := "res://data/world_map_regions.json"
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Array):
		return
	for entry in parsed:
		if not (entry is Dictionary):
			continue
		# Ignora apenas o wrapper externo "Time Window" (index 8), mantendo os sub-itens 3..7
		if int(entry.get("index", -1)) == 8:
			continue
		world_map_regions.append(entry)

func _setup_ui() -> void:
	option_labels = [$Panel/Option0, $Panel/Option1, $Panel/Option2, $Panel/Option3, $Panel/Option4]
	for lbl in option_labels:
		lbl.visible = false
	status_label.visible = false
	_ui_font = load("res://assets/fonts/lanapixel.ttf")
	if _ui_font == null:
		_ui_font = title_label.get_theme_font("font")
	title_label.add_theme_font_override("font", _ui_font)
	title_label.add_theme_font_size_override("font_size", 11)
	hint_label.add_theme_font_override("font", _ui_font)
	hint_label.add_theme_font_size_override("font_size", 11)

	# Barra inferior 240x24 (START): 7 ícones ROM + cursor vermelho + nome da opção
	start_bar = Control.new()
	start_bar.name = "StartBar"
	start_bar.position = Vector2(0, 0)
	start_bar.size = Vector2(240, 24)
	panel.add_child(start_bar)

	start_icon_nodes.clear()
	for i in range(START_ICON_FILES.size()):
		var tr := TextureRect.new()
		tr.position = Vector2(10 + i * 18, 4)
		tr.size = Vector2(16, 16)
		tr.stretch_mode = TextureRect.STRETCH_KEEP
		tr.texture = _load_tex("res://assets/ui/menu_rom/start_icons/" + START_ICON_FILES[i])
		start_bar.add_child(tr)
		start_icon_nodes.append(tr)

	start_cursor_rect = TextureRect.new()
	start_cursor_rect.name = "StartCursor"
	start_cursor_rect.position = Vector2(10, 4)
	start_cursor_rect.size = Vector2(16, 16)
	start_cursor_rect.stretch_mode = TextureRect.STRETCH_KEEP
	start_cursor_rect.texture = _load_tex("res://assets/ui/menu_rom/start_icons/cursor_selected.png")
	start_bar.add_child(start_cursor_rect)

	bar_label = Label.new()
	bar_label.name = "BarLabel"
	bar_label.position = Vector2(140, 4)
	bar_label.size = Vector2(92, 16)
	bar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar_label.add_theme_font_override("font", _ui_font)
	bar_label.add_theme_font_size_override("font_size", 11)
	bar_label.add_theme_color_override("font_color", Color(0.15, 0.12, 0.08, 1.0))
	start_bar.add_child(bar_label)

	# Cursor de mão animado (Diary)
	for f in range(3):
		var tex := _load_tex("res://assets/ui/cursor/hand_cursor_f%d.png" % f)
		if tex != null:
			hand_frames.append(tex)
	hand_cursor = TextureRect.new()
	hand_cursor.name = "HandCursor"
	hand_cursor.stretch_mode = TextureRect.STRETCH_KEEP
	hand_cursor.visible = false
	if not hand_frames.is_empty():
		hand_cursor.texture = hand_frames[0]
	panel.add_child(hand_cursor)
	hand_cursor.z_index = 20

	# Container das subtelas 240x160
	sub_container = Control.new()
	sub_container.name = "SubScreen"
	sub_container.position = Vector2(0, 20)
	sub_container.size = Vector2(240, 120)
	sub_container.visible = false
	panel.add_child(sub_container)

	map_canvas = _MapOverlayCanvas.new()
	map_canvas.name = "MapCanvas"
	map_canvas.position = Vector2(0, 0)
	map_canvas.size = Vector2(240, 104)
	map_canvas.visible = false
	sub_container.add_child(map_canvas)

	report_canvas = _ReportCanvas.new()
	report_canvas.name = "ReportCanvas"
	report_canvas.position = Vector2(0, 0)
	report_canvas.size = Vector2(240, 160)
	report_canvas.visible = false
	sub_container.add_child(report_canvas)

	tutorial_canvas = _TutorialCanvas.new()
	tutorial_canvas.name = "TutorialCanvas"
	tutorial_canvas.position = Vector2(0, 0)
	tutorial_canvas.size = Vector2(240, 160)
	tutorial_canvas.visible = false
	sub_container.add_child(tutorial_canvas)

	memo_list = VBoxContainer.new()
	memo_list.name = "MemoList"
	memo_list.position = Vector2(12, 2)
	memo_list.size = Vector2(216, 114)
	memo_list.add_theme_constant_override("separation", 2)
	memo_list.visible = false
	sub_container.add_child(memo_list)

	sub_body_label = Label.new()
	sub_body_label.name = "SubBody"
	sub_body_label.position = Vector2(12, 2)
	sub_body_label.size = Vector2(216, 114)
	sub_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_body_label.add_theme_font_override("font", _ui_font)
	sub_body_label.add_theme_font_size_override("font_size", 11)
	sub_body_label.add_theme_constant_override("line_spacing", 1)
	sub_body_label.add_theme_color_override("font_color", Color(0.15, 0.15, 0.18, 1.0))
	sub_container.add_child(sub_body_label)

	_setup_diary_view()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return

	var key: int = event.keycode
	if is_open:
		match key:
			KEY_ESCAPE:
				close()
			KEY_M:
				if current_screen == Screen.MEMO:
					close()
				else:
					current_screen = Screen.MEMO
					memo_tab = 0
					memo_scroll = 0
					AudioManager.play_sfx("select")
					refresh()
			KEY_X:
				if current_screen == Screen.DIARY and diary_picking_slot:
					diary_picking_slot = false
					AudioManager.play_sfx("cancel")
					refresh()
				elif current_screen == Screen.TUTORIAL and tutorial_reading:
					tutorial_reading = false
					tutorial_read_scroll = 0
					AudioManager.play_sfx("cancel")
					refresh()
				elif current_screen != Screen.MAIN and not opened_via_select:
					current_screen = Screen.MAIN
					AudioManager.play_sfx("cancel")
					refresh()
				else:
					close()
			KEY_W, KEY_UP:
				_handle_vertical(-1)
			KEY_S, KEY_DOWN:
				_handle_vertical(1)
			KEY_A, KEY_LEFT:
				_handle_horizontal(-1)
			KEY_D, KEY_RIGHT:
				_handle_horizontal(1)
			KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				activate()
			_:
				return
		get_viewport().set_input_as_handled()
		return

	if key == KEY_ESCAPE:
		open()
		get_viewport().set_input_as_handled()
	elif key == KEY_M:
		open_memo()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not is_open:
		return
	if not hand_frames.is_empty():
		hand_anim_timer += delta * 6.0
		var htex: Texture2D = hand_frames[int(hand_anim_timer) % hand_frames.size()]
		if hand_cursor and hand_cursor.visible:
			hand_cursor.texture = htex
		if diary_view and diary_view.visible:
			if diary_row_cursor:
				diary_row_cursor.texture = htex
			for vc in diary_val_cursors:
				vc.texture = htex
	if current_screen == Screen.WORLD_MAP:
		var move_v := Vector2.ZERO
		if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A): move_v.x -= 1.0
		if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D): move_v.x += 1.0
		if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W): move_v.y -= 1.0
		if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S): move_v.y += 1.0
		if move_v != Vector2.ZERO:
			world_cursor_pos = (world_cursor_pos + move_v.normalized() * 96.0 * delta).clamp(Vector2(2, 2), Vector2(238, 102))
			_update_world_map_hover()
	elif current_screen == Screen.FARM_MAP:
		var f_move := Vector2.ZERO
		if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A): f_move.x -= 1.0
		if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D): f_move.x += 1.0
		if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W): f_move.y -= 1.0
		if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S): f_move.y += 1.0
		if f_move != Vector2.ZERO:
			farm_map_cam = (farm_map_cam + f_move.normalized() * 140.0 * delta).clamp(Vector2.ZERO, Vector2(272.0, 192.0))
			map_canvas.farm_cam = farm_map_cam
			map_canvas.queue_redraw()
	if _notice_timer > 0.0:
		_notice_timer -= delta
		if _notice_timer <= 0.0:
			_notice = ""
			refresh()

# --- Abrir / fechar ----------------------------------------------------------

func _can_open() -> bool:
	if is_open or GameManager.is_inventory_open:
		return false
	var report = get_node_or_null("/root/DayReport")
	if report and report.is_open():
		return false
	var dialogue = get_node_or_null("/root/DialogueBox")
	if dialogue and dialogue.is_open:
		return false
	return true

func open() -> void:
	if not _can_open():
		return
	_begin_open(Screen.MAIN, false)

func open_memo() -> void:
	if not _can_open():
		return
	_begin_open(Screen.MEMO, true)

func _begin_open(start_screen: Screen, via_select: bool) -> void:
	is_open = true
	opened_via_select = via_select
	current_screen = start_screen
	selected = 0
	memo_tab = 0
	memo_scroll = 0
	_notice = ""
	_notice_timer = 0.0
	visible = true
	GameManager.time_frozen = true
	AudioManager.play_sfx("window_open")
	refresh()

func close() -> void:
	if not is_open:
		return
	is_open = false
	opened_via_select = false
	visible = false
	current_screen = Screen.MAIN
	GameManager.time_frozen = false
	AudioManager.play_sfx("window_close")

# --- Navegação ---------------------------------------------------------------

func _handle_vertical(dir: int) -> void:
	match current_screen:
		Screen.MAIN:
			selected = posmod(selected + dir, OPTIONS.size())
			AudioManager.play_sfx("cursor")
		Screen.DIARY:
			if not diary_picking_slot:
				diary_cursor = posmod(diary_cursor + dir, 5)
				AudioManager.play_sfx("cursor")
		Screen.WORLD_MAP:
			world_cursor_pos.y = clampf(world_cursor_pos.y + float(dir) * 8.0, 2.0, 102.0)
			_update_world_map_hover()
		Screen.FARM_MAP:
			farm_map_cam.y = clampf(farm_map_cam.y + float(dir) * 16.0, 0.0, 192.0)
		Screen.EARNINGS, Screen.MEMO:
			var max_sc: int = report_canvas.get_max_scroll() if report_canvas else 0
			memo_scroll = clampi(memo_scroll + dir, 0, max_sc)
			AudioManager.play_sfx("cursor")
		Screen.TUTORIAL:
			var avail := _get_unlocked_tutorials()
			if tutorial_reading:
				if not avail.is_empty():
					var t: Dictionary = avail[clampi(tutorial_cursor, 0, avail.size() - 1)]
					var tlines: Array = t.get("lines", [])
					var max_r := maxi(0, tlines.size() - 9)
					tutorial_read_scroll = clampi(tutorial_read_scroll + dir, 0, max_r)
					AudioManager.play_sfx("cursor")
			elif not avail.is_empty():
				tutorial_cursor = posmod(tutorial_cursor + dir, avail.size())
				if tutorial_cursor < tutorial_scroll:
					tutorial_scroll = tutorial_cursor
				elif tutorial_cursor >= tutorial_scroll + 8:
					tutorial_scroll = tutorial_cursor - 7
				AudioManager.play_sfx("cursor")
	refresh()

func _handle_horizontal(dir: int) -> void:
	match current_screen:
		Screen.MAIN:
			selected = posmod(selected + dir, OPTIONS.size())
			AudioManager.play_sfx("cursor")
		Screen.DIARY:
			if diary_picking_slot:
				diary_slot = 2 if diary_slot == 1 else 1
				AudioManager.play_sfx("cursor")
			elif diary_cursor == 0:
				diary_mode = 1 - diary_mode
				AudioManager.play_sfx("cursor")
			else:
				_toggle_diary_setting(diary_cursor)
		Screen.WORLD_MAP:
			world_cursor_pos.x = clampf(world_cursor_pos.x + float(dir) * 8.0, 2.0, 238.0)
			_update_world_map_hover()
		Screen.FARM_MAP:
			farm_map_cam.x = clampf(farm_map_cam.x + float(dir) * 16.0, 0.0, 272.0)
		Screen.EARNINGS, Screen.MEMO:
			memo_tab = posmod(memo_tab + dir, MEMO_TABS.size())
			memo_scroll = 0
			AudioManager.play_sfx("cursor")
		Screen.TUTORIAL:
			tutorial_page = posmod(tutorial_page + dir, 5)
			AudioManager.play_sfx("cursor")
	refresh()

func activate() -> void:
	match current_screen:
		Screen.MAIN:
			AudioManager.play_sfx("select")
			match selected:
				0:
					current_screen = Screen.DIARY
					diary_cursor = 0
					diary_picking_slot = false
				1:
					_open_rucksack()
					return
				2:
					current_screen = Screen.WORLD_MAP
					world_detail_mode = false
					_world_markers_cache.clear()
					_select_current_world_region()
				3:
					current_screen = Screen.FARM_MAP
					_center_farm_map_cam()
				4:
					current_screen = Screen.MEMO
					memo_tab = 5
					memo_scroll = 0
				5:
					current_screen = Screen.MEMO
					memo_tab = 0
					memo_scroll = 0
				6:
					current_screen = Screen.TUTORIAL
					tutorial_page = 0
					tutorial_cursor = 0
					tutorial_scroll = 0
					tutorial_reading = false
					tutorial_read_scroll = 0
			refresh()
		Screen.DIARY:
			_activate_diary()
		Screen.WORLD_MAP:
			world_detail_mode = not world_detail_mode
			AudioManager.play_sfx("select")
			_update_world_map_hover()
		Screen.TUTORIAL:
			if not tutorial_reading and not _get_unlocked_tutorials().is_empty():
				tutorial_reading = true
				tutorial_read_scroll = 0
				AudioManager.play_sfx("select")
				refresh()

func _open_rucksack() -> void:
	close()
	var hud = get_node_or_null("/root/HUD")
	if hud and hud.get("inventory_menu") and hud.inventory_menu.has_method("open_menu"):
		hud.inventory_menu.open_menu()

func _toggle_diary_setting(row: int) -> void:
	match row:
		1:
			GameManager.button_mode = 2 if GameManager.button_mode == 1 else 1
			AudioManager.play_sfx("select")
		2:
			GameManager.show_clock = not GameManager.show_clock
			var hud = get_node_or_null("/root/HUD")
			if hud and hud.get("clock_container"):
				hud.clock_container.visible = GameManager.show_clock
			AudioManager.play_sfx("select")
		3:
			GameManager.show_portrait = not GameManager.show_portrait
			AudioManager.play_sfx("select")
		4:
			GameManager.show_name = not GameManager.show_name
			AudioManager.play_sfx("select")

func _activate_diary() -> void:
	var ss = get_node_or_null("/root/SaveSystem")
	if diary_cursor == 0:
		if not diary_picking_slot:
			diary_picking_slot = true
			AudioManager.play_sfx("select")
		else:
			if diary_mode == 0:
				if ss and ss.save_game(diary_slot):
					_show_notice("Saved to Data %d!" % diary_slot)
					AudioManager.play_sfx("select")
				else:
					_show_notice("Save failed.")
				diary_picking_slot = false
			else:
				if ss and ss.has_save(diary_slot):
					close()
					ss.load_game(diary_slot)
					return
				_show_notice("There is no saved data.")
	else:
		_toggle_diary_setting(diary_cursor)
	refresh()

func _show_notice(msg: String) -> void:
	_notice = msg
	_notice_timer = NOTICE_TIME

# --- Renderização ------------------------------------------------------------

func refresh() -> void:
	if not is_node_ready():
		return

	var in_main := (current_screen == Screen.MAIN)
	var in_diary := (current_screen == Screen.DIARY)
	var in_world := (current_screen == Screen.WORLD_MAP)
	var in_farm := (current_screen == Screen.FARM_MAP)
	var in_memo := (current_screen == Screen.MEMO or current_screen == Screen.EARNINGS)
	var in_tut := (current_screen == Screen.TUTORIAL)
	var fullscreen_map := in_world or in_farm
	var full_sub := fullscreen_map or in_memo or in_tut
	dim_rect.visible = not in_main
	start_bar.visible = in_main
	if diary_view:
		diary_view.visible = in_diary

	if in_main:
		panel.position = Vector2(0, 136)
		panel.size = Vector2(240, 24)
		title_label.visible = false
		hint_label.visible = false
		sub_container.visible = false
		hand_cursor.visible = false
		start_cursor_rect.position = Vector2(10 + selected * 18, 4)
		bar_label.text = OPTIONS[selected]
		return

	panel.position = Vector2(0, 0)
	panel.size = Vector2(240, 160)
	title_label.visible = not in_diary and not full_sub
	title_label.position = Vector2(12, 4)
	title_label.size = Vector2(216, 16)
	hint_label.visible = not in_diary and not full_sub
	hint_label.position = Vector2(12, 142)
	hint_label.size = Vector2(216, 14)

	sub_container.visible = not in_diary
	sub_container.position = Vector2(0, 0 if full_sub else 20)
	sub_container.size = Vector2(240, 160 if full_sub else 120)
	map_canvas.visible = false
	map_canvas.size = Vector2(240, 160 if in_farm else 104)
	if report_canvas:
		report_canvas.visible = false
	if tutorial_canvas:
		tutorial_canvas.visible = false
	memo_list.visible = false
	sub_body_label.visible = not in_diary and not in_farm and not in_memo and not in_tut
	sub_body_label.position = Vector2(12, 2)
	sub_body_label.size = Vector2(216, 114)
	hand_cursor.visible = false

	match current_screen:
		Screen.DIARY:
			_render_diary()
		Screen.WORLD_MAP:
			_render_world_map()
		Screen.FARM_MAP:
			_render_farm_map()
		Screen.EARNINGS, Screen.MEMO:
			_render_memo()
		Screen.TUTORIAL:
			_render_tutorial()

func _load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path)
	else:
		var abs_p := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_p):
			var img := Image.load_from_file(abs_p)
			if img != null:
				tex = ImageTexture.create_from_image(img)
	_tex_cache[path] = tex
	return tex

func _read_slot_summary(slot: int) -> String:
	var ss = get_node_or_null("/root/SaveSystem")
	if ss == null or not ss.has_save(slot):
		return "Empty"
	var f := FileAccess.open(ss.slot_path(slot), FileAccess.READ)
	if f == null:
		return "Saved"
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return "Saved"
	var t: Dictionary = parsed.get("time", {})
	var m: Dictionary = parsed.get("money", {})
	var yr := int(t.get("year", 1))
	var sn := clampi(int(t.get("season", 0)), 0, 3)
	var dy := int(t.get("day", 1))
	var gd := int(m.get("gold", 0))
	return "Y%d %s %d - %dG" % [yr, SEASON_NAMES[sn], dy, gd]

func _make_diary_lbl(txt: String, pos: Vector2, w: float = 80.0) -> Label:
	var lbl := Label.new()
	lbl.position = pos
	lbl.size = Vector2(w, 14)
	lbl.text = txt
	lbl.add_theme_font_override("font", _ui_font)
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.12, 0.10, 0.08, 1.0))
	return lbl

func _make_hand_rect(pos: Vector2) -> TextureRect:
	var tr := TextureRect.new()
	tr.position = pos
	tr.stretch_mode = TextureRect.STRETCH_KEEP
	if not hand_frames.is_empty():
		tr.texture = hand_frames[0]
	return tr

func _setup_diary_view() -> void:
	diary_view = Control.new()
	diary_view.name = "DiaryView"
	diary_view.position = Vector2(0, 0)
	diary_view.size = Vector2(240, 160)
	diary_view.visible = false
	panel.add_child(diary_view)

	# Grade exata da ROM (Save/Load, Data 1/2, Buttons 1/2, Clock Yes/No, Face Yes/No, Name Yes/No)
	diary_view.add_child(_make_diary_lbl("Diary", Vector2(20, 10)))
	diary_view.add_child(_make_diary_lbl("Save", Vector2(128, 10), 44.0))
	diary_view.add_child(_make_diary_lbl("Load", Vector2(194, 10), 40.0))

	diary_view.add_child(_make_diary_lbl("Data 1", Vector2(128, 26), 46.0))
	diary_view.add_child(_make_diary_lbl("Data 2", Vector2(194, 26), 42.0))

	diary_view.add_child(_make_diary_lbl("Buttons", Vector2(20, 42)))
	diary_view.add_child(_make_diary_lbl("1", Vector2(128, 42), 30.0))
	diary_view.add_child(_make_diary_lbl("2", Vector2(194, 42), 30.0))

	diary_view.add_child(_make_diary_lbl("Clock", Vector2(20, 58)))
	diary_view.add_child(_make_diary_lbl("Yes", Vector2(128, 58), 36.0))
	diary_view.add_child(_make_diary_lbl("No", Vector2(194, 58), 36.0))

	diary_view.add_child(_make_diary_lbl("Face", Vector2(20, 74)))
	diary_view.add_child(_make_diary_lbl("Yes", Vector2(128, 74), 36.0))
	diary_view.add_child(_make_diary_lbl("No", Vector2(194, 74), 36.0))

	diary_view.add_child(_make_diary_lbl("Name", Vector2(20, 90)))
	diary_view.add_child(_make_diary_lbl("Yes", Vector2(128, 90), 36.0))
	diary_view.add_child(_make_diary_lbl("No", Vector2(194, 90), 36.0))

	# Linha divisória horizontal antes da caixa de descrição
	var sep := ColorRect.new()
	sep.position = Vector2(0, 108)
	sep.size = Vector2(240, 1)
	sep.color = Color(0.55, 0.48, 0.18, 1.0)
	diary_view.add_child(sep)

	diary_desc_label = Label.new()
	diary_desc_label.position = Vector2(10, 112)
	diary_desc_label.size = Vector2(220, 44)
	diary_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	diary_desc_label.add_theme_font_override("font", _ui_font)
	diary_desc_label.add_theme_font_size_override("font_size", 11)
	diary_desc_label.add_theme_constant_override("line_spacing", 1)
	diary_desc_label.add_theme_color_override("font_color", Color(0.12, 0.10, 0.08, 1.0))
	diary_view.add_child(diary_desc_label)

	diary_row_cursor = _make_hand_rect(Vector2(2, 10))
	diary_view.add_child(diary_row_cursor)

	diary_val_cursors.clear()
	for y_pos in [10, 42, 58, 74, 90]:
		var vc := _make_hand_rect(Vector2(108, y_pos))
		diary_view.add_child(vc)
		diary_val_cursors.append(vc)

func _render_diary() -> void:
	if diary_view == null:
		return
	var row_ys := [10, 42, 58, 74, 90]
	if diary_picking_slot:
		diary_row_cursor.position = Vector2(108 if diary_slot == 1 else 174, 26)
	else:
		diary_row_cursor.position = Vector2(2, row_ys[clampi(diary_cursor, 0, 4)])

	# Atualiza posição dos cursores de valor (Col 1 = 108, Col 2 = 174)
	diary_val_cursors[0].position = Vector2(108 if diary_mode == 0 else 174, 10)
	diary_val_cursors[1].position = Vector2(108 if GameManager.button_mode == 1 else 174, 42)
	diary_val_cursors[2].position = Vector2(108 if GameManager.show_clock else 174, 58)
	diary_val_cursors[3].position = Vector2(108 if GameManager.show_portrait else 174, 74)
	diary_val_cursors[4].position = Vector2(108 if GameManager.show_name else 174, 90)

	if _notice != "":
		diary_desc_label.text = _notice
		return
	if diary_picking_slot:
		diary_desc_label.text = "Data %d: %s" % [diary_slot, _read_slot_summary(diary_slot)]
		return

	match diary_cursor:
		0:
			diary_desc_label.text = "Write in diary." if diary_mode == 0 else "Read diary."
		1:
			diary_desc_label.text = "Controls        1       2\nControl Pad     Walk    Run\nR Button        Run     Walk"
		2:
			diary_desc_label.text = "Show or hide the Clock\nin the Map Window"
		3:
			diary_desc_label.text = "Show or hide the face of\nthe person you're talking\nto in the Message Window"
		4:
			diary_desc_label.text = "Show or hide the name of\nthe person you're talking\nto in the Message Window"

# --- World Map ---------------------------------------------------------------

func _godot_map_to_rom_map_id(godot_id: int) -> int:
	if godot_id in [0, 1]: return 2   # Farm
	if godot_id in [2, 3]: return 5   # Rose Square (Town North)
	if godot_id in [4, 5, 10, 11]: return 5 # Town North / Church
	if godot_id in [6, 7]: return 7   # Town South
	if godot_id in [8, 9]: return 1   # Beach
	if godot_id in [12, 13]: return 3 # Forest
	if godot_id in [14, 15, 16, 17]: return 0 # Mountain / Mines
	return 2

func _select_current_world_region() -> void:
	var target_rom := _godot_map_to_rom_map_id(GameManager.current_map_id)
	for i in range(world_map_regions.size()):
		if int(world_map_regions[i].get("rom_map_id", -1)) == target_rom:
			world_map_cursor = i
			world_cursor_pos = _region_center(world_map_regions[i])
			return

func _region_center(entry: Dictionary) -> Vector2:
	var b: Array = entry.get("box", [65, 61, 102, 89])
	return Vector2((float(b[0]) + float(b[2])) * 0.5, (float(b[1]) + float(b[3])) * 0.5)

func _region_display_name(entry: Dictionary) -> String:
	var n := String(entry.get("normal_text", ""))
	if n == "" and int(entry.get("rom_map_id", -1)) == 2:
		var fn: String = String(GameManager.story.farm_name) if GameManager.story else "Farm"
		return "%s Farm" % fn
	return n.split("\n")[0]

func _npc_head_tex(npc_id: String) -> Texture2D:
	var direct := "res://assets/ui/map_heads/%s.png" % npc_id
	var tex := _load_tex(direct)
	if tex != null:
		return tex
	return _load_tex("res://assets/ui/map_heads/sprite_%s.png" % npc_id)

func _box_center_by_index(idx: int, fallback: Vector2) -> Vector2:
	for reg in world_map_regions:
		if int(reg.get("index", -1)) == idx:
			return _region_center(reg)
	return fallback

func _world_pos_for_godot_map(godot_id: int) -> Vector2:
	var mname := MapDatabase.map_name(godot_id).to_lower() if godot_id >= 0 else ""
	if mname.contains("supermarket") or mname.contains("jeff"):
		return _box_center_by_index(13, Vector2(133, 8))
	if mname.contains("clinic") or mname.contains("hospital"):
		return _box_center_by_index(14, Vector2(160, 8))
	if mname.contains("church") and not mname.contains("graveyard"):
		return _box_center_by_index(15, Vector2(188, 8))
	if mname.contains("library") or mname.contains("mary"):
		return _box_center_by_index(10, Vector2(91, 8))
	if mname.contains("basil"):
		return _box_center_by_index(9, Vector2(84, 8))
	if mname.contains("ellen"):
		return _box_center_by_index(11, Vector2(102, 8))
	if mname.contains("mayor") or mname.contains("thomas"):
		return _box_center_by_index(12, Vector2(114, 8))
	if mname.contains("cellar"):
		return _box_center_by_index(17, Vector2(100, 26))
	if mname.contains("winery") or mname.contains("aja"):
		return _box_center_by_index(16, Vector2(97, 28))
	if mname.contains("inn") or mname.contains("doug"):
		return _box_center_by_index(18, Vector2(129, 28))
	if mname.contains("sprites"):
		return _box_center_by_index(19, Vector2(219, 4))
	if mname.contains("zack"):
		return _box_center_by_index(20, Vector2(216, 38))
	if mname.contains("lodge") or mname.contains("kai"):
		return _box_center_by_index(21, Vector2(203, 38))
	if mname.contains("beach house") or mname.contains("vacation house"):
		return _box_center_by_index(1, Vector2(227, 57))
	if mname.contains("villa"):
		return _box_center_by_index(2, Vector2(119, 53))
	if mname.contains("cottage"):
		return _box_center_by_index(0, Vector2(11, 48))
	if mname.contains("blacksmith") or mname.contains("saibara"):
		return _box_center_by_index(22, Vector2(95, 50))
	if mname.contains("yodel") or mname.contains("barley"):
		return _box_center_by_index(23, Vector2(169, 69))
	if mname.contains("poultry") or mname.contains("lilia"):
		return _box_center_by_index(24, Vector2(118, 69))
	if mname.contains("woodcutter") or mname.contains("gotz"):
		return _box_center_by_index(25, Vector2(119, 87))
	if mname.contains("mine"):
		return _box_center_by_index(27, Vector2(40, 63))
	if mname.contains("farm") or mname.contains("coop") or mname.contains("barn") or mname.contains("stable") or godot_id in [0, 1]:
		return _box_center_by_index(29, Vector2(84, 75))
	if godot_id in [2, 3]:
		return _box_center_by_index(32, Vector2(185, 47))
	if godot_id in [4, 5, 10, 11]:
		return _box_center_by_index(30, Vector2(132, 20))
	if godot_id in [6, 7]:
		return _box_center_by_index(34, Vector2(120, 50))
	if godot_id in [8, 9]:
		return _box_center_by_index(33, Vector2(217, 52))
	if godot_id in [12, 13]:
		return _box_center_by_index(36, Vector2(150, 86))
	if godot_id in [14, 15]:
		return _box_center_by_index(39, Vector2(32, 68))
	if godot_id in [16, 17]:
		return _box_center_by_index(38, Vector2(28, 10))
	return Vector2(84, 75)

func _gather_world_markers() -> Array[Dictionary]:
	var markers: Array[Dictionary] = []
	var st = GameManager.story

	# Dog & Horse na Fazenda (65, 61, 102, 89)
	markers.append({
		"tex": _load_tex("res://assets/ui/menu_rom/status_icons/dog_0.png"),
		"pos": Vector2(76, 76),
		"size": Vector2(10, 10),
	})
	if st and st.has_horse:
		markers.append({
			"tex": _load_tex("res://assets/ui/menu_rom/status_icons/horse_0.png"),
			"pos": Vector2(92, 76),
			"size": Vector2(10, 10),
		})

	# NPCs ativos em todos os mapas (externos + interiores)
	MapDatabase.ensure_loaded()
	var seen := {}
	var bucket_counts := {}
	for k in MapDatabase.maps.keys():
		var mid := int(k)
		if MapDatabase.is_outdoor(mid) and mid % 2 == 1:
			continue
		var npcs: Array = NPCScheduler.get_npcs_in_map(mid)
		if npcs.is_empty():
			continue
		var base_pos := _world_pos_for_godot_map(mid)
		var b_key := "%d_%d" % [int(base_pos.x), int(base_pos.y)]
		for info in npcs:
			var nid := String(info.get("id", ""))
			if seen.has(nid):
				continue
			var tex := _npc_head_tex(nid)
			if tex == null:
				continue
			seen[nid] = true
			var idx := int(bucket_counts.get(b_key, 0))
			bucket_counts[b_key] = idx + 1
			var offset := Vector2(((idx % 3) - 1) * 9, (int(idx / 3) % 2) * 9 - 2) if idx > 0 else Vector2.ZERO
			markers.append({
				"tex": tex,
				"pos": (base_pos + offset).clamp(Vector2(6, 6), Vector2(234, 98)),
				"size": Vector2(10, 10),
			})

	# Pete (Jogador) sobre o mapa/prédio atual
	var player_pos := _world_pos_for_godot_map(GameManager.current_map_id)
	markers.append({
		"tex": _load_tex("res://assets/ui/map_heads/player_pete.png"),
		"pos": player_pos,
		"size": Vector2(12, 12),
	})
	return markers

func _is_region_enabled(reg: Dictionary) -> bool:
	var idx := int(reg.get("index", -1))
	match idx:
		0: return GameManager.has_mountain_cottage
		1: return GameManager.has_beach_cottage
		2: return GameManager.has_town_cottage
		3, 4, 5, 6, 7: return GameManager.show_clock
	return true

func _region_at_pos(pos: Vector2) -> Dictionary:
	for reg in world_map_regions:
		if not _is_region_enabled(reg):
			continue
		var b: Array = reg.get("box", [])
		if b.size() == 4:
			if pos.x >= float(b[0]) and pos.x <= float(b[2]) and pos.y >= float(b[1]) and pos.y <= float(b[3]):
				return reg
	return {}

func _update_world_map_hover() -> void:
	hand_cursor.visible = true
	hand_cursor.position = Vector2(clampf(world_cursor_pos.x - 14.0, 0.0, 224.0), clampf(world_cursor_pos.y - 4.0, 0.0, 90.0))
	var reg := _region_at_pos(world_cursor_pos)
	if reg.is_empty():
		sub_body_label.text = ""
		return
	if int(reg.get("rom_map_id", -1)) == 2 and String(reg.get("normal_text", "")) == "":
		var fn: String = String(GameManager.story.farm_name) if GameManager.story else "Farm"
		sub_body_label.text = "%s Farm" % fn
		return
	var norm := String(reg.get("normal_text", ""))
	var det := String(reg.get("detail_text", ""))
	sub_body_label.text = det if (world_detail_mode and det != "") else norm

func _gather_time_window_data() -> Dictionary:
	var seasons := ["Spring", "Summer", "Fall", "Winter"]
	var days := ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
	var s_name: String = seasons[clampi(int(GameManager.season), 0, 3)]
	var w_name: String = days[clampi(int(GameManager.weekday), 0, 6)]
	var hr12 := GameManager.hour % 12
	if hr12 == 0:
		hr12 = 12
	var ampm := "AM" if GameManager.hour < 12 else "PM"
	var w_name_file := "weather_sunny.png"
	match String(GameManager.weather).to_lower():
		"rainy", "rain": w_name_file = "weather_rainy.png"
		"snowy", "snow", "blizzard": w_name_file = "weather_snowy.png"
		"typhoon", "storm": w_name_file = "weather_typhoon.png"
	return {
		"date_line": "%s %d (%s)" % [s_name, GameManager.day, w_name],
		"time_line": "%d:%02d %s" % [hr12, GameManager.minute, ampm],
		"weather_tex": _load_tex("res://assets/ui/hud/" + w_name_file),
		"font": _ui_font,
	}

func _render_world_map() -> void:
	var is_winter := (GameManager.season == GameManager.Season.WINTER)
	var bg := _load_tex("res://assets/ui/menu_rom/world_map_%s.png" % ("winter" if is_winter else "normal"))
	if _world_markers_cache.is_empty():
		_world_markers_cache = _gather_world_markers()
	map_canvas.visible = true
	map_canvas.configure_world(bg, _world_markers_cache, [], _gather_time_window_data())
	sub_body_label.position = Vector2(10, 108)
	sub_body_label.size = Vector2(220, 48)
	_update_world_map_hover()

# --- Farm Map ----------------------------------------------------------------

func _get_pete_farm_world_pos() -> Vector2:
	if GameManager.current_map_id in [0, 1]:
		var player_node := get_tree().get_first_node_in_group("player") as Node2D
		if player_node != null:
			return player_node.global_position
	return Vector2(328, 168)

func _center_farm_map_cam() -> void:
	var p_half := _get_pete_farm_world_pos() * 0.5
	farm_map_cam = (p_half - Vector2(120.0, 80.0)).clamp(Vector2.ZERO, Vector2(272.0, 192.0))

func _get_live_animal_world_pos(sp: String, fallback: Vector2) -> Vector2:
	if GameManager.current_map_id in [0, 1]:
		for node in get_tree().get_nodes_in_group("animals"):
			if is_instance_valid(node) and String(node.get("species")) == sp:
				return (node as Node2D).global_position
	return fallback

func _gather_farm_crop_textures(fld) -> Dictionary:
	var out: Dictionary = {}
	if fld == null:
		return out
	for p in fld.plots:
		var st := int(p.get("state", 0))
		if st in [7, 8, 9]:
			var cid := String(p.get("crop_id", ""))
			var stg := int(p.get("stage", 0))
			if cid == "":
				continue
			var is_w := (st == 9)
			var key := "%s_%d_%d" % [cid, stg, 1 if is_w else 0]
			if out.has(key):
				continue
			var path := ("res://assets/tilesets/crops/growing/%s_stage_withered.png" % cid) if is_w else ("res://assets/tilesets/crops/growing/%s_stage_%d_24h.png" % [cid, stg])
			var tex := _load_tex(path)
			if tex == null and is_w:
				tex = _load_tex("res://assets/tilesets/crops/growing/%s_stage_%d_24h.png" % [cid, maxi(0, CropsDB.stages(cid) - 1)])
			if tex != null:
				out[key] = tex
	return out

func _render_farm_map() -> void:
	var is_winter := (GameManager.season == GameManager.Season.WINTER)
	var bg := _load_tex("res://assets/tilesets/world/farm_%s.png" % ("winter" if is_winter else "normal"))
	var tiles_tex := _load_tex("res://assets/tilesets/farm_tiles.png")
	var markers: Array[Dictionary] = []
	var st = GameManager.story

	var dog_fallback := Vector2(float(st.dog.get("pos_x", 216.0)), float(st.dog.get("pos_y", 176.0))) if st else Vector2(216.0, 176.0)
	markers.append({
		"tex": _load_tex("res://assets/ui/menu_rom/status_icons/dog_0.png"),
		"world_pos": _get_live_animal_world_pos("dog", dog_fallback),
		"size": Vector2(16, 16),
	})
	if st and st.has_horse:
		markers.append({
			"tex": _load_tex("res://assets/ui/menu_rom/status_icons/horse_0.png"),
			"world_pos": _get_live_animal_world_pos("horse", Vector2(180, 210)),
			"size": Vector2(16, 16),
		})

	markers.append({
		"tex": _load_tex("res://assets/ui/menu_rom/status_icons/pete_0.png"),
		"world_pos": _get_pete_farm_world_pos(),
		"size": Vector2(16, 16),
	})

	var arrows := {
		"left": _load_tex("res://assets/ui/menu_rom/farm_scroll_arrow/arrow_left.png"),
		"right": _load_tex("res://assets/ui/menu_rom/farm_scroll_arrow/arrow_right.png"),
		"up": _load_tex("res://assets/ui/menu_rom/farm_scroll_arrow/arrow_up.png"),
		"down": _load_tex("res://assets/ui/menu_rom/farm_scroll_arrow/arrow_down.png"),
	}
	map_canvas.visible = true
	map_canvas.configure_farm(bg, GameManager.field, markers, farm_map_cam, arrows, tiles_tex, _gather_farm_crop_textures(GameManager.field))

# --- Earnings / Memo (Multi-Tab ROM) -----------------------------------------

func _render_memo() -> void:
	memo_list.visible = false
	sub_body_label.visible = false
	if report_canvas == null:
		return
	report_canvas.visible = true
	var st = GameManager.story
	var rel = GameManager.relationships
	var title_str: String = MEMO_TABS[memo_tab]
	if memo_tab == 0:
		var fn: String = st.farm_name if (st and String(st.farm_name) != "") else "Farm"
		title_str = "%s Property" % fn
	report_canvas.configure(self, memo_tab, title_str, memo_scroll, st, rel)
	memo_scroll = clampi(memo_scroll, 0, report_canvas.get_max_scroll())
	report_canvas.scroll_step = memo_scroll
	report_canvas.sync_body()

func _ensure_tutorial_topics() -> void:
	if not tutorial_topics.is_empty():
		return
	var p := ProjectSettings.globalize_path("res://data/tutorial_topics.json")
	if not FileAccess.file_exists(p):
		return
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Array:
		tutorial_topics = parsed

func _get_unlocked_tutorials() -> Array:
	_ensure_tutorial_topics()
	var st = GameManager.story
	var house_lv: int = int(st.farm_house.get("upgrade_level", 0)) if st else 0
	var out: Array = []
	for t in tutorial_topics:
		if not (t is Dictionary):
			continue
		if bool(t.get("base", false)):
			out.append(t)
		else:
			var tid := int(t.get("id", 0))
			if tid in [0x4a, 0x4b, 0x4c, 0x0c] and house_lv >= 1:
				out.append(t)
			elif tid in [0x48, 0x49] and house_lv >= 2:
				out.append(t)
	return out

func _render_tutorial() -> void:
	if tutorial_canvas == null:
		return
	var avail := _get_unlocked_tutorials()
	tutorial_canvas.visible = true
	tutorial_canvas.configure(self, avail, tutorial_cursor, tutorial_scroll, tutorial_reading, tutorial_read_scroll)
	if not tutorial_reading and not avail.is_empty():
		var row_vis := clampi(tutorial_cursor - tutorial_scroll, 0, 7)
		hand_cursor.visible = true
		hand_cursor.position = Vector2(4, 29 + row_vis * 16)
	else:
		hand_cursor.visible = false

func _bachelorette_heart_icon(love: int) -> String:
	var color := "black"
	if love >= 60000: color = "red"
	elif love >= 50000: color = "orange"
	elif love >= 40000: color = "yellow"
	elif love >= 30000: color = "green"
	elif love >= 20000: color = "blue"
	elif love >= 10000: color = "purple"
	return "res://assets/ui/menu_rom/bachelorette_hearts/heart_%s_2.png" % color

# --- Helpers de desenho customizado -----------------------------------------

class _MapOverlayCanvas extends Control:
	var mode: String = "world"
	var bg_tex: Texture2D = null
	var markers: Array[Dictionary] = []
	var sel_box: Array = []
	var time_data: Dictionary = {}
	var field_ref = null
	var farm_cam: Vector2 = Vector2.ZERO
	var farm_arrows: Dictionary = {}
	var farm_tiles_tex: Texture2D = null
	var farm_crop_textures: Dictionary = {}

	func configure_world(bg: Texture2D, mk: Array[Dictionary], box: Array, t_data: Dictionary = {}) -> void:
		mode = "world"
		bg_tex = bg
		markers = mk
		sel_box = box
		time_data = t_data
		field_ref = null
		queue_redraw()

	func configure_farm(bg: Texture2D, fld, mk: Array[Dictionary], cam: Vector2 = Vector2.ZERO, arrows: Dictionary = {}, tiles_tex: Texture2D = null, crop_texs: Dictionary = {}) -> void:
		mode = "farm"
		bg_tex = bg
		field_ref = fld
		markers = mk
		sel_box = []
		time_data = {}
		farm_cam = cam
		farm_arrows = arrows
		farm_tiles_tex = tiles_tex
		farm_crop_textures = crop_texs
		queue_redraw()

	func _draw_wide_text(pos: Vector2, txt: String, digits_tex: Texture2D) -> void:
		if digits_tex == null:
			return
		var x_cur := pos.x
		for i in range(txt.length()):
			var ch := txt[i]
			var idx := -1
			if ch >= "0" and ch <= "9":
				idx = int(ch)
			elif ch == "x":
				idx = 10
			elif ch == "=":
				idx = 11
			if idx >= 0:
				draw_texture_rect_region(digits_tex, Rect2(x_cur, pos.y, 8, 8), Rect2(idx * 8, 0, 8, 8))
			x_cur += 8.0

	func _draw() -> void:
		if mode == "world":
			if bg_tex != null:
				draw_texture_rect(bg_tex, Rect2(0, 0, 240, 104), false)
			for m in markers:
				var tex: Texture2D = m.get("tex", null)
				if tex != null:
					var sz: Vector2 = m.get("size", Vector2(10, 10))
					var p: Vector2 = m.get("pos", Vector2.ZERO) - sz * 0.5
					draw_texture_rect(tex, Rect2(p, sz), false)
			# Time Window estilo HUD em [152, 80, 240, 104]
			draw_rect(Rect2(152, 80, 88, 24), Color(0.98, 0.94, 0.62, 0.96), true)
			draw_rect(Rect2(152, 80, 88, 24), Color(0.55, 0.45, 0.16, 1.0), false, 1.0)
			var fnt: Font = time_data.get("font", null)
			if fnt != null:
				draw_string(fnt, Vector2(155, 90), String(time_data.get("date_line", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.14, 0.12, 0.08, 1.0))
				draw_string(fnt, Vector2(155, 101), String(time_data.get("time_line", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.14, 0.12, 0.08, 1.0))
			var wtex: Texture2D = time_data.get("weather_tex", null)
			if wtex != null:
				draw_texture_rect(wtex, Rect2(222, 84, 14, 14), false)
			draw_line(Vector2(0, 104), Vector2(240, 104), Color(0.55, 0.48, 0.18, 1.0), 1.0)
		else:
			if bg_tex != null:
				draw_texture_rect(bg_tex, Rect2(-farm_cam.x, -farm_cam.y, 512.0, 352.0), false)
			if field_ref != null and farm_tiles_tex != null:
				var gx0 := 136.0 - farm_cam.x
				var gy0 := 88.0 - farm_cam.y
				for y in range(field_ref.ROWS):
					for x in range(field_ref.COLS):
						var plot: Dictionary = field_ref.plots[y * field_ref.COLS + x]
						var st := int(plot.get("state", 0))
						if st == 0:
							continue
						var is_wat := bool(plot.get("watered", false))
						var r := Rect2(gx0 + x * 8.0, gy0 + y * 8.0, 8.0, 8.0)
						var tile_idx := 0
						match st:
							1: tile_idx = 2 if is_wat else 1
							2: tile_idx = 2
							3: tile_idx = 5
							4: tile_idx = 6
							5: tile_idx = 7
							6: tile_idx = 10
							7, 8, 9: tile_idx = 2 if is_wat else 1
						var src := Rect2(tile_idx * 16, (16 if is_wat else 0) if st == 6 else 0, 16, 16)
						draw_texture_rect_region(farm_tiles_tex, r, src)
						if st in [7, 8, 9]:
							var cid := String(plot.get("crop_id", ""))
							var stg := int(plot.get("stage", 0))
							var key := "%s_%d_%d" % [cid, stg, 1 if st == 9 else 0]
							var ctex: Texture2D = farm_crop_textures.get(key, null)
							if ctex != null:
								var mod := Color(0.55, 0.42, 0.28, 1.0) if st == 9 else Color.WHITE
								draw_texture_rect(ctex, Rect2(r.position + Vector2(0, -4), Vector2(8, 12)), false, mod)
			for m in markers:
				var tex: Texture2D = m.get("tex", null)
				if tex != null:
					var sz: Vector2 = m.get("size", Vector2(14, 14))
					var wp: Vector2 = m.get("world_pos", Vector2.ZERO)
					var dp := (wp * 0.5) - farm_cam - sz * 0.5
					draw_texture_rect(tex, Rect2(dp, sz), false)
			# Setas vermelhas da ROM nas bordas onde ainda há mapa para rolar
			if farm_cam.x > 0.5 and farm_arrows.get("left"):
				draw_texture(farm_arrows["left"], Vector2(2, 76))
			if farm_cam.x < 271.5 and farm_arrows.get("right"):
				draw_texture(farm_arrows["right"], Vector2(229, 76))
			if farm_cam.y > 0.5 and farm_arrows.get("up"):
				draw_texture(farm_arrows["up"], Vector2(116, 2))
			if farm_cam.y < 191.5 and farm_arrows.get("down"):
				draw_texture(farm_arrows["down"], Vector2(116, 149))

class _ReportCanvas extends Control:
	var owner_menu: Node = null
	var tab_idx: int = 0
	var title_str: String = ""
	var scroll_step: int = 0
	var story_ref = null
	var rel_ref = null
	var body: _ReportBody = null
	var content_height: int = 135

	func _ready() -> void:
		body = _ReportBody.new()
		body.name = "ReportBody"
		body.position = Vector2(0, 25)
		body.size = Vector2(240, 135)
		body.clip_contents = true
		body.parent_canvas = self
		add_child(body)

	func configure(menu: Node, t_idx: int, t_str: String, s_step: int, st, rel) -> void:
		owner_menu = menu
		tab_idx = t_idx
		title_str = t_str
		scroll_step = s_step
		story_ref = st
		rel_ref = rel
		content_height = _compute_content_height()
		queue_redraw()
		if body:
			body.queue_redraw()

	func sync_body() -> void:
		queue_redraw()
		if body:
			body.queue_redraw()

	func get_max_scroll() -> int:
		var overflow := maxi(0, content_height - 135)
		return int(ceil(float(overflow) / 16.0))

	func _compute_content_height() -> int:
		match tab_idx:
			0:
				return 172 if (story_ref and story_ref.has_horse) else 156
			1:
				var arr: Array = story_ref.coop.get("chickens", []) if story_ref else []
				return maxi(135, 16 + arr.size() * 22)
			2:
				var arr: Array = story_ref.barn.get("animals", []) if story_ref else []
				var cnt := 0
				for a in arr:
					if String(a.get("species", "")) == "cow":
						cnt += 1
				return maxi(135, 16 + cnt * 22)
			3:
				var arr: Array = story_ref.barn.get("animals", []) if story_ref else []
				var cnt := 0
				for a in arr:
					if String(a.get("species", "")) == "sheep":
						cnt += 1
				return maxi(135, 16 + cnt * 22)
			4:
				return 7 * 48 + 8
			5:
				var days_shown := maxi(2, GameManager.day)
				return 82 + days_shown * 24 + 8
			6:
				return 8 + 6 * 22
		return 135

	func _draw_wide_text(pos: Vector2, txt: String, digits_tex: Texture2D) -> void:
		if digits_tex == null:
			return
		var x_cur := pos.x
		for i in range(txt.length()):
			var ch := txt[i]
			var idx := -1
			if ch >= "0" and ch <= "9":
				idx = int(ch)
			elif ch == "x":
				idx = 10
			elif ch == "=":
				idx = 11
			if idx >= 0:
				draw_texture_rect_region(digits_tex, Rect2(x_cur, pos.y, 8, 8), Rect2(idx * 8, 0, 8, 8))
			x_cur += 8.0

	func _draw() -> void:
		if owner_menu == null:
			return
		var font: Font = owner_menu._ui_font
		var ink := Color(0.14, 0.14, 0.16, 1.0)
		var arr_l: Texture2D = owner_menu._load_tex("res://assets/ui/menu_rom/farm_scroll_arrow/arrow_left.png")
		var arr_r: Texture2D = owner_menu._load_tex("res://assets/ui/menu_rom/farm_scroll_arrow/arrow_right.png")
		var arr_u: Texture2D = owner_menu._load_tex("res://assets/ui/menu_rom/farm_scroll_arrow/arrow_up.png")
		var arr_d: Texture2D = owner_menu._load_tex("res://assets/ui/menu_rom/farm_scroll_arrow/arrow_down.png")
		if arr_l != null:
			draw_texture(arr_l, Vector2(2, 8))
		if arr_r != null:
			draw_texture(arr_r, Vector2(231, 8))
		if font != null:
			draw_string(font, Vector2(16, 16), title_str, HORIZONTAL_ALIGNMENT_CENTER, 208, 11, ink)
		draw_line(Vector2(0, 24), Vector2(240, 24), Color(0.55, 0.48, 0.18, 1.0), 1.0)
		var max_sc := get_max_scroll()
		if scroll_step > 0 and arr_u != null:
			draw_texture(arr_u, Vector2(231, 27))
		if scroll_step < max_sc and arr_d != null:
			draw_texture(arr_d, Vector2(231, 149))

class _ReportBody extends Control:
	var parent_canvas: _ReportCanvas = null

	func _draw_bar(pos: Vector2, sz: Vector2, ratio: float, fill_col: Color) -> void:
		draw_rect(Rect2(pos, sz), Color(0.22, 0.20, 0.16, 1.0), true)
		draw_rect(Rect2(pos + Vector2(1, 1), sz - Vector2(2, 2)), Color(0.92, 0.90, 0.84, 1.0), true)
		var fw := (sz.x - 2.0) * clampf(ratio, 0.0, 1.0)
		if fw > 0.0:
			draw_rect(Rect2(pos + Vector2(1, 1), Vector2(fw, sz.y - 2.0)), fill_col, true)

	func _draw_hearts(pos: Vector2, count: int, max_hearts: int = 10, draw_empty: bool = false) -> void:
		var m = parent_canvas.owner_menu
		var h_full: Texture2D = m._load_tex("res://assets/ui/menu_rom/earnings_icons/heart_small_pink.png")
		var h_empty: Texture2D = m._load_tex("res://assets/ui/menu_rom/earnings_icons/heart_small_empty.png")
		var filled := clampi(count, 0, max_hearts)
		for i in range(max_hearts):
			if i < filled and h_full != null:
				draw_texture(h_full, pos + Vector2(i * 9, 0))
			elif draw_empty and h_empty != null:
				draw_texture(h_empty, pos + Vector2(i * 9, 0))

	func _draw_wide_text(pos: Vector2, txt: String, digits_tex: Texture2D) -> void:
		if digits_tex == null:
			return
		var x_cur := pos.x
		for i in range(txt.length()):
			var ch := txt[i]
			var idx := -1
			if ch >= "0" and ch <= "9":
				idx = int(ch)
			elif ch == "x":
				idx = 10
			elif ch == "=":
				idx = 11
			if idx >= 0:
				draw_texture_rect_region(digits_tex, Rect2(x_cur, pos.y, 8, 8), Rect2(idx * 8, 0, 8, 8))
			x_cur += 8.0

	func _draw() -> void:
		if parent_canvas == null or parent_canvas.owner_menu == null:
			return
		var m = parent_canvas.owner_menu
		var st = parent_canvas.story_ref
		var rel = parent_canvas.rel_ref
		var font: Font = m._ui_font
		var ink := Color(0.14, 0.14, 0.16, 1.0)
		var sy := float(parent_canvas.scroll_step * 16)

		match parent_canvas.tab_idx:
			0: # <FarmName> Property
				var y := 6.0 - sy
				var coin_tex: Texture2D = m._load_tex("res://assets/ui/menu_rom/earnings_icons/icon_gold_bag.png")
				var pete_tex: Texture2D = m._load_tex("res://assets/ui/menu_rom/status_icons/pete_0.png")
				var dog_tex: Texture2D = m._load_tex("res://assets/ui/menu_rom/earnings_icons/icon_dog.png")
				var horse_tex: Texture2D = m._load_tex("res://assets/ui/menu_rom/earnings_icons/icon_horse.png")
				var berry_tex: Texture2D = m._load_tex("res://assets/ui/menu_rom/status_icons/power_berry_0.png")
				if coin_tex != null:
					draw_texture(coin_tex, Vector2(2, y))
				if font != null:
					draw_string(font, Vector2(100, y + 11), "%dG" % GameManager.gold, HORIZONTAL_ALIGNMENT_RIGHT, 92, 11, ink)

				y += 22.0
				if pete_tex != null:
					draw_texture(pete_tex, Vector2(2, y))
				if font != null:
					draw_string(font, Vector2(20, y + 11), GameManager.player_name, HORIZONTAL_ALIGNMENT_LEFT, 96, 11, ink)
				if GameManager.power_berries > 0 and berry_tex != null:
					draw_texture(berry_tex, Vector2(132, y))
					if font != null:
						draw_string(font, Vector2(150, y + 11), "x%d" % GameManager.power_berries, HORIZONTAL_ALIGNMENT_LEFT, 48, 11, ink)

				y += 22.0
				if dog_tex != null:
					draw_texture(dog_tex, Vector2(2, y))
				var dog_name: String = String(st.dog.get("name", "Dog")) if st else "Dog"
				var dog_hearts: int = clampi(int(st.dog.get("friendship", 0)) / 25, 0, 10) if st else 0
				if font != null:
					draw_string(font, Vector2(20, y + 11), dog_name, HORIZONTAL_ALIGNMENT_LEFT, 96, 11, ink)
				_draw_hearts(Vector2(32, y + 16), dog_hearts, 10, false)

				if st and st.has_horse:
					y += 26.0
					if horse_tex != null:
						draw_texture(horse_tex, Vector2(2, y))
					var h_name: String = String(st.horse.get("name", "Horse"))
					var h_hearts: int = clampi(int(st.horse.get("friendship", 0)) / 25, 0, 10)
					if font != null:
						draw_string(font, Vector2(20, y + 11), h_name, HORIZONTAL_ALIGNMENT_LEFT, 96, 11, ink)
					_draw_hearts(Vector2(32, y + 16), h_hearts, 10, false)

				y += 28.0
				var chk_cnt: int = st.coop.get("chickens", []).size() if st else 0
				var cow_cnt := 0
				var shp_cnt := 0
				if st:
					for a in st.barn.get("animals", []):
						if String(a.get("species", "")) == "cow":
							cow_cnt += 1
						elif String(a.get("species", "")) == "sheep":
							shp_cnt += 1
				var feed_cnt: int = int(st.coop.get("stored_bushel_count", 0)) if st else 0
				var fodder_cnt: int = int(st.barn.get("stored_bushel_count", 0)) if st else 0
				var rec_cnt: int = st.recipes.size() if st else 0

				var left_items := [
					["res://assets/ui/menu_rom/earnings_icons/icon_chicken.png", chk_cnt],
					["res://assets/ui/menu_rom/earnings_icons/icon_cow.png", cow_cnt],
					["res://assets/ui/menu_rom/earnings_icons/icon_sheep.png", shp_cnt],
					["res://assets/ui/menu_rom/earnings_icons/icon_recipe_book.png", rec_cnt],
				]
				var right_items := [
					["res://assets/ui/menu_rom/earnings_icons/icon_chicken_feed.png", feed_cnt],
					["res://assets/ui/menu_rom/earnings_icons/icon_animal_fodder.png", fodder_cnt],
					["", -1],
					["res://assets/ui/menu_rom/earnings_icons/icon_lumber.png", GameManager.lumber],
				]
				for i in range(4):
					var ry := y + float(i) * 18.0
					var li: Array = left_items[i]
					var ltex: Texture2D = m._load_tex(String(li[0]))
					if ltex != null:
						draw_texture(ltex, Vector2(32, ry))
					if font != null:
						draw_string(font, Vector2(64, ry + 11), str(li[1]), HORIZONTAL_ALIGNMENT_RIGHT, 24, 11, ink)
					var ri: Array = right_items[i]
					if String(ri[0]) != "":
						var rtex: Texture2D = m._load_tex(String(ri[0]))
						if rtex != null:
							draw_texture(rtex, Vector2(148, ry))
						if font != null:
							draw_string(font, Vector2(180, ry + 11), str(ri[1]), HORIZONTAL_ALIGNMENT_RIGHT, 32, 11, ink)

			1, 2, 3: # List of Chickens / Cattle / Sheep (ROM 0x08064320..0x080645f0)
				var species := ""
				var empty_txt := "No chickens."
				var icon_p := "res://assets/ui/menu_rom/earnings_icons/icon_chicken.png"
				var list_arr: Array = []
				if parent_canvas.tab_idx == 1:
					list_arr = st.coop.get("chickens", []) if st else []
				elif parent_canvas.tab_idx == 2:
					species = "cow"
					empty_txt = "No cows."
					icon_p = "res://assets/ui/menu_rom/earnings_icons/icon_cow.png"
					for a in (st.barn.get("animals", []) if st else []):
						if String(a.get("species", "")) == species:
							list_arr.append(a)
				else:
					species = "sheep"
					empty_txt = "No sheep."
					icon_p = "res://assets/ui/menu_rom/earnings_icons/icon_sheep.png"
					for a in (st.barn.get("animals", []) if st else []):
						if String(a.get("species", "")) == species:
							list_arr.append(a)
				var itex: Texture2D = m._load_tex(icon_p)
				var chick_tex: Texture2D = m._load_tex("res://assets/ui/menu_rom/earnings_icons/icon_chick.png")
				if list_arr.is_empty():
					if itex != null:
						draw_texture(itex, Vector2(10, 10))
					if font != null:
						draw_string(font, Vector2(32, 21), empty_txt, HORIZONTAL_ALIGNMENT_LEFT, 180, 11, ink)
				else:
					for i in range(list_arr.size()):
						var a: Dictionary = list_arr[i]
						var ay := 6.0 + float(i) * 22.0 - sy
						var row_tex := chick_tex if (parent_canvas.tab_idx == 1 and int(a.get("age", 3)) < 3 and chick_tex != null) else itex
						if row_tex != null:
							draw_texture(row_tex, Vector2(8, ay))
						var aname := String(a.get("name", "Animal"))
						var ahearts := clampi(int(a.get("affection", 0)) / 25, 0, 10)
						var st_str := "Sick" if bool(a.get("sick", false)) else ("Unhappy" if bool(a.get("unhappy", false)) else "Healthy")
						if font != null:
							draw_string(font, Vector2(28, ay + 10), aname, HORIZONTAL_ALIGNMENT_LEFT, 68, 11, ink)
							draw_string(font, Vector2(180, ay + 10), st_str, HORIZONTAL_ALIGNMENT_RIGHT, 48, 11, ink)
						_draw_hearts(Vector2(96, ay + 4), ahearts, 10, false)

			4: # Harvest Sprites
				var sp_icons := {
					"staid": "sprite_blue_0.png",
					"nappy": "sprite_orange_0.png",
					"bold": "sprite_purple_0.png",
					"chef": "sprite_red_0.png",
					"hoggy": "sprite_yellow_0.png",
					"timid": "sprite_green_0.png",
					"aqua": "sprite_aqua_0.png",
				}
				var order := ["staid", "nappy", "bold", "chef", "hoggy", "timid", "aqua"]
				var t_water: Texture2D = m._load_tex("res://assets/ui/menu_rom/earnings_icons/task_water.png")
				var t_harv: Texture2D = m._load_tex("res://assets/ui/menu_rom/earnings_icons/task_harvest.png")
				var t_anim: Texture2D = m._load_tex("res://assets/ui/menu_rom/earnings_icons/task_animals.png")
				for i in range(order.size()):
					var sp_id: String = order[i]
					var by := 4.0 + float(i) * 48.0 - sy
					var sp_tex: Texture2D = m._load_tex("res://assets/ui/menu_rom/status_icons/" + sp_icons.get(sp_id, "sprite_red_0.png"))
					if sp_tex != null:
						draw_texture(sp_tex, Vector2(8, by))
					var e: Dictionary = rel.ensure_npc(sp_id) if rel else {}
					var fr := int(e.get("friendship", 50))
					var hearts := clampi(fr / 25, 0, 10)
					var wdl := int(e.get("work_days_left", 0))
					var texps: Array = e.get("task_exp", [0, 0, 0])
					if font != null:
						draw_string(font, Vector2(26, by + 11), sp_id.capitalize(), HORIZONTAL_ALIGNMENT_LEFT, 100, 11, ink)
						draw_string(font, Vector2(138, by + 26), "work", HORIZONTAL_ALIGNMENT_LEFT, 80, 11, ink)
						draw_string(font, Vector2(138, by + 40), ("%dd" % wdl) if wdl > 0 else "N/A", HORIZONTAL_ALIGNMENT_LEFT, 80, 11, ink)
					_draw_hearts(Vector2(36, by + 14), hearts, 10, false)
					var task_icons := [t_water, t_harv, t_anim]
					var bar_cols := [Color(0.24, 0.56, 0.92, 1.0), Color(0.22, 0.72, 0.28, 1.0), Color(0.86, 0.52, 0.20, 1.0)]
					for ti in range(3):
						var ty := by + 23.0 + float(ti) * 8.0
						if task_icons[ti] != null:
							draw_texture(task_icons[ti], Vector2(26, ty - 1.0))
						var val := float(texps[ti]) / 255.0 if ti < texps.size() else 0.0
						_draw_bar(Vector2(38, ty), Vector2(82, 6), val, bar_cols[ti])

			5: # Earnings Report (coordenadas e tiles exatos de 0x0806644c..0x080681c6)
				var s_name: String = String(m.SEASON_NAMES[clampi(GameManager.season, 0, 3)])
				var s_inc := int(st.season_income) if st else 0
				var s_exp := int(st.season_expenses) if st else 0
				var bag_tex: Texture2D = m._load_tex("res://assets/ui/menu_rom/earnings_icons/icon_gold_bag.png")
				var digits_tex: Texture2D = m._load_tex("res://assets/ui/menu_rom/earnings_icons/earnings_digits.png")
				var bars_tex: Texture2D = m._load_tex("res://assets/ui/menu_rom/earnings_icons/earnings_bars.png")
				var cap_tex: Texture2D = m._load_tex("res://assets/ui/menu_rom/earnings_icons/earnings_bar_cap.png")
				var y0 := 4.0 - sy
				if font != null:
					draw_string(font, Vector2(40, y0 + 11), "%d" % GameManager.year, HORIZONTAL_ALIGNMENT_RIGHT, 14, 11, ink)
					draw_string(font, Vector2(56, y0 + 11), "Year", HORIZONTAL_ALIGNMENT_LEFT, 40, 11, ink)
					draw_string(font, Vector2(104, y0 + 11), s_name, HORIZONTAL_ALIGNMENT_LEFT, 60, 11, ink)
					draw_string(font, Vector2(40, y0 + 27), "+", HORIZONTAL_ALIGNMENT_LEFT, 16, 11, ink)
					draw_string(font, Vector2(92, y0 + 27), "%d" % s_inc, HORIZONTAL_ALIGNMENT_RIGHT, 116, 11, ink)
					draw_string(font, Vector2(216, y0 + 27), "G", HORIZONTAL_ALIGNMENT_LEFT, 16, 11, ink)
					draw_string(font, Vector2(40, y0 + 43), "-", HORIZONTAL_ALIGNMENT_LEFT, 16, 11, ink)
					draw_string(font, Vector2(92, y0 + 43), "%d" % s_exp, HORIZONTAL_ALIGNMENT_RIGHT, 116, 11, ink)
					draw_string(font, Vector2(216, y0 + 43), "G", HORIZONTAL_ALIGNMENT_LEFT, 16, 11, ink)

				var ledger: Array = st.daily_ledger if st else []
				var max_v := 10000
				for row in ledger:
					if row is Dictionary:
						max_v = maxi(max_v, maxi(int(row.get("income", 0)), int(row.get("expense", 0))))
				var scale_v := 10000
				while scale_v < max_v:
					scale_v *= 10

				if bag_tex != null:
					draw_texture(bag_tex, Vector2(16, y0 + 52))
				_draw_wide_text(Vector2(32, y0 + 60), "=%d" % scale_v, digits_tex)
				if font != null:
					draw_string(font, Vector2(84, y0 + 68), "Income", HORIZONTAL_ALIGNMENT_LEFT, 56, 11, ink)
					draw_string(font, Vector2(148, y0 + 68), "Expenses", HORIZONTAL_ALIGNMENT_LEFT, 64, 11, ink)

				var days_shown := maxi(2, GameManager.day)
				for idx in range(days_shown):
					var d := days_shown - idx
					var ry := y0 + 78.0 + float(idx) * 24.0
					var d_inc := 0
					var d_exp := 0
					if d - 1 < ledger.size() and ledger[d - 1] is Dictionary:
						d_inc = int(ledger[d - 1].get("income", 0))
						d_exp = int(ledger[d - 1].get("expense", 0))
					if font != null:
						draw_string(font, Vector2(20, ry + 13), "%2d" % d, HORIZONTAL_ALIGNMENT_RIGHT, 20, 11, ink)
						draw_string(font, Vector2(40, ry + 13), "D", HORIZONTAL_ALIGNMENT_LEFT, 16, 11, ink)
					if bag_tex != null:
						draw_texture(bag_tex, Vector2(64, ry))
						draw_texture(bag_tex, Vector2(208, ry))
					var inc_mult: int = d_inc / scale_v
					var exp_mult: int = d_exp / scale_v
					if inc_mult > 0:
						_draw_wide_text(Vector2(80, ry + 6), "x%d" % inc_mult, digits_tex)
					if exp_mult > 0:
						var em_str := "x%d" % exp_mult
						_draw_wide_text(Vector2(208.0 - float(em_str.length() * 8), ry + 6), em_str, digits_tex)

					var bar_y := ry + 16.0
					if bars_tex != null:
						# Base da barra (20 tiles de 8x8 = 160px de x=64..224)
						for ti in range(20):
							draw_texture_rect_region(bars_tex, Rect2(64 + ti * 8, bar_y, 8, 8), Rect2(0, 0, 8, 8))
						# Income cresce do centro (144) para a esquerda (64)
						var ipx: int = int(((d_inc % scale_v) * 80) / scale_v)
						if ipx == 0 and inc_mult > 0:
							ipx = 80
						var full_i: int = ipx / 8
						var rem_i: int = ipx % 8
						for k in range(full_i):
							draw_texture_rect_region(bars_tex, Rect2(144 - (k + 1) * 8, bar_y, 8, 8), Rect2(8 * 8, 0, 8, 8))
						if rem_i > 0 and full_i < 10:
							draw_texture_rect_region(bars_tex, Rect2(144 - ipx, bar_y, rem_i, 8), Rect2(8 * 8 + (8 - rem_i), 0, rem_i, 8))
						# Expenses cresce do centro (144) para a direita (224)
						var epx: int = int(((d_exp % scale_v) * 80) / scale_v)
						if epx == 0 and exp_mult > 0:
							epx = 80
						var full_e: int = epx / 8
						var rem_e: int = epx % 8
						for k in range(full_e):
							draw_texture_rect_region(bars_tex, Rect2(144 + k * 8, bar_y, 8, 8), Rect2(8 * 8, 0, 8, 8))
						if rem_e > 0 and full_e < 10:
							draw_texture_rect_region(bars_tex, Rect2(144 + full_e * 8, bar_y, 8, 8), Rect2(rem_e * 8, 0, 8, 8))
					if cap_tex != null:
						draw_texture(cap_tex, Vector2(64, bar_y))
						draw_texture(cap_tex, Vector2(224, bar_y))

			6: # Tool Level List (ROM 0x08068344..0x08069c00)
				var t_list: Array = st.tool_levels if st else []
				var bar_cols := [
					Color(0.24, 0.56, 0.92, 1.0),
					Color(0.22, 0.72, 0.28, 1.0),
					Color(0.88, 0.70, 0.18, 1.0),
					Color(0.68, 0.34, 0.86, 1.0),
					Color(0.90, 0.36, 0.24, 1.0),
					Color(0.90, 0.36, 0.24, 1.0),
				]
				var tier_cols := [
					Color(0.76, 0.45, 0.20, 1.0), # Copper > 5999
					Color(0.74, 0.78, 0.84, 1.0), # Silver > 17999
					Color(0.94, 0.80, 0.20, 1.0), # Gold > 35999
					Color(0.35, 0.76, 0.96, 1.0), # Mystrile == 65535
				]
				var thresholds := [5999, 17999, 35999, 65534]
				for i in range(m.TOOL_IDS.size()):
					var tid: String = m.TOOL_IDS[i]
					var def: Dictionary = GameManager.get_item_def(tid)
					var icon_id := int(def.get("icon_id", 0))
					var t_tex: Texture2D = m._load_tex(GameManager.get_item_icon_path(icon_id))
					var lv := 0
					var exp_val := 0
					for t in t_list:
						if String(t.get("id", "")) == tid:
							lv = clampi(int(t.get("level", 0)), 0, 5)
							exp_val = int(t.get("exp", 0))
							break
					var ry := 6.0 + float(i) * 22.0 - sy
					if t_tex != null:
						draw_texture(t_tex, Vector2(10, ry))
					var pct := int(round(clampf(float(exp_val) / 65535.0, 0.0, 1.0) * 100.0))
					if font != null:
						draw_string(font, Vector2(30, ry + 9), tid, HORIZONTAL_ALIGNMENT_LEFT, 68, 11, ink)
						draw_string(font, Vector2(180, ry + 9), "%d%%" % pct, HORIZONTAL_ALIGNMENT_RIGHT, 38, 11, ink)
					_draw_bar(Vector2(96, ry + 3), Vector2(84, 6), float(exp_val) / 65535.0, bar_cols[lv])
					for ti in range(4):
						if exp_val > thresholds[ti]:
							draw_rect(Rect2(40 + ti * 8, ry + 12, 6, 5), tier_cols[ti], true)
							draw_rect(Rect2(40 + ti * 8, ry + 12, 6, 5), ink, false, 1.0)

class _TutorialCanvas extends Control:
	var owner_menu: Node = null
	var topics: Array = []
	var cursor_idx: int = 0
	var scroll_idx: int = 0
	var is_reading: bool = false
	var read_scroll: int = 0

	func configure(menu: Node, t_arr: Array, c_i: int, s_i: int, reading: bool, r_scroll: int) -> void:
		owner_menu = menu
		topics = t_arr
		cursor_idx = c_i
		scroll_idx = s_i
		is_reading = reading
		read_scroll = r_scroll
		queue_redraw()

	func _draw() -> void:
		if owner_menu == null:
			return
		var font: Font = owner_menu._ui_font
		var ink := Color(0.14, 0.14, 0.16, 1.0)
		var arr_u: Texture2D = owner_menu._load_tex("res://assets/ui/menu_rom/farm_scroll_arrow/arrow_up.png")
		var arr_d: Texture2D = owner_menu._load_tex("res://assets/ui/menu_rom/farm_scroll_arrow/arrow_down.png")

		if not is_reading:
			if font != null:
				draw_string(font, Vector2(16, 16), "Tutorial", HORIZONTAL_ALIGNMENT_CENTER, 208, 11, ink)
			draw_line(Vector2(0, 24), Vector2(240, 24), Color(0.55, 0.48, 0.18, 1.0), 1.0)
			var end_i := mini(topics.size(), scroll_idx + 8)
			for i in range(scroll_idx, end_i):
				var row_i := i - scroll_idx
				var t: Dictionary = topics[i]
				var ry := 28.0 + float(row_i) * 16.0
				if font != null:
					draw_string(font, Vector2(22, ry + 11), String(t.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, 200, 11, ink)
			if scroll_idx > 0 and arr_u != null:
				draw_texture(arr_u, Vector2(231, 27))
			if end_i < topics.size() and arr_d != null:
				draw_texture(arr_d, Vector2(231, 149))
		else:
			if topics.is_empty():
				return
			var t: Dictionary = topics[clampi(cursor_idx, 0, topics.size() - 1)]
			var title_s := String(t.get("title", ""))
			var tlines: Array = t.get("lines", [])
			if font != null:
				draw_string(font, Vector2(12, 16), title_s, HORIZONTAL_ALIGNMENT_CENTER, 216, 11, ink)
			draw_line(Vector2(0, 24), Vector2(240, 24), Color(0.55, 0.48, 0.18, 1.0), 1.0)
			var end_l := mini(tlines.size(), read_scroll + 9)
			for i in range(read_scroll, end_l):
				var row_l := i - read_scroll
				var ry := 28.0 + float(row_l) * 14.0
				if font != null:
					draw_string(font, Vector2(12, ry + 10), String(tlines[i]), HORIZONTAL_ALIGNMENT_LEFT, 212, 11, ink)
			if read_scroll > 0 and arr_u != null:
				draw_texture(arr_u, Vector2(231, 27))
			if end_l < tlines.size() and arr_d != null:
				draw_texture(arr_d, Vector2(231, 149))
