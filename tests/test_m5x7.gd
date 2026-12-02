extends SceneTree

func _init():
	call_deferred("_run_m5x7_test")

func _run_m5x7_test():
	var root_node = Control.new()
	root_node.custom_minimum_size = Vector2(240, 160)
	root.add_child(root_node)
	
	var font_m5x7 = load("res://assets/fonts/m5x7.ttf")
	var bg_tex = load("res://assets/ui/dialogue/dialogue_box_clean.png")
	var name_box_tex = load("res://assets/ui/dialogue/nameplate_box.png")
	
	var sample_text = "This is tomorrow's forecast!\nA typhoon will be passing through, so lock\nall doors and windows, and put your\nanimals in the Barn!"
	var menu_text = "Control Pad: change channels.\n▲: Weather forecast    ▼: Life on the Farm\n◄: Variety programs    ►: News\nB Button: Turn off TV"
	
	var configs = [
		{"size": 16, "spacing": -3, "name": "m5x7_sz16_sp_neg3"},
		{"size": 16, "spacing": -4, "name": "m5x7_sz16_sp_neg4"},
		{"size": 16, "spacing": -5, "name": "m5x7_sz16_sp_neg5"},
	]
	
	for cfg in configs:
		for child in root_node.get_children():
			child.queue_free()
		await process_frame
		
		# Main Box
		var main_box = TextureRect.new()
		main_box.texture = bg_tex
		main_box.position = Vector2(6, 88)
		main_box.size = Vector2(228, 66)
		root_node.add_child(main_box)
		
		# Message Label inside Main Box
		var msg = Label.new()
		msg.position = Vector2(10, 6)
		msg.size = Vector2(208, 54)
		msg.add_theme_font_override("font", font_m5x7)
		msg.add_theme_font_size_override("font_size", cfg["size"])
		msg.add_theme_constant_override("line_spacing", cfg["spacing"])
		msg.add_theme_color_override("font_color", Color(0.12, 0.12, 0.12, 1))
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD
		msg.text = sample_text
		main_box.add_child(msg)
		
		# Header Box on top-right
		var head_box = TextureRect.new()
		head_box.texture = name_box_tex
		head_box.position = Vector2(130, 73)
		head_box.size = Vector2(104, 16)
		root_node.add_child(head_box)
		
		var head_lbl = Label.new()
		head_lbl.position = Vector2(4, 1)
		head_lbl.size = Vector2(96, 14)
		head_lbl.add_theme_font_override("font", font_m5x7)
		head_lbl.add_theme_font_size_override("font_size", 16)
		head_lbl.add_theme_color_override("font_color", Color(0.12, 0.12, 0.12, 1))
		head_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		head_lbl.text = "WEATHER FORECAST"
		head_box.add_child(head_lbl)
		
		for f in range(3):
			await process_frame
			
		var img = root.get_viewport().get_texture().get_image()
		img.save_png("res://test_" + cfg["name"] + ".png")
		print("Saved test_" + cfg["name"] + ".png")
		
	quit()
