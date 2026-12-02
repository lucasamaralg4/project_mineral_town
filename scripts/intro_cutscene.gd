extends Control

## IntroCutscene - Tela Titulo -> Criacao de Personagem -> Prologo da Infancia -> Chegada na Fazenda (Mayor Thomas)
## Baseado nos enderecos confirmados da ROM:
## - 0x0805f5f4..0x0805fc8c (Prologo + 20 quadros 0x080fb1e4)
## - 0x080fb234..0x080fb815 (falas do Prologo)
## - 0x379fc8..0x37a2ef (chegada na fazenda com Mayor Thomas)

enum State { TITLE, LOAD_SELECT, NAMING, PROLOGUE, ARRIVAL, ARRIVAL_CHOICE, DONE }

const SEASONS := ["Spring", "Summer", "Fall", "Winter"]

var state: State = State.TITLE
var title_cursor: int = 0 # 0: New Game, 1: Continue
var load_slot_cursor: int = 1
var load_row: int = 1 # 1: Data 1/2, 2: Buttons, 3: Clock, 4: Face, 5: Name
var load_confirming: bool = false
var load_confirm_cursor: int = 0 # 0: Yes, 1: No

# Dados do Novo Jogo (grade exata da ROM 0x080E89B6..0x080E8A51 + 0x080E8BFC)
# Codigos especiais: 0xB6=nota musical, 0xB7=a-trema, 0xA5=ponto medio,
# 0xA2=abre aspas JP, 0xA3=fecha aspas JP, 0xB1=coracao, 0xB2=estrela vazia, 0xB3=estrela cheia, 0xB4=feminino
const KBD_ROWS := [
	[0x41,0x42,0x43,0x44,0x45,0x46,0x47,0x48,0x49,0x4A,0x4B,0x4C,0x4D,0x4E,0x4F],
	[0x50,0x51,0x52,0x53,0x54,0x55,0x56,0x57,0x58,0x59,0x5A,0x6F,0xB6,0xB7,0x25],
	[0x61,0x62,0x63,0x64,0x65,0x66,0x67,0x68,0x69,0x6A,0x6B,0x6C,0x6D,0x6E,0x6F],
	[0x70,0x71,0x72,0x73,0x74,0x75,0x76,0x77,0x78,0x79,0x7A,0x27,0x2E,0xA5,0x2A],
	[0x30,0x31,0x32,0x33,0x34,0x35,0x36,0x37,0x38,0x39,0x2B,0x2D,0x78,0x7E,0x2F],
	[0x3C,0x3E,0x28,0x29,0xA2,0xA3,0x26,0x21,0x3F,0xB1,0xB2,0xB3,0xB4,0x20,0x20]
]
var setup_step: int = 0 # 0: Your name, 1: Your birthday, 2: Farm name, 3: Dog's name, 4: Is this OK?
var naming_row: int = 0
var editing_text: bool = true
var confirming_setup: bool = false
var confirm_cursor: int = 0 # 0: Yes, 1: No
var bday_focus: int = 0 # mantido para compatibilidade
var bday_cursor_row: int = 0 # 0: Estacoes, 1..5: Dias 1..30
var bday_cursor_col: int = 0 # 0..3 na linha 0, 0..6 nas linhas 1..5
var kbd_row: int = 0 # 0..5: grade, 6: End (0x080E8BFC)
var kbd_col: int = 0
var player_name: String = ""
var bday_season: int = 0
var bday_day: int = 1
var farm_name: String = ""
var dog_name: String = ""

# Roteiro extraido de intro_script.json
var prologue_steps: Array = []
var arrival_steps: Array = []
var step_idx: int = 0
var choice_cursor: int = 0 # 0: Yes, 1: No

var _ui_font: Font = null
var _bg_rect: TextureRect = null
var _farm_container: SubViewportContainer = null
var _farm_viewport: SubViewport = null
var _thomas_sprite: Sprite2D = null
var _pete_node: Node = null
var _fade_rect: ColorRect = null
var _arrival_anim_phase: int = 0
var _thomas_anim_t: float = 0.0
var _story_faded_step: int = -1
var _panel: NinePatchRect = null
var _naming_bg: TextureRect = null
var _title_box: Control = null
var _naming_box: Control = null
var _choice_box: NinePatchRect = null
var _choice_layer: CanvasLayer = null
var _choice_hand: TextureRect = null
var _hand_cursor: TextureRect = null
var _hand_frames: Array[Texture2D] = []
var _hand_timer: float = 0.0
var _silent_timer: float = 0.0
var _title_phase: int = 0 # 0: Natsume splash, 1: Hill panning, 2: Title menu ready
var _title_timer: float = 0.0
var _hill_scroll_x: float = 240.0
var _title_anim_t: float = 0.0
var _tex_cache: Dictionary = {}

func _ready() -> void:
	_ui_font = load("res://assets/fonts/lanapixel.ttf")
	_load_intro_script()
	_build_ui()

	var hud = get_node_or_null("/root/HUD")
	if hud:
		hud.visible = false
	var gm = get_node_or_null("/root/GameManager")
	if gm:
		gm.in_cutscene = true
		gm.time_frozen = true

	var dlg = get_node_or_null("/root/DialogueBox")
	if dlg and not dlg.finished.is_connected(_on_dialogue_finished):
		dlg.finished.connect(_on_dialogue_finished)

	_enter_title()

func _exit_tree() -> void:
	var dlg = get_node_or_null("/root/DialogueBox")
	if dlg:
		dlg.mute_sfx = false
		dlg.compact_mode = false
		dlg.box_alpha = 1.0
		if dlg.finished.is_connected(_on_dialogue_finished):
			dlg.finished.disconnect(_on_dialogue_finished)
	var hud = get_node_or_null("/root/HUD")
	if hud:
		hud.visible = true
	var gm = get_node_or_null("/root/GameManager")
	if gm:
		gm.in_cutscene = false
		gm.time_frozen = false

func _load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path)
	else:
		var ap := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(ap):
			var img := Image.load_from_file(ap)
			if img != null:
				tex = ImageTexture.create_from_image(img)
	_tex_cache[path] = tex
	return tex

func _load_intro_script() -> void:
	var p := ProjectSettings.globalize_path("res://data/intro_script.json")
	if not FileAccess.file_exists(p):
		return
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		prologue_steps = parsed.get("prologue", [])
		arrival_steps = parsed.get("arrival", [])

func _build_ui() -> void:
	custom_minimum_size = Vector2(240, 160)

	var black_bg := ColorRect.new()
	black_bg.color = Color.BLACK
	black_bg.size = Vector2(240, 160)
	add_child(black_bg)

	_bg_rect = TextureRect.new()
	_bg_rect.position = Vector2(0, 0)
	_bg_rect.size = Vector2(240, 160)
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(_bg_rect)

	_farm_container = SubViewportContainer.new()
	_farm_container.position = Vector2(0, 0)
	_farm_container.size = Vector2(240, 160)
	_farm_container.stretch = true
	_farm_container.visible = false
	_farm_viewport = SubViewport.new()
	_farm_viewport.size = Vector2i(240, 160)
	_farm_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_farm_container.add_child(_farm_viewport)
	add_child(_farm_container)

	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.size = Vector2(240, 160)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.z_index = 15
	add_child(_fade_rect)

	_title_box = _TitleOverlay.new()
	_title_box.owner_cutscene = self
	_title_box.size = Vector2(240, 160)
	add_child(_title_box)

	_naming_bg = TextureRect.new()
	_naming_bg.texture = _load_tex("res://assets/ui/naming_rom/bg_tile.png")
	_naming_bg.position = Vector2(0, 0)
	_naming_bg.size = Vector2(240, 160)
	_naming_bg.stretch_mode = TextureRect.STRETCH_TILE
	_naming_bg.visible = false
	add_child(_naming_bg)

	var box_tex: Texture2D = _load_tex("res://assets/ui/naming_rom/panel_9patch.png")
	_panel = NinePatchRect.new()
	_panel.texture = null
	_panel.position = Vector2(0, 0)
	_panel.size = Vector2(240, 160)
	_panel.visible = false
	add_child(_panel)

	_naming_box = _NamingOverlay.new()
	_naming_box.owner_cutscene = self
	_naming_box.size = Vector2(240, 160)
	_panel.add_child(_naming_box)

	_choice_layer = CanvasLayer.new()
	_choice_layer.layer = 20
	add_child(_choice_layer)

	_choice_box = NinePatchRect.new()
	_choice_box.texture = box_tex
	_choice_box.position = Vector2(156, 26)
	_choice_box.size = Vector2(72, 42)
	_choice_box.patch_margin_left = 8
	_choice_box.patch_margin_top = 8
	_choice_box.patch_margin_right = 8
	_choice_box.patch_margin_bottom = 8
	_choice_box.visible = false
	var ch_draw := _ChoiceOverlay.new()
	ch_draw.owner_cutscene = self
	ch_draw.size = Vector2(72, 42)
	_choice_box.add_child(ch_draw)
	_choice_layer.add_child(_choice_box)

	for f in range(3):
		var htex := _load_tex("res://assets/ui/cursor/hand_cursor_f%d.png" % f)
		if htex != null:
			_hand_frames.append(htex)
	_hand_cursor = TextureRect.new()
	_hand_cursor.stretch_mode = TextureRect.STRETCH_KEEP
	_hand_cursor.z_index = 20
	if not _hand_frames.is_empty():
		_hand_cursor.texture = _hand_frames[0]
	add_child(_hand_cursor)

	_choice_hand = TextureRect.new()
	_choice_hand.stretch_mode = TextureRect.STRETCH_KEEP
	_choice_hand.position = Vector2(6, 7)
	if not _hand_frames.is_empty():
		_choice_hand.texture = _hand_frames[0]
	_choice_box.add_child(_choice_hand)

func _process(delta: float) -> void:
	if not _hand_frames.is_empty() and _hand_cursor.visible:
		_hand_timer += delta * 6.0
		_hand_cursor.texture = _hand_frames[int(_hand_timer) % _hand_frames.size()]
	if state == State.TITLE or state == State.LOAD_SELECT:
		_title_anim_t += delta
		if state == State.TITLE and _title_phase == 0:
			_title_timer += delta
			if _title_timer >= 1.3:
				_title_phase = 1
				_title_timer = 0.0
				_hill_scroll_x = 240.0
		elif state == State.TITLE and _title_phase == 1:
			_hill_scroll_x = maxf(0.0, _hill_scroll_x - delta * 68.0)
			if _hill_scroll_x <= 0.0:
				_title_phase = 2
				_refresh_ui()
		_title_box.queue_redraw()
	if state == State.PROLOGUE and _silent_timer > 0.0:
		_silent_timer -= delta
		if _silent_timer <= 0.0:
			_silent_timer = 0.0
			step_idx += 1
			_show_current_prologue()
	elif state == State.ARRIVAL and _arrival_anim_phase > 0 and _thomas_sprite != null:
		_thomas_anim_t += delta * 6.0
		if _arrival_anim_phase == 1:
			_thomas_sprite.position.y = move_toward(_thomas_sprite.position.y, 171.0, delta * 72.0)
			var walk_down := [4, 0, 5, 0]
			_thomas_sprite.frame = walk_down[int(_thomas_anim_t) % walk_down.size()]
			if _thomas_sprite.position.y >= 171.0:
				_arrival_anim_phase = 2
		elif _arrival_anim_phase == 2:
			_thomas_sprite.position.x = move_toward(_thomas_sprite.position.x, 330.0, delta * 64.0)
			var walk_left := [8, 2, 9, 2]
			_thomas_sprite.frame = walk_left[int(_thomas_anim_t) % walk_left.size()]
			if _thomas_sprite.position.x <= 330.0:
				_arrival_anim_phase = 0
				_thomas_sprite.frame = 2 # idle_left
				if _pete_node != null:
					if "current_facing" in _pete_node:
						_pete_node.current_facing = _pete_node.Facing.RIGHT
					if _pete_node.has_method("set_anim"):
						_pete_node.set_anim("idle_right")
				_show_current_arrival()

func _has_any_save() -> bool:
	var ss = get_node_or_null("/root/SaveSystem")
	return ss != null and (ss.has_save(1) or ss.has_save(2))

func _enter_title() -> void:
	state = State.TITLE
	_title_phase = 0
	_title_timer = 0.0
	_hill_scroll_x = 240.0
	title_cursor = 1 if _has_any_save() else 0
	_bg_rect.texture = null
	_bg_rect.visible = true
	_farm_container.visible = false
	_title_box.visible = true
	_panel.visible = false
	_choice_box.visible = false
	var am = get_node_or_null("/root/AudioManager")
	if am:
		am.play_bgm("title", true)
	_refresh_ui()

func _refresh_ui() -> void:
	_title_box.visible = (state == State.TITLE)
	_naming_bg.visible = (state == State.NAMING)
	_panel.visible = (state == State.NAMING or state == State.LOAD_SELECT)
	_choice_box.visible = (state == State.ARRIVAL_CHOICE)
	_title_box.queue_redraw()
	_naming_box.queue_redraw()
	if _choice_box.get_child_count() > 0:
		_choice_box.get_child(0).queue_redraw()

	match state:
		State.TITLE:
			_hand_cursor.visible = (_title_phase == 2)
			_hand_cursor.position = Vector2(72, 102 + title_cursor * 16)
		State.LOAD_SELECT:
			_hand_cursor.visible = false
		State.NAMING:
			_hand_cursor.visible = false
		State.ARRIVAL_CHOICE:
			_hand_cursor.visible = false
			if _choice_hand != null:
				_choice_hand.position = Vector2(6, 7 + choice_cursor * 16)
		_:
			_hand_cursor.visible = false

func _current_naming_value() -> String:
	if setup_step == 0:
		return player_name
	elif setup_step == 2:
		return farm_name
	elif setup_step == 3:
		return dog_name
	return ""

func _append_naming_char(ch: String) -> void:
	if setup_step == 0 and player_name.length() < 12:
		player_name += ch
	elif setup_step == 2 and farm_name.length() < 12:
		farm_name += ch
	elif setup_step == 3 and dog_name.length() < 12:
		dog_name += ch

func _backspace_naming_char() -> void:
	if setup_step == 0 and player_name.length() > 0:
		player_name = player_name.substr(0, player_name.length() - 1)
	elif setup_step == 2 and farm_name.length() > 0:
		farm_name = farm_name.substr(0, farm_name.length() - 1)
	elif setup_step == 3 and dog_name.length() > 0:
		dog_name = dog_name.substr(0, dog_name.length() - 1)

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key: int = event.keycode

	if state == State.PROLOGUE and _silent_timer > 0.0:
		if key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_Z or key == KEY_SPACE:
			_silent_timer = 0.0
			step_idx += 1
			_show_current_prologue()
		return

	if state == State.NAMING:
		var am = get_node_or_null("/root/AudioManager")
		if confirming_setup or setup_step == 4:
			if key in [KEY_A, KEY_LEFT, KEY_D, KEY_RIGHT, KEY_W, KEY_UP, KEY_S, KEY_DOWN]:
				confirm_cursor = 1 - confirm_cursor
				if am: am.play_sfx("cursor")
				_refresh_ui()
			elif key in [KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				if am: am.play_sfx("select")
				if confirm_cursor == 0:
					confirming_setup = false
					if setup_step == 4:
						_start_arrival(0)
					else:
						setup_step += 1
						editing_text = (setup_step in [0, 2, 3])
						bday_cursor_row = 0
						bday_cursor_col = bday_season
						kbd_row = 0
						kbd_col = 0
						_refresh_ui()
				else:
					confirming_setup = false
					if setup_step == 4:
						setup_step = 0
						editing_text = true
						kbd_row = 0
						kbd_col = 0
					_refresh_ui()
			elif key == KEY_X or key == KEY_ESCAPE:
				if am: am.play_sfx("cancel")
				confirming_setup = false
				_refresh_ui()
			get_viewport().set_input_as_handled()
			return

		# Passo 1: Your birthday (calendario 0x0806DB38 + 0x0806DEC0)
		if setup_step == 1:
			if key in [KEY_A, KEY_LEFT]:
				if bday_cursor_row == 0:
					bday_cursor_col = posmod(bday_cursor_col - 1, 4)
				else:
					var max_c := 1 if bday_cursor_row == 5 else 6
					bday_cursor_col = posmod(bday_cursor_col - 1, max_c + 1)
				if am: am.play_sfx("cursor")
				_refresh_ui()
			elif key in [KEY_D, KEY_RIGHT]:
				if bday_cursor_row == 0:
					bday_cursor_col = posmod(bday_cursor_col + 1, 4)
				else:
					var max_c := 1 if bday_cursor_row == 5 else 6
					bday_cursor_col = posmod(bday_cursor_col + 1, max_c + 1)
				if am: am.play_sfx("cursor")
				_refresh_ui()
			elif key in [KEY_W, KEY_UP]:
				if bday_cursor_row == 0:
					bday_cursor_row = 5 if bday_cursor_col <= 1 else 4
					if bday_cursor_row == 4:
						bday_cursor_col = mini(bday_cursor_col * 2, 6)
				elif bday_cursor_row == 1:
					bday_cursor_row = 0
					bday_cursor_col = mini(bday_cursor_col / 2, 3)
				else:
					bday_cursor_row -= 1
				if am: am.play_sfx("cursor")
				_refresh_ui()
			elif key in [KEY_S, KEY_DOWN]:
				if bday_cursor_row == 0:
					bday_cursor_row = 1
					bday_cursor_col = mini(bday_cursor_col * 2, 6)
				elif bday_cursor_row == 5 or (bday_cursor_row == 4 and bday_cursor_col > 1):
					bday_cursor_row = 0
					bday_cursor_col = mini(bday_cursor_col / 2, 3)
				else:
					bday_cursor_row += 1
				if am: am.play_sfx("cursor")
				_refresh_ui()
			elif key in [KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				if bday_cursor_row == 0:
					bday_season = bday_cursor_col
					if am: am.play_sfx("select")
				else:
					bday_day = (bday_cursor_row - 1) * 7 + bday_cursor_col + 1
					confirming_setup = true
					confirm_cursor = 0
					if am: am.play_sfx("select")
				_refresh_ui()
			elif key == KEY_X or key == KEY_ESCAPE:
				setup_step = 0
				editing_text = true
				if am: am.play_sfx("cancel")
				_refresh_ui()
			get_viewport().set_input_as_handled()
			return

		# Passos 0, 2, 3: Tela de Naming da ROM (0x08005CDC)
		if key == KEY_UP:
			kbd_row = posmod(kbd_row - 1, 7)
			if am: am.play_sfx("cursor")
			_refresh_ui()
		elif key == KEY_DOWN:
			kbd_row = posmod(kbd_row + 1, 7)
			if am: am.play_sfx("cursor")
			_refresh_ui()
		elif key == KEY_LEFT:
			if kbd_row < 6:
				kbd_col = posmod(kbd_col - 1, 15)
			if am: am.play_sfx("cursor")
			_refresh_ui()
		elif key == KEY_RIGHT:
			if kbd_row < 6:
				kbd_col = posmod(kbd_col + 1, 15)
			if am: am.play_sfx("cursor")
			_refresh_ui()
		elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_Z:
			if kbd_row == 6:
				if _current_naming_value().strip_edges() != "":
					confirming_setup = true
					confirm_cursor = 0
					if am: am.play_sfx("select")
				else:
					if am: am.play_sfx("cancel")
			else:
				var code: int = KBD_ROWS[kbd_row][kbd_col]
				if code >= 32 and code < 127:
					_append_naming_char(char(code))
				else:
					_append_naming_char("?")
				if am: am.play_sfx("select")
			_refresh_ui()
		elif key == KEY_X or key == KEY_BACKSPACE:
			_backspace_naming_char()
			if am: am.play_sfx("cancel")
			_refresh_ui()
		elif key == KEY_ESCAPE:
			if setup_step == 0:
				state = State.TITLE
			else:
				setup_step -= 1
				editing_text = (setup_step in [0, 2, 3])
				if setup_step == 1:
					bday_cursor_row = 0
					bday_cursor_col = bday_season
			if am: am.play_sfx("cancel")
			_refresh_ui()
		elif event.unicode >= 32 and event.unicode < 127:
			_append_naming_char(char(event.unicode))
			_refresh_ui()
		get_viewport().set_input_as_handled()
		return

	match state:
		State.TITLE:
			if _title_phase < 2:
				if key in [KEY_ENTER, KEY_KP_ENTER, KEY_Z, KEY_SPACE]:
					_title_phase = 2
					_hill_scroll_x = 0.0
					_refresh_ui()
				return
			if key in [KEY_W, KEY_UP, KEY_S, KEY_DOWN]:
				if _has_any_save():
					title_cursor = 1 - title_cursor
					get_node_or_null("/root/AudioManager").play_sfx("cursor")
					_refresh_ui()
			elif key in [KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				get_node_or_null("/root/AudioManager").play_sfx("select")
				if title_cursor == 0:
					state = State.NAMING
					setup_step = 0
					player_name = ""
					farm_name = ""
					dog_name = ""
					bday_season = 0
					bday_day = 1
					bday_focus = 0
					editing_text = true
					confirming_setup = false
					confirm_cursor = 0
					kbd_row = 0
					kbd_col = 0
					_refresh_ui()
				else:
					state = State.LOAD_SELECT
					var ss = get_node_or_null("/root/SaveSystem")
					load_row = 1
					load_slot_cursor = 1 if (ss and ss.has_save(1)) else 2
					load_confirming = false
					load_confirm_cursor = 0
					_refresh_ui()
			get_viewport().set_input_as_handled()

		State.LOAD_SELECT:
			var am = get_node_or_null("/root/AudioManager")
			var gm = get_node_or_null("/root/GameManager")
			if load_confirming:
				if key in [KEY_W, KEY_UP, KEY_S, KEY_DOWN, KEY_A, KEY_LEFT, KEY_D, KEY_RIGHT]:
					load_confirm_cursor = 1 - load_confirm_cursor
					if am: am.play_sfx("cursor")
					_refresh_ui()
				elif key in [KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
					load_confirming = false
					if load_confirm_cursor == 0:
						if am: am.play_sfx("select")
						_continue_from_save(load_slot_cursor)
					else:
						if am: am.play_sfx("cancel")
						_refresh_ui()
				elif key in [KEY_X, KEY_ESCAPE]:
					load_confirming = false
					if am: am.play_sfx("cancel")
					_refresh_ui()
				get_viewport().set_input_as_handled()
				return

			if key in [KEY_W, KEY_UP]:
				load_row = 5 if load_row <= 1 else load_row - 1
				if am: am.play_sfx("cursor")
				_refresh_ui()
			elif key in [KEY_S, KEY_DOWN]:
				load_row = 1 if load_row >= 5 else load_row + 1
				if am: am.play_sfx("cursor")
				_refresh_ui()
			elif key in [KEY_A, KEY_LEFT, KEY_D, KEY_RIGHT]:
				if load_row == 1:
					load_slot_cursor = 2 if load_slot_cursor == 1 else 1
				elif load_row == 2 and gm:
					gm.button_mode = 2 if gm.button_mode == 1 else 1
				elif load_row == 3 and gm:
					gm.show_clock = not gm.show_clock
				elif load_row == 4 and gm:
					gm.show_portrait = not gm.show_portrait
				elif load_row == 5 and gm:
					gm.show_name = not gm.show_name
				if am: am.play_sfx("cursor")
				_refresh_ui()
			elif key in [KEY_X, KEY_ESCAPE]:
				state = State.TITLE
				if am: am.play_sfx("cancel")
				_refresh_ui()
			elif key in [KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				if load_row == 1:
					var ss = get_node_or_null("/root/SaveSystem")
					if ss and ss.has_save(load_slot_cursor):
						load_confirming = true
						load_confirm_cursor = 0
						if am: am.play_sfx("select")
					else:
						if am: am.play_sfx("cancel")
					_refresh_ui()
				elif load_row == 2 and gm:
					gm.button_mode = 2 if gm.button_mode == 1 else 1
					if am: am.play_sfx("cursor")
					_refresh_ui()
				elif load_row == 3 and gm:
					gm.show_clock = not gm.show_clock
					if am: am.play_sfx("cursor")
					_refresh_ui()
				elif load_row == 4 and gm:
					gm.show_portrait = not gm.show_portrait
					if am: am.play_sfx("cursor")
					_refresh_ui()
				elif load_row == 5 and gm:
					gm.show_name = not gm.show_name
					if am: am.play_sfx("cursor")
					_refresh_ui()
			get_viewport().set_input_as_handled()

		State.NAMING:
			if confirming_setup:
				if key in [KEY_A, KEY_LEFT, KEY_D, KEY_RIGHT]:
					confirm_cursor = 1 - confirm_cursor
					get_node_or_null("/root/AudioManager").play_sfx("cursor")
					_refresh_ui()
				elif key in [KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
					get_node_or_null("/root/AudioManager").play_sfx("select")
					confirming_setup = false
					if confirm_cursor == 0:
						_start_arrival(0)
					else:
						_refresh_ui()
				elif key == KEY_X or key == KEY_ESCAPE:
					confirming_setup = false
					get_node_or_null("/root/AudioManager").play_sfx("cancel")
					_refresh_ui()
				get_viewport().set_input_as_handled()
				return
			if key in [KEY_W, KEY_UP]:
				naming_row = posmod(naming_row - 1, 5)
				get_node_or_null("/root/AudioManager").play_sfx("cursor")
				_refresh_ui()
			elif key in [KEY_S, KEY_DOWN]:
				naming_row = posmod(naming_row + 1, 5)
				get_node_or_null("/root/AudioManager").play_sfx("cursor")
				_refresh_ui()
			elif key in [KEY_A, KEY_LEFT] and naming_row == 1:
				bday_day -= 1
				if bday_day < 1:
					bday_day = 30
					bday_season = posmod(bday_season - 1, 4)
				get_node_or_null("/root/AudioManager").play_sfx("cursor")
				_refresh_ui()
			elif key in [KEY_D, KEY_RIGHT] and naming_row == 1:
				bday_day += 1
				if bday_day > 30:
					bday_day = 1
					bday_season = posmod(bday_season + 1, 4)
				get_node_or_null("/root/AudioManager").play_sfx("cursor")
				_refresh_ui()
			elif key in [KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				get_node_or_null("/root/AudioManager").play_sfx("select")
				if naming_row in [0, 2, 3]:
					editing_text = true
					kbd_row = 0
					kbd_col = 0
					_refresh_ui()
				elif naming_row == 4:
					confirming_setup = true
					confirm_cursor = 0
					_refresh_ui()
			elif key == KEY_X:
				state = State.TITLE
				get_node_or_null("/root/AudioManager").play_sfx("cancel")
				_refresh_ui()
			get_viewport().set_input_as_handled()

		State.ARRIVAL_CHOICE:
			if key in [KEY_W, KEY_UP, KEY_S, KEY_DOWN]:
				choice_cursor = 1 - choice_cursor
				get_node_or_null("/root/AudioManager").play_sfx("cursor")
				_refresh_ui()
			elif key in [KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				get_node_or_null("/root/AudioManager").play_sfx("select")
				_choice_box.visible = false
				_hand_cursor.visible = false
				if choice_cursor == 0: # Yes
					state = State.ARRIVAL
					step_idx += 1
					_show_current_arrival()
				else: # No -> Thomas insiste gentilmente e pergunta de novo
					state = State.ARRIVAL
					var dlg = get_node_or_null("/root/DialogueBox")
					if dlg:
						dlg.open("Mayor Thomas", "Take your time, then.\nBut your grandfather really\nwanted you to have it.", "thomas")
				get_viewport().set_input_as_handled()

func _continue_from_save(slot: int) -> void:
	state = State.DONE
	var hud = get_node_or_null("/root/HUD")
	if hud:
		hud.visible = true
	var gm = get_node_or_null("/root/GameManager")
	if gm:
		gm.in_cutscene = false
		gm.time_frozen = false
	var ss = get_node_or_null("/root/SaveSystem")
	if ss and ss.load_game(slot):
		ss._restore_map(ss.last_saved_map)
	else:
		get_tree().change_scene_to_file("res://scenes/farm_house.tscn")

func _start_prologue() -> void:
	if player_name.strip_edges() == "": player_name = "Pete"
	if farm_name.strip_edges() == "": farm_name = "Farm"
	if dog_name.strip_edges() == "": dog_name = "Dog"

	state = State.PROLOGUE
	step_idx = 0
	_farm_container.visible = false
	_bg_rect.visible = true
	_fade_rect.color.a = 0.0
	var dlg = get_node_or_null("/root/DialogueBox")
	if dlg:
		dlg.mute_sfx = true
		dlg.compact_mode = true
	var am = get_node_or_null("/root/AudioManager")
	if am:
		am.play_bgm("childhood", true)
	_refresh_ui()
	_show_current_prologue()

func _show_current_prologue() -> void:
	if step_idx >= prologue_steps.size():
		_silent_timer = 0.0
		_start_arrival(10)
		return
	var st: Dictionary = prologue_steps[step_idx]
	var pair_idx: int = int(st.get("pair", -1))
	if pair_idx >= 0 and pair_idx <= 9:
		_bg_rect.texture = _load_tex("res://assets/ui/intro_prologue/pair_%02d.png" % pair_idx)
	else:
		_bg_rect.texture = null
	if st.has("duration"):
		_silent_timer = float(st.get("duration", 3.0))
		return
	_silent_timer = 0.0
	var spk := String(st.get("speaker", ""))
	var txt := String(st.get("text", "")).replace("{player}", player_name)
	var dlg = get_node_or_null("/root/DialogueBox")
	if dlg:
		dlg.box_alpha = 0.80 if (pair_idx >= 0 and pair_idx <= 9) else 1.0
		dlg.open(spk, txt)

func _start_arrival(start_step: int = 0) -> void:
	state = State.ARRIVAL
	step_idx = start_step
	_story_faded_step = -1
	_refresh_ui()
	if start_step == 0:
		var gm = get_node_or_null("/root/GameManager")
		if gm:
			gm.reset_new_game()
			gm.in_cutscene = true
			gm.time_frozen = true
	var dlg = get_node_or_null("/root/DialogueBox")
	if dlg:
		dlg.mute_sfx = false
		dlg.compact_mode = false
	_bg_rect.visible = false
	_farm_container.visible = true
	_setup_arrival_farm_scene()
	var am = get_node_or_null("/root/AudioManager")
	if am:
		if start_step == 0:
			am.stop_bgm(0.3)
		elif start_step >= 10:
			am.play_bgm("sadness", true)
	_fade_rect.color.a = 1.0
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.4)
	await tw.finished
	if state != State.ARRIVAL:
		return
	if start_step == 0:
		_arrival_anim_phase = 1
	else:
		_arrival_anim_phase = 0
		if _thomas_sprite != null:
			_thomas_sprite.position = Vector2(330.0, 171.0)
			_thomas_sprite.frame = 2
		if _pete_node != null and _pete_node.has_method("set_anim"):
			_pete_node.set_anim("idle_right")
		_show_current_arrival()

func _setup_arrival_farm_scene() -> void:
	if _farm_viewport.get_child_count() > 0:
		return
	var packed: PackedScene = load("res://scenes/farm_field.tscn")
	if packed == null:
		return
	var farm := packed.instantiate()
	_farm_viewport.add_child(farm)
	var ysort := farm.get_node_or_null("YSortEntities")
	_pete_node = farm.get_node_or_null("YSortEntities/Player")
	if _pete_node != null:
		_pete_node.process_mode = Node.PROCESS_MODE_DISABLED
		_pete_node.position = Vector2(305.0, 171.0)
		if _pete_node.has_method("set_anim"):
			_pete_node.set_anim("idle_down")
		var old_cam := _pete_node.get_node_or_null("Camera2D")
		if old_cam is Camera2D:
			old_cam.enabled = false
	var cam := Camera2D.new()
	cam.position = Vector2(330.0, 150.0)
	cam.enabled = true
	farm.add_child(cam)
	cam.make_current()

	_thomas_sprite = Sprite2D.new()
	_thomas_sprite.texture = _load_tex("res://assets/sprites/characters/thomas/sheet.png")
	_thomas_sprite.hframes = 8
	_thomas_sprite.vframes = 2
	_thomas_sprite.frame = 0
	_thomas_sprite.offset = Vector2(0, -16)
	_thomas_sprite.position = Vector2(365.0, 20.0)
	if ysort != null:
		ysort.add_child(_thomas_sprite)
	else:
		farm.add_child(_thomas_sprite)

func _show_current_arrival() -> void:
	if step_idx >= arrival_steps.size():
		_finish_intro_to_farm()
		return
	var st: Dictionary = arrival_steps[step_idx]
	if bool(st.get("blackout", false)):
		_fade_rect.color.a = 1.0
	if bool(st.get("fade_story", false)) and _story_faded_step != step_idx:
		_story_faded_step = step_idx
		var tw := create_tween()
		tw.tween_property(_fade_rect, "color:a", 1.0, 0.35)
		await tw.finished
		var am = get_node_or_null("/root/AudioManager")
		if am and String(st.get("bgm", "")) != "":
			am.play_bgm(String(st.get("bgm", "")), true)
		await get_tree().create_timer(0.4).timeout
		var tw2 := create_tween()
		tw2.tween_property(_fade_rect, "color:a", 0.0, 0.35)
		await tw2.finished
	elif String(st.get("bgm", "")) == "sadness":
		var am = get_node_or_null("/root/AudioManager")
		if am:
			am.play_bgm("sadness", true)
	var spk := String(st.get("speaker", ""))
	var txt := String(st.get("text", "")).replace("{player}", player_name)
	var char_id := "thomas" if spk == "Mayor Thomas" else ""
	var emo := String(st.get("emotion", "neutral"))
	var dlg = get_node_or_null("/root/DialogueBox")
	if dlg:
		dlg.box_alpha = 1.0 if bool(st.get("blackout", false)) else 0.80
		dlg.open(spk, txt, char_id, emo)
		dlg.hold_open = (step_idx == 13)

func _on_dialogue_finished() -> void:
	if state == State.PROLOGUE:
		step_idx += 1
		_show_current_prologue()
	elif state == State.ARRIVAL:
		# Apos "Will you tell me how you met the old man...?" (passo 9), entra o Flashback do Prologo!
		if step_idx == 9:
			var tw := create_tween()
			tw.tween_property(_fade_rect, "color:a", 1.0, 0.35)
			await tw.finished
			_start_prologue()
		# No passo 13 ("Well, what do you think?"), exibe escolha Yes/No
		elif step_idx == 13:
			state = State.ARRIVAL_CHOICE
			choice_cursor = 0
			_refresh_ui()
		else:
			step_idx += 1
			_show_current_arrival()

func _finish_intro_to_farm() -> void:
	state = State.DONE
	var dlg = get_node_or_null("/root/DialogueBox")
	if dlg:
		dlg.mute_sfx = false
		dlg.compact_mode = false
		dlg.box_alpha = 1.0
	var gm = get_node_or_null("/root/GameManager")
	if gm:
		gm.reset_new_game()
		gm.player_name = player_name
		if gm.story:
			gm.story.farmer_birthday = {"season": bday_season, "day": bday_day}
			gm.story.farm_name = farm_name
			gm.story.dog["name"] = dog_name
		gm.time_frozen = false
	var hud = get_node_or_null("/root/HUD")
	if hud:
		hud.visible = true
	var am = get_node_or_null("/root/AudioManager")
	if am:
		am.play_bgm("spring", true)
	get_tree().change_scene_to_file("res://scenes/farm_house.tscn")

class _TitleOverlay extends Control:
	var owner_cutscene: Control = null
	func _draw_strip_frame(path: String, world_x: float, world_y: float, scroll_x: float, fps: float = 6.0) -> void:
		var tex: Texture2D = owner_cutscene._load_tex(path)
		if tex == null:
			return
		var w := int(tex.get_width())
		var nframes := maxi(1, w / 64)
		var fi := int(owner_cutscene._title_anim_t * fps) % nframes
		var sx := world_x - scroll_x - 32.0
		var sy := world_y - 48.0
		draw_texture_rect_region(tex, Rect2(sx, sy, 64, 64), Rect2(fi * 64, 0, 64, 64))

	func _draw() -> void:
		if owner_cutscene == null:
			return
		var phase: int = owner_cutscene._title_phase
		if owner_cutscene.state == owner_cutscene.State.TITLE and phase == 0:
			var splash: Texture2D = owner_cutscene._load_tex("res://assets/ui/title_rom/natsume_splash.png")
			if splash != null:
				draw_texture(splash, Vector2.ZERO)
			return

		var sx: float = owner_cutscene._hill_scroll_x
		var hill: Texture2D = owner_cutscene._load_tex("res://assets/ui/title_rom/hill_bg.png")
		if hill != null:
			# Sobe o fundo 16px para dar espaco abaixo dos moradores; estende a grama ate y=160
			draw_texture(hill, Vector2(-sx, -16.0))
			for gx in range(0, 240, 48):
				draw_texture_rect_region(hill, Rect2(float(gx), 144.0, 48.0, 8.0), Rect2(56.0, 152.0, 48.0, 8.0))
				draw_texture_rect_region(hill, Rect2(float(gx), 152.0, 48.0, 8.0), Rect2(56.0, 152.0, 48.0, 8.0))

		# Animais e personagens na colina (coordenadas abaixo dos moradores que terminam em y~126)
		_draw_strip_frame("res://assets/ui/title_rom/actor_horse.png", 176.0, 126.0, sx, 4.0)
		_draw_strip_frame("res://assets/ui/title_rom/actor_cow.png", 204.0, 132.0, sx, 4.0)
		_draw_strip_frame("res://assets/ui/title_rom/actor_sheep.png", 228.0, 122.0, sx, 4.0)
		_draw_strip_frame("res://assets/ui/title_rom/actor_chicken_idle.png", 186.0, 144.0, sx, 3.0)
		_draw_strip_frame("res://assets/ui/title_rom/actor_chicken_flap.png", 212.0, 144.0, sx, 5.0)

		var t_norm := 1.0 - clampf(sx / 240.0, 0.0, 1.0)
		if phase == 1:
			var pete_x := lerpf(352.0, 112.0, t_norm)
			var dog_x := lerpf(372.0, 128.0, t_norm)
			_draw_strip_frame("res://assets/ui/title_rom/actor_pete_run.png", pete_x, 144.0, sx, 8.0)
			_draw_strip_frame("res://assets/ui/title_rom/actor_dog_run.png", dog_x, 144.0, sx, 8.0)
			return
		else:
			_draw_strip_frame("res://assets/ui/title_rom/actor_pete_idle_front.png", 112.0, 144.0, sx, 2.0)
			_draw_strip_frame("res://assets/ui/title_rom/actor_dog_idle.png", 128.0, 144.0, sx, 2.0)

		var logo: Texture2D = owner_cutscene._load_tex("res://assets/ui/title_rom/logo_hm_fomt.png")
		if logo != null:
			var scale_factor: float = minf(1.0, 240.0 / float(logo.get_width()))
			var logo_w: float = float(logo.get_width()) * scale_factor
			var logo_h: float = float(logo.get_height()) * scale_factor
			var pos := Vector2(floor((240.0 - logo_w) * 0.5), 2.0)
			draw_texture_rect(logo, Rect2(pos, Vector2(logo_w, logo_h)), false)
		var cpy: Texture2D = owner_cutscene._load_tex("res://assets/ui/title_rom/copyright.png")
		if cpy != null:
			draw_texture(cpy, Vector2(floor((240.0 - cpy.get_width()) * 0.5), 148.0))

		if owner_cutscene.state == owner_cutscene.State.TITLE and owner_cutscene._title_phase == 2:
			var pulse := int(owner_cutscene._title_anim_t * 6.0) % 3
			var start_f := pulse if owner_cutscene.title_cursor == 0 else 0
			var cont_f := pulse if owner_cutscene.title_cursor == 1 else 0
			var tex_s: Texture2D = owner_cutscene._load_tex("res://assets/ui/title_rom/btn_start_%d.png" % start_f)
			var tex_c: Texture2D = owner_cutscene._load_tex("res://assets/ui/title_rom/btn_continue_%d.png" % cont_f)
			if tex_s != null:
				draw_texture(tex_s, Vector2(92.0, 102.0))
			if tex_c != null:
				var col_c := Color.WHITE if owner_cutscene._has_any_save() else Color(0.65, 0.65, 0.65, 0.85)
				draw_texture(tex_c, Vector2(92.0, 118.0), col_c)

class _NamingOverlay extends Control:
	var owner_cutscene: Control = null

	func _draw_rom_box(box_tex: Texture2D, r: Rect2) -> void:
		if box_tex == null:
			draw_rect(r, Color(0.95, 0.90, 0.62, 1.0), true)
			draw_rect(r, Color(0.55, 0.42, 0.16, 1.0), false, 1.0)
			return
		var x := r.position.x
		var y := r.position.y
		var w := r.size.x
		var h := r.size.y
		# Cantos 8x8
		draw_texture_rect_region(box_tex, Rect2(x, y, 8, 8), Rect2(0, 0, 8, 8))
		draw_texture_rect_region(box_tex, Rect2(x + w - 8, y, 8, 8), Rect2(16, 0, 8, 8))
		draw_texture_rect_region(box_tex, Rect2(x, y + h - 8, 8, 8), Rect2(0, 16, 8, 8))
		draw_texture_rect_region(box_tex, Rect2(x + w - 8, y + h - 8, 8, 8), Rect2(16, 16, 8, 8))
		# Bordas e miolo em blocos de 8x8
		var ix := x + 8.0
		while ix < x + w - 8.0:
			var sw := minf(8.0, x + w - 8.0 - ix)
			draw_texture_rect_region(box_tex, Rect2(ix, y, sw, 8), Rect2(8, 0, sw, 8))
			draw_texture_rect_region(box_tex, Rect2(ix, y + h - 8, sw, 8), Rect2(8, 16, sw, 8))
			ix += 8.0
		var iy := y + 8.0
		while iy < y + h - 8.0:
			var sh := minf(8.0, y + h - 8.0 - iy)
			draw_texture_rect_region(box_tex, Rect2(x, iy, 8, sh), Rect2(0, 8, 8, sh))
			draw_texture_rect_region(box_tex, Rect2(x + w - 8, iy, 8, sh), Rect2(16, 8, 8, sh))
			var cx := x + 8.0
			while cx < x + w - 8.0:
				var sw := minf(8.0, x + w - 8.0 - cx)
				draw_texture_rect_region(box_tex, Rect2(cx, iy, sw, sh), Rect2(8, 8, sw, sh))
				cx += 8.0
			iy += 8.0

	func _draw_rom_bytes(font_tex: Texture2D, codes: Array, pos: Vector2) -> void:
		if font_tex == null:
			return
		var cx := pos.x
		for c in codes:
			var code: int = int(c) & 0xFF
			var gx := float((code % 16) * 8)
			var gy := float((code / 16) * 12)
			draw_texture_rect_region(font_tex, Rect2(cx, pos.y, 8, 12), Rect2(gx, gy, 8, 12))
			cx += 8.0

	func _draw_rom_str(font_tex: Texture2D, text: String, pos: Vector2) -> void:
		if font_tex == null:
			return
		var cx := pos.x
		for i in range(text.length()):
			var code: int = text.unicode_at(i) & 0xFF
			var gx := float((code % 16) * 8)
			var gy := float((code / 16) * 12)
			draw_texture_rect_region(font_tex, Rect2(cx, pos.y, 8, 12), Rect2(gx, gy, 8, 12))
			cx += 8.0

	func _draw_rom_str_mod(font_tex: Texture2D, text: String, pos: Vector2, mod: Color = Color.WHITE) -> void:
		if font_tex == null:
			return
		var cx := pos.x
		for i in range(text.length()):
			var code: int = text.unicode_at(i) & 0xFF
			var gx := float((code % 16) * 8)
			var gy := float((code / 16) * 12)
			draw_texture_rect_region(font_tex, Rect2(cx, pos.y, 8, 12), Rect2(gx, gy, 8, 12), mod)
			cx += 8.0

	func _draw() -> void:
		if owner_cutscene == null:
			return
		var box_tex: Texture2D = owner_cutscene._load_tex("res://assets/ui/naming_rom/panel_9patch.png")
		var tile_tex: Texture2D = owner_cutscene._load_tex("res://assets/ui/naming_rom/bg_tile.png")
		var font_tex: Texture2D = owner_cutscene._load_tex("res://assets/ui/naming_rom/rom_font.png")
		var hi_col := Color(1.0, 0.61, 0.0, 0.43) # 0x027F semi-transparente (0x0806E476)

		# Tela Diary / Load do GBA (0x080036F8 + 0x08003C80 + 0x08003788 + 0x08003EEE)
		if owner_cutscene.state == owner_cutscene.State.LOAD_SELECT:
			_draw_rom_box(box_tex, Rect2(0, 0, 240, 160))
			var gm = owner_cutscene.get_node_or_null("/root/GameManager")
			var ss = owner_cutscene.get_node_or_null("/root/SaveSystem")
			var dim := Color(0.55, 0.55, 0.55, 0.65)

			# Tabela 0x080E8704 em x=16, 128, 192 e y=8 + row*16
			_draw_rom_str_mod(font_tex, "Diary", Vector2(16, 8))
			_draw_rom_str_mod(font_tex, "Save", Vector2(128, 8), dim)
			draw_rect(Rect2(190.0, 7.0, 36.0, 14.0), hi_col, true)
			_draw_rom_str_mod(font_tex, "Load", Vector2(192, 8))

			_draw_rom_str_mod(font_tex, "Data 1", Vector2(128, 24))
			_draw_rom_str_mod(font_tex, "Data 2", Vector2(192, 24))

			var btn_mode: int = gm.button_mode if gm else 1
			var clk_on: bool = gm.show_clock if gm else true
			var face_on: bool = gm.show_portrait if gm else true
			var name_on: bool = gm.show_name if gm else true

			_draw_rom_str_mod(font_tex, "Buttons", Vector2(16, 40))
			_draw_rom_str_mod(font_tex, "1", Vector2(128, 40), Color.WHITE if btn_mode == 1 else dim)
			_draw_rom_str_mod(font_tex, "2", Vector2(192, 40), Color.WHITE if btn_mode == 2 else dim)

			_draw_rom_str_mod(font_tex, "Clock", Vector2(16, 56))
			_draw_rom_str_mod(font_tex, "Yes", Vector2(128, 56), Color.WHITE if clk_on else dim)
			_draw_rom_str_mod(font_tex, "No", Vector2(192, 56), Color.WHITE if not clk_on else dim)

			_draw_rom_str_mod(font_tex, "Face", Vector2(16, 72))
			_draw_rom_str_mod(font_tex, "Yes", Vector2(128, 72), Color.WHITE if face_on else dim)
			_draw_rom_str_mod(font_tex, "No", Vector2(192, 72), Color.WHITE if not face_on else dim)

			_draw_rom_str_mod(font_tex, "Name", Vector2(16, 88))
			_draw_rom_str_mod(font_tex, "Yes", Vector2(128, 88), Color.WHITE if name_on else dim)
			_draw_rom_str_mod(font_tex, "No", Vector2(192, 88), Color.WHITE if not name_on else dim)

			# Destaque do cursor ativo (0x08003DF0)
			var r_sel: int = owner_cutscene.load_row
			if r_sel == 1:
				var dx := 126.0 if owner_cutscene.load_slot_cursor == 1 else 190.0
				draw_rect(Rect2(dx, 23.0, 52.0, 14.0), hi_col, true)
			else:
				var opt_col := 1
				if r_sel == 2: opt_col = 1 if btn_mode == 1 else 2
				elif r_sel == 3: opt_col = 1 if clk_on else 2
				elif r_sel == 4: opt_col = 1 if face_on else 2
				elif r_sel == 5: opt_col = 1 if name_on else 2
				var ox := 126.0 if opt_col == 1 else 190.0
				draw_rect(Rect2(ox, 7.0 + float(r_sel) * 16.0, 28.0, 14.0), hi_col, true)

			# Caixa de dialogo inferior (0x08003C28 -> 0x08003788 / 0x08003EEE / 0x0800481E)
			_draw_rom_box(box_tex, Rect2(0, 112, 240, 48))
			if owner_cutscene.load_confirming:
				_draw_rom_str_mod(font_tex, "Load?", Vector2(16, 120))
				_draw_rom_str_mod(font_tex, "Yes", Vector2(176, 120))
				_draw_rom_str_mod(font_tex, "No", Vector2(176, 136))
				var cy := 120.0 if owner_cutscene.load_confirm_cursor == 0 else 136.0
				draw_rect(Rect2(174.0, cy - 1.0, 28.0, 14.0), hi_col, true)
			elif r_sel == 1:
				var info: Dictionary = ss.get_slot_summary(owner_cutscene.load_slot_cursor) if ss else {"exists": false}
				if bool(info.get("exists", false)):
					var s_names := ["Spring", "Summer", "Fall", "Winter"]
					var w_names := ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
					var s_str: String = s_names[posmod(int(info.get("season", 0)), 4)]
					var w_str: String = w_names[posmod(int(info.get("weekday", 0)), 7)]
					var line1 := "%d Years %s %d Day (%s)" % [int(info.get("year", 1)), s_str, int(info.get("day", 1)), w_str]
					var line2 := "%s  %s Farm  %dG" % [String(info.get("player_name", "")), String(info.get("farm_name", "")), int(info.get("gold", 0))]
					_draw_rom_str_mod(font_tex, line1, Vector2(12, 120))
					_draw_rom_str_mod(font_tex, line2, Vector2(12, 138))
				else:
					_draw_rom_str_mod(font_tex, "There is no saved data.", Vector2(12, 124))
			elif r_sel == 2:
				_draw_rom_str_mod(font_tex, "Controls       1    2", Vector2(12, 118))
				_draw_rom_str_mod(font_tex, "Control Pad   Walk  Run", Vector2(12, 131))
				_draw_rom_str_mod(font_tex, "R Button      Run   Walk", Vector2(12, 144))
			elif r_sel == 3:
				_draw_rom_str_mod(font_tex, "Show or hide the Clock", Vector2(12, 120))
				_draw_rom_str_mod(font_tex, "in the Map Window", Vector2(12, 136))
			elif r_sel == 4:
				_draw_rom_str_mod(font_tex, "Show or hide the Face", Vector2(12, 120))
				_draw_rom_str_mod(font_tex, "in the Message Window", Vector2(12, 136))
			elif r_sel == 5:
				_draw_rom_str_mod(font_tex, "Show or hide the Name", Vector2(12, 120))
				_draw_rom_str_mod(font_tex, "in the Message Window", Vector2(12, 136))
			return

		# Passo 1: Your birthday (0x0806DB38 + 0x0806E234 + 0x0806E578)
		if owner_cutscene.setup_step == 1:
			# BG2: fundo floral completo (tile 3 de 0x0875B818)
			if tile_tex != null:
				for ty in range(20):
					for tx in range(30):
						draw_texture(tile_tex, Vector2(tx * 8.0, ty * 8.0))
			else:
				_draw_rom_box(box_tex, Rect2(0, 0, 240, 160))

			# BG3: barra superior 30x3 tiles (240x24px) via 0x08051320
			_draw_rom_box(box_tex, Rect2(0, 0, 240, 24))
			var s_str: String = owner_cutscene.SEASONS[owner_cutscene.bday_season]
			var d_str: String = "%2d" % owner_cutscene.bday_day
			_draw_rom_str(font_tex, "Birthday", Vector2(8, 6))
			_draw_rom_str(font_tex, s_str, Vector2(120, 6))
			_draw_rom_str(font_tex, d_str, Vector2(192, 6))

			# Estacoes (0x0806E578: y=40, x=0, 64, 128, 192)
			_draw_rom_str(font_tex, "Spring", Vector2(0, 40))
			_draw_rom_str(font_tex, "Summer", Vector2(64, 40))
			_draw_rom_str(font_tex, "Fall  ", Vector2(128, 40))
			_draw_rom_str(font_tex, "Winter", Vector2(192, 40))

			# Grade 30 dias (0x0806E578: 5 linhas x 7 colunas, y=64+row*18, x=16+col*32)
			var day := 1
			for r in range(5):
				var y := 64.0 + float(r) * 18.0
				for c in range(7):
					if day > 30:
						break
					if day >= 10:
						_draw_rom_str(font_tex, str(day / 10), Vector2(16.0 + float(c) * 32.0, y))
					_draw_rom_str(font_tex, str(day % 10), Vector2(24.0 + float(c) * 32.0, y))
					day += 1

			# Cursor highlight (0x0806E43C + 0x0806DEC0)
			if owner_cutscene.bday_cursor_row == 0:
				var hx := float(owner_cutscene.bday_cursor_col) * 64.0
				draw_rect(Rect2(hx, 38.0, 52.0, 16.0), hi_col, true)
			else:
				var hx := 14.0 + float(owner_cutscene.bday_cursor_col) * 32.0
				var hy := 62.0 + float(owner_cutscene.bday_cursor_row - 1) * 18.0
				draw_rect(Rect2(hx, hy, 20.0, 16.0), hi_col, true)

			# Confirmacao "Are you sure?" (0x0806DD9C -> 0x080FBD18)
			if owner_cutscene.confirming_setup:
				_draw_rom_box(box_tex, Rect2(0, 112, 240, 48))
				_draw_rom_str(font_tex, "Are you sure?", Vector2(16, 120))
				_draw_rom_str(font_tex, "Yes", Vector2(176, 120))
				_draw_rom_str(font_tex, "No", Vector2(176, 136))
				var cy := 120.0 if owner_cutscene.confirm_cursor == 0 else 136.0
				draw_rect(Rect2(174.0, cy - 1.0, 28.0, 14.0), hi_col, true)
			return

		# Fundo 240x160 para Naming (0x08005CDC) e Confirmacao (0x08005278)
		_draw_rom_box(box_tex, Rect2(0, 0, 240, 160))

		# Passos 0, 2, 3: Tela de Naming da ROM (0x08005CDC)
		if owner_cutscene.setup_step in [0, 2, 3]:
			var prefixes := {0: "Your  ", 2: "Farm's", 3: "Dog's "}
			var prefix_txt: String = prefixes.get(owner_cutscene.setup_step, "Your  ")
			var cur_val: String = owner_cutscene._current_naming_value()

			_draw_rom_str(font_tex, prefix_txt, Vector2(8, 8))
			_draw_rom_str(font_tex, "Name  ", Vector2(80, 8))
			_draw_rom_str(font_tex, "____________", Vector2(144, 8))
			_draw_rom_str(font_tex, cur_val, Vector2(144, 6))

			# Highlight do slot ativo no nome (0x080061A0)
			var slot_x := 144.0 + float(mini(cur_val.length(), 11)) * 8.0
			draw_rect(Rect2(slot_x, 6.0, 8.0, 14.0), hi_col, true)

			# Grade 6x15 da ROM (0x080E89B6..0x080E8A51)
			for r in range(6):
				var row_arr: Array = owner_cutscene.KBD_ROWS[r]
				var y := 32.0 + float(r) * 16.0
				for c in range(15):
					var x := float(c) * 16.0
					if r == owner_cutscene.kbd_row and c == owner_cutscene.kbd_col:
						draw_rect(Rect2(x, y, 10.0, 14.0), hi_col, true)
					_draw_rom_bytes(font_tex, [row_arr[c]], Vector2(x, y))

			# "                    End" (0x080E8BFC)
			_draw_rom_str(font_tex, "                    End", Vector2(24, 136))
			if owner_cutscene.kbd_row == 6:
				draw_rect(Rect2(182.0, 135.0, 28.0, 14.0), hi_col, true)

			if owner_cutscene.confirming_setup:
				_draw_rom_box(box_tex, Rect2(0, 112, 240, 48))
				_draw_rom_str(font_tex, "Is this name correct?", Vector2(16, 120))
				_draw_rom_str(font_tex, "Yes", Vector2(192, 120))
				_draw_rom_str(font_tex, "No", Vector2(192, 136))
				var cy := 120.0 if owner_cutscene.confirm_cursor == 0 else 136.0
				draw_rect(Rect2(190.0, cy - 1.0, 28.0, 14.0), hi_col, true)
			return

		# Passo 4: Resumo final (0x08005278 + 0x08005800)
		var bday := "%s %d" % [owner_cutscene.SEASONS[owner_cutscene.bday_season], owner_cutscene.bday_day]
		var rows := [
			["Your name     ", owner_cutscene.player_name],
			["Your birthday ", bday],
			["Farm name     ", owner_cutscene.farm_name],
			["Dog's name    ", owner_cutscene.dog_name],
		]
		for i in range(rows.size()):
			var by := 8.0 + float(i) * 24.0
			_draw_rom_str(font_tex, String(rows[i][0]), Vector2(16, by))
			_draw_rom_str(font_tex, String(rows[i][1]), Vector2(128, by))

		_draw_rom_box(box_tex, Rect2(0, 112, 240, 48))
		_draw_rom_str(font_tex, "Is this OK?", Vector2(16, 120))
		_draw_rom_str(font_tex, "Yes", Vector2(176, 120))
		_draw_rom_str(font_tex, "No", Vector2(176, 136))
		var cy4 := 120.0 if owner_cutscene.confirm_cursor == 0 else 136.0
		draw_rect(Rect2(174.0, cy4 - 1.0, 28.0, 14.0), hi_col, true)

class _ChoiceOverlay extends Control:
	var owner_cutscene: Control = null
	func _draw() -> void:
		if owner_cutscene == null:
			return
		var font_tex: Texture2D = owner_cutscene._load_tex("res://assets/ui/naming_rom/rom_font.png")
		if font_tex != null:
			for word_i in range(2):
				var word := "Yes" if word_i == 0 else "No"
				var wy := 7.0 + float(word_i) * 16.0
				for ci in range(word.length()):
					var code: int = word.unicode_at(ci) & 0xFF
					var gx := float((code % 16) * 8)
					var gy := float((code / 16) * 12)
					draw_texture_rect_region(font_tex, Rect2(22.0 + float(ci) * 8.0, wy, 8, 12), Rect2(gx, gy, 8, 12))
			return
		var font: Font = owner_cutscene._ui_font
		var ink := Color(0.14, 0.14, 0.16, 1.0)
		if font != null:
			draw_string(font, Vector2(22, 18), "Yes", HORIZONTAL_ALIGNMENT_LEFT, 44, 11, ink)
			draw_string(font, Vector2(22, 34), "No", HORIZONTAL_ALIGNMENT_LEFT, 44, 11, ink)
