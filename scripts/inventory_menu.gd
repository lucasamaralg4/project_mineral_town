extends Control

# Authentic Harvest Moon: Friends of Mineral Town - Rucksack & Inventory Menu
# 1:1 GBA Interface, Navigation & Item Handling

signal menu_closed

enum Section { TOOLS = 0, ITEMS = 1 }
var current_section: Section = Section.ITEMS
var current_row: int = 0 # 0 = Top Slot (Equipped or Held), 1 = Rucksack Row 1, 2 = Rucksack Row 2
var current_col: int = 0 # 0..3 (4 columns)

var selected_origin: Dictionary = {} # { "section": Section, "row": int, "col": int }

@onready var cursor_sprite: Sprite2D = $CursorSprite
@onready var selection_box: Sprite2D = get_node_or_null("SelectionBoxSprite")
@onready var origin_box: Sprite2D = get_node_or_null("OriginBoxSprite")
@onready var item_name_label: Label = $DescriptionBox/ItemNameLabel
@onready var item_desc_label: Label = $DescriptionBox/ItemDescLabel

# Slot containers
@onready var tool_equipped_slot = $ToolsContainer/EquippedSlot
@onready var tool_rucksack_container = $ToolsContainer/RucksackSlots
@onready var item_held_slot = $ItemsContainer/HeldSlot
@onready var item_rucksack_container = $ItemsContainer/RucksackSlots

var tool_slots_nodes: Array = []
var item_slots_nodes: Array = []

var slot_unlocked_tex: Texture2D
var hand_frames: Array[Texture2D] = []
var hand_anim_timer: float = 0.0
const HAND_ANIM_SPEED: float = 6.0

func _ready():
	slot_unlocked_tex = load("res://assets/ui/inventory_slot_fomt.png")
	hand_frames = [
		load("res://assets/ui/cursor/hand_cursor_f0.png"),
		load("res://assets/ui/cursor/hand_cursor_f1.png"),
		load("res://assets/ui/cursor/hand_cursor_f2.png"),
		load("res://assets/ui/cursor/hand_cursor_f1.png")
	]
	if hand_frames.size() > 0 and hand_frames[0]:
		cursor_sprite.texture = hand_frames[0]
	
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	cache_slot_nodes()
	_style_amount_labels()

func _style_amount_labels() -> void:
	var amt_font: Font = load("res://assets/fonts/m5x7.ttf")
	var all_slots: Array = [tool_equipped_slot, item_held_slot]
	all_slots.append_array(tool_slots_nodes)
	all_slots.append_array(item_slots_nodes)
	for slot in all_slots:
		if slot == null:
			continue
		var lbl: Label = slot.get_node_or_null("Amount")
		if lbl == null:
			continue
		if amt_font:
			lbl.add_theme_font_override("font", amt_font)
		lbl.add_theme_font_size_override("font_size", 16)
		lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
		lbl.add_theme_constant_override("outline_size", 2)
		lbl.offset_top = 0.0
		lbl.offset_bottom = 18.0
	
	GameManager.inventory_changed.connect(refresh_display)
	GameManager.held_item_changed.connect(func(_x): refresh_display())
	GameManager.tool_equipped_changed.connect(func(_x): refresh_display())

func cache_slot_nodes():
	tool_slots_nodes.clear()
	for i in range(8):
		var node = tool_rucksack_container.get_node_or_null("ToolSlot_%d" % i)
		if node:
			tool_slots_nodes.append(node)
	
	item_slots_nodes.clear()
	for i in range(8):
		var node = item_rucksack_container.get_node_or_null("ItemSlot_%d" % i)
		if node:
			item_slots_nodes.append(node)

func _process(delta: float):
	if not visible:
		return
	
	# Authentic GBA hand animation (3-frame cycling nudge)
	if hand_frames.size() > 0:
		hand_anim_timer += delta * HAND_ANIM_SPEED
		var frame_idx = int(hand_anim_timer) % hand_frames.size()
		if cursor_sprite.texture != hand_frames[frame_idx]:
			cursor_sprite.texture = hand_frames[frame_idx]
	
	# Pulse origin box if swap selection is active
	if origin_box and origin_box.visible:
		var pulse = 0.5 + 0.5 * abs(sin(hand_anim_timer * 3.0))
		origin_box.modulate.a = pulse

func open_menu():
	visible = true
	GameManager.time_frozen = true
	GameManager.is_inventory_open = true
	AudioManager.play_sfx("window_open")
	
	refresh_display()
	
	# Default cursor on Items section
	current_section = Section.ITEMS
	current_row = 0
	current_col = 0
	selected_origin.clear()
	update_cursor_position()
	update_description()

func close_menu():
	visible = false
	GameManager.is_inventory_open = false
	selected_origin.clear()
	if selection_box:
		selection_box.visible = false
	if origin_box:
		origin_box.visible = false
	cursor_sprite.visible = false
	AudioManager.play_sfx("window_close")
	menu_closed.emit()
	
	# Suppress action inputs for player and unfreeze after a frame to prevent bleed-through
	var p = get_tree().root.find_child("Player", true, false)
	if p and "input_suppress_timer" in p:
		p.input_suppress_timer = 0.25
	await get_tree().process_frame
	GameManager.time_frozen = false

func toggle_menu():
	if visible:
		close_menu()
	else:
		open_menu()

func refresh_display():
	if not visible:
		return
	
	var cap = GameManager.get_rucksack_capacity()
	
	# 1. Equipped Tool
	update_slot_visual(tool_equipped_slot, GameManager.equipped_tool, false)
	
	# 2. Held Item
	update_slot_visual(item_held_slot, GameManager.held_item, false)
	
	# 3. Tool Rucksack (8 slots: active 0..cap-1, locked cap..7)
	for i in range(8):
		if i < tool_slots_nodes.size():
			var is_locked = (i >= cap)
			var t_data = {}
			if not is_locked and i < GameManager.rucksack_tools.size():
				t_data = GameManager.rucksack_tools[i]
			update_slot_visual(tool_slots_nodes[i], t_data, is_locked)
	
	# 4. Item Rucksack (8 slots: active 0..cap-1, locked cap..7)
	for i in range(8):
		if i < item_slots_nodes.size():
			var is_locked = (i >= cap)
			var i_data = {}
			if not is_locked and i < GameManager.rucksack_items.size():
				i_data = GameManager.rucksack_items[i]
			update_slot_visual(item_slots_nodes[i], i_data, is_locked)
	
	update_description()
	update_cursor_position()

func update_slot_visual(slot_node: Control, item_data: Dictionary, is_locked: bool):
	if not is_instance_valid(slot_node):
		return
	
	var frame_rect: TextureRect = slot_node.get_node_or_null("Frame")
	var icon_rect: TextureRect = slot_node.get_node_or_null("Icon")
	var amt_label: Label = slot_node.get_node_or_null("Amount")
	
	if is_locked:
		slot_node.visible = false
		if frame_rect:
			frame_rect.visible = false
		if icon_rect:
			icon_rect.texture = null
			icon_rect.visible = false
		if amt_label:
			amt_label.visible = false
	else:
		slot_node.visible = true
		if frame_rect:
			frame_rect.visible = true
			frame_rect.texture = slot_unlocked_tex
		slot_node.modulate = Color(1, 1, 1, 1)
		
		if item_data.is_empty():
			if icon_rect:
				icon_rect.texture = null
				icon_rect.visible = false
			if amt_label:
				amt_label.visible = false
		else:
			var icon_id = item_data.get("icon_id", 457)
			var icon_path = GameManager.get_item_icon_path(icon_id)
			if icon_rect:
				if ResourceLoader.exists(icon_path):
					icon_rect.texture = load(icon_path)
					icon_rect.visible = true
				else:
					icon_rect.visible = false
			
			var amt = item_data.get("amount", 1)
			if amt_label:
				if amt > 1:
					amt_label.text = "x%d" % amt
					amt_label.visible = true
				else:
					amt_label.visible = false

func is_slot_selected(slot_node: Control) -> bool:
	if selected_origin.is_empty():
		return false
	var active_slot = get_slot_control(selected_origin["section"], selected_origin["row"], selected_origin["col"])
	return active_slot == slot_node

func _input(event: InputEvent):
	if not visible:
		return
	
	# Consume all keys while menu is open so nothing leaks through to gameplay
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		
		if event.keycode in [KEY_I, KEY_ESCAPE, KEY_X, KEY_B]:
			if not selected_origin.is_empty():
				selected_origin.clear()
				AudioManager.play_sfx("cancel")
				refresh_display()
			else:
				close_menu()
			return
		
		elif event.keycode in [KEY_Z, KEY_ENTER, KEY_SPACE]:
			handle_select_action()
			return
		
		elif event.keycode in [KEY_A, KEY_LEFT]:
			navigate_horizontal(-1)
			return
		
		elif event.keycode in [KEY_D, KEY_RIGHT]:
			navigate_horizontal(1)
			return
		
		elif event.keycode in [KEY_W, KEY_UP]:
			navigate_vertical(-1)
			return
		
		elif event.keycode in [KEY_S, KEY_DOWN]:
			navigate_vertical(1)
			return

func _max_unlocked_row() -> int:
	var cap := GameManager.get_rucksack_capacity()
	return 2 if cap > 4 else 1

func _is_grid_pos_unlocked(row: int, col: int) -> bool:
	if row == 0:
		return true
	if row < 1 or row > 2 or col < 0 or col > 3:
		return false
	var idx := (row - 1) * 4 + col
	return idx < GameManager.get_rucksack_capacity()

func _max_col_for_row(row: int) -> int:
	if row == 0:
		return 0
	var cap := GameManager.get_rucksack_capacity()
	var rem := cap - (row - 1) * 4
	return clampi(rem - 1, -1, 3)

func navigate_horizontal(dir: int):
	if current_row == 0:
		# Top slot row: toggle between Tools Equipped and Items In-Hand
		if dir < 0 and current_section == Section.ITEMS:
			current_section = Section.TOOLS
			AudioManager.play_sfx("cursor")
		elif dir > 0 and current_section == Section.TOOLS:
			current_section = Section.ITEMS
			AudioManager.play_sfx("cursor")
	else:
		# In Rucksack grid (respeitando slots desbloqueados)
		var next_col = current_col + dir
		var max_col := _max_col_for_row(current_row)
		if next_col < 0:
			if current_section == Section.ITEMS and max_col >= 0:
				current_section = Section.TOOLS
				current_col = max_col
				AudioManager.play_sfx("cursor")
		elif next_col > max_col:
			if current_section == Section.TOOLS:
				current_section = Section.ITEMS
				current_col = 0
				AudioManager.play_sfx("cursor")
		elif _is_grid_pos_unlocked(current_row, next_col):
			current_col = next_col
			AudioManager.play_sfx("cursor")
	
	update_cursor_position()
	update_description()

func navigate_vertical(dir: int):
	var next_row = current_row + dir
	if next_row >= 0 and next_row <= _max_unlocked_row():
		current_row = next_row
		if current_row > 0:
			var max_col := _max_col_for_row(current_row)
			if max_col >= 0 and current_col > max_col:
				current_col = max_col
		AudioManager.play_sfx("cursor")
		update_cursor_position()
		update_description()

func update_cursor_position():
	var target_slot: Control = get_active_slot_control()
	if target_slot:
		cursor_sprite.visible = true
		cursor_sprite.global_position = Vector2(target_slot.global_position.x - 19, target_slot.global_position.y + 3)
		
		if selection_box:
			selection_box.visible = true
			selection_box.global_position = target_slot.global_position - Vector2(3, 3)
	else:
		cursor_sprite.visible = false
		if selection_box:
			selection_box.visible = false
	
	if origin_box:
		if not selected_origin.is_empty():
			var orig_slot = get_slot_control(selected_origin["section"], selected_origin["row"], selected_origin["col"])
			if orig_slot:
				origin_box.visible = true
				origin_box.global_position = orig_slot.global_position - Vector2(3, 3)
			else:
				origin_box.visible = false
		else:
			origin_box.visible = false

func get_active_slot_control() -> Control:
	return get_slot_control(current_section, current_row, current_col)

func get_slot_control(sec: Section, row: int, col: int) -> Control:
	if sec == Section.TOOLS:
		if row == 0:
			return tool_equipped_slot
		else:
			var idx = (row - 1) * 4 + col
			if idx >= 0 and idx < tool_slots_nodes.size():
				return tool_slots_nodes[idx]
	else:
		if row == 0:
			return item_held_slot
		else:
			var idx = (row - 1) * 4 + col
			if idx >= 0 and idx < item_slots_nodes.size():
				return item_slots_nodes[idx]
	return null

func is_active_slot_locked() -> bool:
	if current_row == 0:
		return false
	var cap = GameManager.get_rucksack_capacity()
	var idx = (current_row - 1) * 4 + current_col
	return idx >= cap

func get_active_item_data() -> Dictionary:
	if current_row == 0:
		if current_section == Section.TOOLS:
			return GameManager.equipped_tool
		else:
			return GameManager.held_item
	else:
		var cap = GameManager.get_rucksack_capacity()
		var idx = (current_row - 1) * 4 + current_col
		if idx >= cap:
			return {} # Locked
		if current_section == Section.TOOLS:
			if idx < GameManager.rucksack_tools.size():
				return GameManager.rucksack_tools[idx]
		else:
			if idx < GameManager.rucksack_items.size():
				return GameManager.rucksack_items[idx]
	return {}

func update_description():
	if is_active_slot_locked():
		item_name_label.text = "Locked Slot"
		var cap = GameManager.get_rucksack_capacity()
		item_desc_label.text = "Capacity: %d items.
Expand your rucksack at the Supermarket!" % cap
		return
	
	var item = get_active_item_data()
	if item.is_empty():
		item_name_label.text = ""
		item_desc_label.text = "Empty Slot"
	else:
		var amt = item.get("amount", 1)
		var item_name = String(item.get("name", ""))
		var name_str = item_name
		if amt > 1:
			name_str += "  x%d" % amt
		if bool(item.get("wrapped", false)):
			name_str += " [Wrapped]"
		
		item_name_label.text = name_str

		# A descricao extraida da ROM comeca repetindo o nome do item;
		# remove a primeira linha para nao duplicar o nome na caixa.
		var desc_text := String(item.get("desc", ""))
		var desc_lines := desc_text.split("\n")
		if desc_lines.size() > 1 and String(desc_lines[0]).strip_edges() == item_name:
			desc_lines.remove_at(0)
			desc_text = "\n".join(desc_lines)
		item_desc_label.text = desc_text

func handle_select_action():
	if is_active_slot_locked():
		AudioManager.play_sfx("error_buzzer")
		return
	
	if selected_origin.is_empty():
		var data = get_active_item_data()
		if data.is_empty():
			AudioManager.play_sfx("error_buzzer")
			return
		
		# Pick up item/tool to move or swap
		selected_origin = {
			"section": current_section,
			"row": current_row,
			"col": current_col
		}
		AudioManager.play_sfx("select")
		refresh_display()
	else:
		# Clicar no mesmo slot cancela a seleção
		if selected_origin["section"] == current_section and selected_origin["row"] == current_row and selected_origin["col"] == current_col:
			selected_origin.clear()
			AudioManager.play_sfx("cancel")
			refresh_display()
			return

		# Cannot swap across sections
		if selected_origin["section"] != current_section:
			AudioManager.play_sfx("error_buzzer")
			return
		
		# Execute Move / Swap
		execute_swap(selected_origin, {
			"section": current_section,
			"row": current_row,
			"col": current_col
		})
		selected_origin.clear()
		AudioManager.play_sfx("select")
		refresh_display()

func execute_swap(orig: Dictionary, dest: Dictionary):
	if orig["section"] != dest["section"]:
		AudioManager.play_sfx("error_buzzer")
		return
	
	var cap = GameManager.get_rucksack_capacity()
	
	if orig["section"] == Section.TOOLS:
		var orig_is_top = (orig["row"] == 0)
		var dest_is_top = (dest["row"] == 0)
		var orig_idx = (orig["row"] - 1) * 4 + orig["col"] if not orig_is_top else -1
		var dest_idx = (dest["row"] - 1) * 4 + dest["col"] if not dest_is_top else -1
		
		if not dest_is_top and dest_idx >= cap:
			AudioManager.play_sfx("error_buzzer")
			return
		if not orig_is_top and orig_idx >= cap:
			AudioManager.play_sfx("error_buzzer")
			return
		
		if orig_is_top and dest_is_top:
			return
		
		if orig_is_top:
			GameManager.equip_tool_from_rucksack(dest_idx)
		elif dest_is_top:
			GameManager.equip_tool_from_rucksack(orig_idx)
		else:
			var temp = GameManager.rucksack_tools[orig_idx]
			GameManager.rucksack_tools[orig_idx] = GameManager.rucksack_tools[dest_idx]
			GameManager.rucksack_tools[dest_idx] = temp
			GameManager.inventory_changed.emit()
	
	else:
		var orig_is_top = (orig["row"] == 0)
		var dest_is_top = (dest["row"] == 0)
		var orig_idx = (orig["row"] - 1) * 4 + orig["col"] if not orig_is_top else -1
		var dest_idx = (dest["row"] - 1) * 4 + dest["col"] if not dest_is_top else -1
		
		if not dest_is_top and dest_idx >= cap:
			AudioManager.play_sfx("error_buzzer")
			return
		if not orig_is_top and orig_idx >= cap:
			AudioManager.play_sfx("error_buzzer")
			return
		
		if orig_is_top and dest_is_top:
			return
		
		if orig_is_top:
			GameManager.hold_item_from_rucksack(dest_idx)
		elif dest_is_top:
			GameManager.hold_item_from_rucksack(orig_idx)
		else:
			var temp = GameManager.rucksack_items[orig_idx]
			GameManager.rucksack_items[orig_idx] = GameManager.rucksack_items[dest_idx]
			GameManager.rucksack_items[dest_idx] = temp
			GameManager.inventory_changed.emit()
