extends SceneTree

func _init():
	call_deferred("_run_test")

func _run_test():
	var root_node = Control.new()
	root_node.custom_minimum_size = Vector2(240, 160)
	root.add_child(root_node)
	
	var font_retro = load("res://assets/fonts/retro_font.ttf")
	var font_pixelify = load("res://assets/fonts/pixelify_font.ttf")
	var bg_tex = load("res://assets/ui/dialogue/dialogue_box_clean.png")
	
	# Authentic 4-line and 3-line texts from the game
	var test_typhoon = "This is tomorrow's forecast!\nA typhoon will be passing through, so lock\nall doors and windows, and put your\nanimals in the Barn!"
	var test_menu = "Control Pad: change channels.\n▲: Weather forecast    ▼: Life on the Farm\n◄: Variety programs    ►: News\nB Button: Turn off TV"
	
	var configs = [
		{"font": font_pixelify, "size": 8, "spacing": -2, "name": "pixelify_sz8_sp_neg2"},
		{"font": font_pixelify, "size": 8, "spacing": -1, "name": "pixelify_sz8_sp_neg1"},
		{"font": font_pixelify, "size": 9, "spacing": -2, "name": "pixelify_sz9_sp_neg2"},
		{"font": font_retro, "size": 8, "spacing": -2, "name": "retro_sz8_sp_neg2"},
		{"font": font_retro, "size": 9, "spacing": -2, "name": "retro_sz9_sp_neg2"},
	]
	
	for cfg in configs:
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
		header.add_theme_font_override("font", cfg["font"])
		header.add_theme_font_size_override("font_size", 8)
		header.add_theme_color_override("font_color", Color(0.85, 0.35, 0.1, 1))
		header.text = "WEATHER FORECAST"
		box.add_child(header)
		
		var msg = Label.new()
		msg.position = Vector2(12, 16)
		msg.size = Vector2(204, 46)
		msg.add_theme_font_override("font", cfg["font"])
		msg.add_theme_font_size_override("font_size", cfg["size"])
		msg.add_theme_constant_override("line_spacing", cfg["spacing"])
		msg.add_theme_color_override("font_color", Color(0.12, 0.12, 0.12, 1))
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD
		msg.text = test_typhoon
		box.add_child(msg)
		
		for f in range(3):
			await process_frame
			
		var img = root.get_viewport().get_texture().get_image()
		img.save_png("res://compare_" + cfg["name"] + ".png")
		print("Saved compare_" + cfg["name"] + ".png")
		
	quit()
