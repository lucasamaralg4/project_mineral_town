extends SceneTree

func _init():
	call_deferred("_run_font_test")

func _run_font_test():
	var root_node = Control.new()
	root_node.custom_minimum_size = Vector2(240, 160)
	root.add_child(root_node)
	
	var font = load("res://assets/fonts/retro_font.ttf")
	var bg_tex = load("res://assets/ui/dialogue/dialogue_box_clean.png")
	
	var sample_text = "Control Pad: change channels.\n▲: Weather forecast    ▼: Life on the Farm\n◄: Variety programs    ►: News\nB Button: Turn off TV"
	
	# Test configurations: (font_size, line_spacing, top_y, height)
	var configs = [
		{"size": 8, "spacing": 0, "name": "sz8_sp0"},
		{"size": 8, "spacing": -1, "name": "sz8_sp_neg1"},
		{"size": 8, "spacing": -2, "name": "sz8_sp_neg2"},
		{"size": 7, "spacing": 0, "name": "sz7_sp0"},
		{"size": 7, "spacing": -1, "name": "sz7_sp_neg1"},
	]
	
	for cfg in configs:
		# Clear children
		for child in root_node.get_children():
			child.queue_free()
		await process_frame
		
		var box = TextureRect.new()
		box.texture = bg_tex
		box.position = Vector2(6, 88)
		box.size = Vector2(228, 66)
		root_node.add_child(box)
		
		var header = Label.new()
		header.position = Vector2(12, 4)
		header.size = Vector2(204, 12)
		header.add_theme_font_override("font", font)
		header.add_theme_font_size_override("font_size", 8)
		header.add_theme_color_override("font_color", Color(0.85, 0.35, 0.1, 1))
		header.text = "TELEVISION"
		box.add_child(header)
		
		var msg = Label.new()
		msg.position = Vector2(12, 16)
		msg.size = Vector2(204, 46)
		msg.add_theme_font_override("font", font)
		msg.add_theme_font_size_override("font_size", cfg["size"])
		msg.add_theme_constant_override("line_spacing", cfg["spacing"])
		msg.add_theme_color_override("font_color", Color(0.12, 0.12, 0.12, 1))
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD
		msg.text = sample_text
		box.add_child(msg)
		
		for f in range(3):
			await process_frame
			
		var img = root.get_viewport().get_texture().get_image()
		img.save_png("res://test_font_" + cfg["name"] + ".png")
		print("Saved test_font_" + cfg["name"] + ".png")
		
	quit()
