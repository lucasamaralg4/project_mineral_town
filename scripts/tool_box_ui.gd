extends CanvasLayer

## Tool Box UI - 1:1 com o dump real de VRAM/OAM de `baserom.gba` (`re_tools/ui_dumps/toolbox_real/`)
## Coordenadas exatas extraídas de `toolbox_real/layout.json`:
## - Fundo (`bg_clean.png`): 240x160 com divisor vertical central (sem divisor horizontal)
## - Cabeçalhos (`headers.png`): "Tools" e "Tool Box" originais da BG1
## - Equipped: (16, 8) | Rucksack (2x4): x=16,40,64,88 / y=40,72 (só slots desbloqueados visíveis)
## - Tool Box (2x4, 8 páginas = 64 slots): x=136,160,184,208 / y=40,72
## - Setas de página OAM: Up (232, 40), Down (232, 80) | Indicador "1/8" em (216, 22)
## - Cursor de mão OAM: target.position + Vector2(-14, 3) -> (2, 43) para slot (16, 40)

signal closed

const BG_PATH := "res://assets/ui/toolbox_rom/bg_clean.png"
const HEADERS_PATH := "res://assets/ui/toolbox_rom/headers.png"
const SLOT_PATH := "res://assets/ui/toolbox_rom/slot_tile.png"
const ARROW_UP_PATH := "res://assets/ui/toolbox_rom/arrow_up.png"
const ARROW_DOWN_PATH := "res://assets/ui/toolbox_rom/arrow_down.png"
const SELECT_BOX_PATH := "res://assets/ui/slot_selection_box.png"
const FONT_PATH := "res://assets/fonts/lanapixel.ttf"
const HAND_PATHS := [
	"res://assets/ui/cursor/hand_cursor_f0.png",
	"res://assets/ui/cursor/hand_cursor_f1.png",
	"res://assets/ui/cursor/hand_cursor_f2.png",
	"res://assets/ui/cursor/hand_cursor_f1.png",
]

const CHEST_PAGE_COLS := 4
const CHEST_PAGE_ROWS := 2
const CHEST_PER_PAGE := 8
const TOTAL_PAGES := 8

enum Side { RUCKSACK = 0, CHEST = 1 }

var is_open_ui: bool = false
var active_side: int = Side.RUCKSACK
var rucksack_cursor: int = 1 # 0 = Equipped, 1..8 = Rucksack slot 0..7 (GBA abre no slot 0)
var chest_page: int = 0
var chest_cursor: int = 0 # 0..7 dentro da página

# Origem selecionada para swap: {"side": int, "index": int} (rucksack -1..7, chest 0..63)
var selected_origin: Dictionary = {}

var _bg_tex: Texture2D
var _headers_tex: Texture2D
var _slot_tex: Texture2D
var _arrow_up_tex: Texture2D
var _arrow_down_tex: Texture2D
var _select_tex: Texture2D
var _font_res: Font
var _hand_frames: Array[Texture2D] = []
var _hand_timer: float = 0.0

var _root: Control
var _ruck_slots: Array[Control] = []
var _chest_slots: Array[Control] = []
var _page_label: Label
var _desc_title: Label
var _desc_body: Label
var _cursor_sprite: Sprite2D
var _origin_box: Sprite2D

func _ready() -> void:
	layer = 20
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bg_tex = _load_tex(BG_PATH)
	_headers_tex = _load_tex(HEADERS_PATH)
	_slot_tex = _load_tex(SLOT_PATH)
	_arrow_up_tex = _load_tex(ARROW_UP_PATH)
	_arrow_down_tex = _load_tex(ARROW_DOWN_PATH)
	_select_tex = _load_tex(SELECT_BOX_PATH)
	_font_res = load(FONT_PATH)
	for hp in HAND_PATHS:
		var t := _load_tex(hp)
		if t:
			_hand_frames.append(t)
	_build_ui()

func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			return res
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img and not img.is_empty():
		return ImageTexture.create_from_image(img)
	return null

func _process(delta: float) -> void:
	if not is_open_ui or _hand_frames.is_empty() or _cursor_sprite == null:
		return
	_hand_timer += delta * 6.0
	var idx := int(_hand_timer) % _hand_frames.size()
	_cursor_sprite.texture = _hand_frames[idx]

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	# Fundo exato da BG2 da ROM (240x160)
	var bg := TextureRect.new()
	bg.texture = _bg_tex
	bg.position = Vector2.ZERO
	bg.size = Vector2(240, 160)
	bg.stretch_mode = TextureRect.STRETCH_KEEP
	_root.add_child(bg)

	# Cabeçalhos exatos "Tools" e "Tool Box" da BG1 da ROM
	var hdr := TextureRect.new()
	hdr.texture = _headers_tex
	hdr.position = Vector2.ZERO
	hdr.size = Vector2(240, 20)
	hdr.stretch_mode = TextureRect.STRETCH_KEEP
	_root.add_child(hdr)

	# Indicador de página "1/8" alinhado à direita exatamente como na BG1 (216, 22)
	_page_label = _make_label("1/8", Vector2(212, 22), Color(0.08, 0.08, 0.08), 10)
	_page_label.size = Vector2(26, 12)
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_root.add_child(_page_label)

	# Setas OAM exatas em (232, 40) e (232, 80)
	var up_arrow := TextureRect.new()
	up_arrow.texture = _arrow_up_tex
	up_arrow.position = Vector2(232, 40)
	up_arrow.size = Vector2(8, 8)
	up_arrow.stretch_mode = TextureRect.STRETCH_KEEP
	_root.add_child(up_arrow)

	var down_arrow := TextureRect.new()
	down_arrow.texture = _arrow_down_tex
	down_arrow.position = Vector2(232, 80)
	down_arrow.size = Vector2(8, 8)
	down_arrow.stretch_mode = TextureRect.STRETCH_KEEP
	_root.add_child(down_arrow)

	# Lado Esquerdo (Tools / Rucksack): Equipped em (16, 8) + 8 slots em x=16,40,64,88 / y=40,72
	var eq_slot := _make_slot(Vector2(16, 8))
	_root.add_child(eq_slot)
	_ruck_slots.append(eq_slot)

	for i in range(8):
		var col := i % 4
		var row := int(i / 4)
		var slot := _make_slot(Vector2(16 + col * 24, 40 + row * 32))
		_root.add_child(slot)
		_ruck_slots.append(slot)

	# Lado Direito (Tool Box): 8 slots por página em x=136,160,184,208 / y=40,72
	for i in range(CHEST_PER_PAGE):
		var col := i % CHEST_PAGE_COLS
		var row := int(i / CHEST_PAGE_COLS)
		var slot := _make_slot(Vector2(136 + col * 24, 40 + row * 32))
		_root.add_child(slot)
		_chest_slots.append(slot)

	# Texto de descrição inferior (y=112..154)
	_desc_title = _make_label("", Vector2(12, 112), Color(0.15, 0.10, 0.05), 11)
	_root.add_child(_desc_title)

	_desc_body = _make_label("", Vector2(12, 128), Color(0.24, 0.16, 0.08), 10)
	_desc_body.size = Vector2(216, 28)
	_desc_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_root.add_child(_desc_body)

	_origin_box = Sprite2D.new()
	_origin_box.texture = _select_tex
	_origin_box.centered = false
	_origin_box.visible = false
	_origin_box.z_index = 4
	_root.add_child(_origin_box)

	_cursor_sprite = Sprite2D.new()
	_cursor_sprite.centered = false
	if not _hand_frames.is_empty():
		_cursor_sprite.texture = _hand_frames[0]
	_cursor_sprite.z_index = 5
	_root.add_child(_cursor_sprite)

func _make_label(txt: String, pos: Vector2, col: Color, fsize: int = 10) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	lbl.position = pos
	if _font_res:
		lbl.add_theme_font_override("font", _font_res)
	lbl.add_theme_font_size_override("font_size", fsize)
	lbl.add_theme_color_override("font_color", col)
	return lbl

func _make_slot(pos: Vector2) -> Control:
	var root := Control.new()
	root.position = pos
	root.size = Vector2(16, 16)

	var frame := TextureRect.new()
	frame.name = "Frame"
	frame.texture = _slot_tex
	frame.size = Vector2(16, 16)
	frame.stretch_mode = TextureRect.STRETCH_KEEP
	root.add_child(frame)

	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.size = Vector2(16, 16)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(icon)

	var amt := Label.new()
	amt.name = "Amount"
	amt.position = Vector2(0, 6)
	amt.size = Vector2(16, 10)
	amt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	if _font_res:
		amt.add_theme_font_override("font", _font_res)
	amt.add_theme_font_size_override("font_size", 7)
	amt.add_theme_color_override("font_color", Color.WHITE)
	amt.add_theme_color_override("font_shadow_color", Color.BLACK)
	amt.add_theme_constant_override("shadow_offset_x", 1)
	amt.add_theme_constant_override("shadow_offset_y", 1)
	root.add_child(amt)

	return root

func open_tool_box() -> void:
	is_open_ui = true
	visible = true
	active_side = Side.RUCKSACK
	rucksack_cursor = 1 # No GBA, o cursor inicia no slot 0 da mochila (2, 43)
	chest_page = 0
	chest_cursor = 0
	selected_origin.clear()
	GameManager.time_frozen = true
	AudioManager.play_sfx("select")
	refresh()

func close_tool_box() -> void:
	is_open_ui = false
	visible = false
	selected_origin.clear()
	GameManager.time_frozen = false
	AudioManager.play_sfx("cancel")
	closed.emit()

func refresh() -> void:
	var chest: Array = GameManager.get_tool_chest()
	var cap: int = GameManager.get_rucksack_capacity()
	_page_label.text = "%d/%d" % [chest_page + 1, TOTAL_PAGES]

	# Equipped (index -1)
	_update_slot_visual(_ruck_slots[0], GameManager.equipped_tool, false)

	# Rucksack slots 0..7 (bloqueados ficam invisíveis como em func_080CB090)
	for i in range(8):
		var locked := i >= cap
		var item: Dictionary = {}
		if not locked and i < GameManager.rucksack_tools.size():
			item = GameManager.rucksack_tools[i]
		_update_slot_visual(_ruck_slots[i + 1], item, locked)

	# Tool Box (8 slots da página atual)
	for i in range(CHEST_PER_PAGE):
		var global_idx := chest_page * CHEST_PER_PAGE + i
		var item: Dictionary = chest[global_idx] if global_idx < chest.size() else {}
		_update_slot_visual(_chest_slots[i], item, false)

	_update_origin_box()
	_update_cursor()
	_update_description()

func _update_slot_visual(slot: Control, data: Dictionary, locked: bool) -> void:
	var frame := slot.get_node("Frame") as TextureRect
	var icon := slot.get_node("Icon") as TextureRect
	var amt := slot.get_node("Amount") as Label

	if locked:
		slot.visible = false
		frame.visible = false
		icon.visible = false
		amt.visible = false
		return

	slot.visible = true
	frame.visible = true
	frame.modulate = Color.WHITE
	if data.is_empty():
		icon.visible = false
		amt.visible = false
		return

	var icon_id := int(data.get("icon_id", -1))
	if icon_id >= 0:
		var path := GameManager.get_item_icon_path(icon_id)
		if ResourceLoader.exists(path):
			icon.texture = load(path)
			icon.visible = true
		else:
			icon.visible = false
	else:
		icon.visible = false

	var amount := int(data.get("amount", 1))
	if amount > 1:
		amt.text = str(amount)
		amt.visible = true
	else:
		amt.visible = false

func _update_origin_box() -> void:
	if selected_origin.is_empty():
		_origin_box.visible = false
		return
	var orig_side := int(selected_origin.get("side", -1))
	var orig_idx := int(selected_origin.get("index", -99))
	if orig_side == Side.RUCKSACK:
		var slot := _ruck_slots[orig_idx + 1]
		_origin_box.position = slot.position - Vector2(3, 3)
		_origin_box.visible = true
	elif orig_side == Side.CHEST:
		var page_start := chest_page * CHEST_PER_PAGE
		if orig_idx >= page_start and orig_idx < page_start + CHEST_PER_PAGE:
			var slot := _chest_slots[orig_idx - page_start]
			_origin_box.position = slot.position - Vector2(3, 3)
			_origin_box.visible = true
		else:
			_origin_box.visible = false

func _update_cursor() -> void:
	var target: Control
	if active_side == Side.RUCKSACK:
		target = _ruck_slots[rucksack_cursor]
	else:
		target = _chest_slots[chest_cursor]
	# Offset exato do OAM 0 de toolbox_real/layout.json: slot (16, 40) -> cursor (2, 43) = (-14, +3)
	_cursor_sprite.position = target.position + Vector2(-14, 3)

func _current_item() -> Dictionary:
	if active_side == Side.CHEST:
		var chest: Array = GameManager.get_tool_chest()
		var idx := chest_page * CHEST_PER_PAGE + chest_cursor
		return chest[idx] if idx < chest.size() else {}
	if rucksack_cursor == 0:
		return GameManager.equipped_tool
	var r_idx := rucksack_cursor - 1
	if r_idx >= GameManager.get_rucksack_capacity():
		return {"_locked": true}
	if r_idx < GameManager.rucksack_tools.size():
		return GameManager.rucksack_tools[r_idx]
	return {}

func _update_description() -> void:
	var item := _current_item()
	if item.get("_locked", false) or item.is_empty():
		_desc_title.text = ""
		_desc_body.text = ""
		return
	_desc_title.text = String(item.get("name", "Tool"))
	_desc_body.text = String(item.get("desc", "")).replace("\n", " ")

func _unhandled_input(event: InputEvent) -> void:
	if not is_open_ui:
		return
	get_viewport().set_input_as_handled()

	if event.is_action_pressed("btn_b") or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_X, KEY_ESCAPE]):
		if not selected_origin.is_empty():
			selected_origin.clear()
			AudioManager.play_sfx("cancel")
			refresh()
		else:
			close_tool_box()
		return

	if event.is_action_pressed("btn_a") or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_Z, KEY_ENTER, KEY_SPACE]):
		_handle_select()
		return

	if event.is_action_pressed("ui_left"):
		_move_cursor(-1, 0)
	elif event.is_action_pressed("ui_right"):
		_move_cursor(1, 0)
	elif event.is_action_pressed("ui_up"):
		_move_cursor(0, -1)
	elif event.is_action_pressed("ui_down"):
		_move_cursor(0, 1)

func _move_cursor(dx: int, dy: int) -> void:
	var cap := GameManager.get_rucksack_capacity()
	if active_side == Side.RUCKSACK:
		if rucksack_cursor == 0:
			if dy > 0:
				rucksack_cursor = 1
			elif dx > 0:
				active_side = Side.CHEST
				chest_cursor = 0
		else:
			var r_idx := rucksack_cursor - 1
			var col := r_idx % 4
			var row := int(r_idx / 4)
			if dy < 0:
				if row == 0:
					rucksack_cursor = 0
				else:
					rucksack_cursor = 1 + col
			elif dy > 0:
				var next_idx := (row + 1) * 4 + col
				if next_idx < cap:
					rucksack_cursor = 1 + next_idx
			elif dx > 0:
				if col + 1 < 4 and (r_idx + 1) < cap:
					rucksack_cursor += 1
				else:
					active_side = Side.CHEST
					chest_cursor = (1 if row > 0 else 0) * CHEST_PAGE_COLS
			elif dx < 0:
				if col > 0:
					rucksack_cursor -= 1
	else:
		var col := chest_cursor % CHEST_PAGE_COLS
		var row := int(chest_cursor / CHEST_PAGE_COLS)
		if dx < 0:
			if col > 0:
				chest_cursor -= 1
			else:
				active_side = Side.RUCKSACK
				var target_row := 1 if (row > 0 and cap > 4) else 0
				var max_col := mini(3, cap - 1 - target_row * 4)
				rucksack_cursor = 1 + target_row * 4 + maxi(0, max_col)
		elif dx > 0:
			if col + 1 < CHEST_PAGE_COLS:
				chest_cursor += 1
			elif chest_page + 1 < TOTAL_PAGES:
				chest_page += 1
				chest_cursor = row * CHEST_PAGE_COLS
		elif dy > 0:
			if row + 1 < CHEST_PAGE_ROWS:
				chest_cursor += CHEST_PAGE_COLS
			elif chest_page + 1 < TOTAL_PAGES:
				chest_page += 1
				chest_cursor = col
		elif dy < 0:
			if row > 0:
				chest_cursor -= CHEST_PAGE_COLS
			elif chest_page > 0:
				chest_page -= 1
				chest_cursor = (CHEST_PAGE_ROWS - 1) * CHEST_PAGE_COLS + col

	AudioManager.play_sfx("cursor")
	refresh()

func _handle_select() -> void:
	var cap := GameManager.get_rucksack_capacity()
	var cur_side := active_side
	var cur_index := (chest_page * CHEST_PER_PAGE + chest_cursor) if cur_side == Side.CHEST else (rucksack_cursor - 1)

	if cur_side == Side.RUCKSACK and cur_index >= cap:
		AudioManager.play_sfx("cancel")
		return

	if selected_origin.is_empty():
		var item := _current_item()
		if item.is_empty() or item.get("_locked", false):
			AudioManager.play_sfx("cancel")
			return
		selected_origin = {"side": cur_side, "index": cur_index}
		AudioManager.play_sfx("select")
		refresh()
		return

	var orig_side := int(selected_origin.get("side", -1))
	var orig_index := int(selected_origin.get("index", -99))
	selected_origin.clear()

	if orig_side == cur_side and orig_index == cur_index:
		AudioManager.play_sfx("cancel")
		refresh()
		return

	var ok := false
	if orig_side == Side.CHEST and cur_side == Side.RUCKSACK:
		ok = GameManager.swap_tool_with_chest(cur_index, orig_index)
	elif orig_side == Side.RUCKSACK and cur_side == Side.CHEST:
		ok = GameManager.swap_tool_with_chest(orig_index, cur_index)
	elif orig_side == Side.CHEST and cur_side == Side.CHEST:
		var chest := GameManager.get_tool_chest()
		var tmp = chest[orig_index]
		chest[orig_index] = chest[cur_index]
		chest[cur_index] = tmp
		ok = true
	elif orig_side == Side.RUCKSACK and cur_side == Side.RUCKSACK:
		if orig_index == -1:
			ok = GameManager.equip_tool_from_rucksack(cur_index)
		elif cur_index == -1:
			ok = GameManager.equip_tool_from_rucksack(orig_index)
		else:
			var tmp = GameManager.rucksack_tools[orig_index]
			GameManager.rucksack_tools[orig_index] = GameManager.rucksack_tools[cur_index]
			GameManager.rucksack_tools[cur_index] = tmp
			GameManager.inventory_changed.emit()
			ok = true

	AudioManager.play_sfx("select" if ok else "cancel")
	refresh()
