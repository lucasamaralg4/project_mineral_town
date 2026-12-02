extends SceneTree

func _init():
	call_deferred("_run_comparison")

func _run_comparison():
	var root_node = Control.new()
	root_node.custom_minimum_size = Vector2(240, 160)
	root.add_child(root_node)
	
	var font_retro = load("res://assets/fonts/retro_font.ttf")
	var font_pixelify = load("res://assets/fonts/pixelify_font.ttf")
	var bg_tex = load("res://assets/ui/dialogue/dialogue_box_clean.png")
	
	# Create header box texture (104x16)
	var name_box_tex = load("res://assets/ui/dialogue/nameplate_box.png")
	
	var sample_text = "This is tomorrow's forecast!\nA typhoon will be passing through, so lock\nall doors and windows, and put your\nanimals in the Barn!"
	
	var tests = [
		{"name": "pixelify_sz8", "font": font_pixelify, "sz": 8, "sp": -1},
		{"name": "pixelify_sz9", "font": font_pixelify, "sz": 9, "sp": -2},
		{"name": "retro_sz8", "font": font_retro, "sz": 8, "sp": -1},
	]
	
	for t in tests:
		for child in root_node.get_children():
			child.queue_free()
		await process_frame
		
		# Main Box
		var main_box = TextureRect.new()
		main_box.texture = bg_tex
		main_box.position = Vector2(6, 88)
		main_box.size = Vector2(228, 66)
		root_node.add_child(main_box)
		
		# Message Label inside Main Box (full height, starting at top!)
		var msg = Label.new()
		msg.position = Vector2(10, 8)
		msg.size = Vector2(208, 50)
		msg.add_theme_font_override("font", t["font"])
		msg.add_theme_font_size_override("font_size", t["sz"])
		msg.add_theme_constant_override("line_spacing", t["sp"])
		msg.add_theme_color_override("font_color", Color(0.12, 0.12, 0.12, 1))
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD
		msg.text = sample_text
		main_box.add_child(msg)
		
		# Header Box on top-right (x = 234 - 104 = 130, y = 88 - 16 + 1 = 73)
		var head_box = TextureRect.new()
		head_box.texture = name_box_tex
		head_box.position = Vector2(130, 73)
		head_box.size = Vector2(104, 16)
		root_node.add_child(head_box)
		
		var head_lbl = Label.new()
		head_lbl.position = Vector2(4, 2)
		head_lbl.size = Vector2(96, 12)
		head_lbl.add_theme_font_override("font", t["font"])
		head_lbl.add_theme_font_size_override("font_size", t["sz"])
		head_lbl.add_theme_color_override("font_color", Color(0.85, 0.35, 0.1, 1))
		head_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		head_lbl.text = "WEATHER FORECAST"
		head_box.add_child(head_lbl)
		
		for f in range(3):
			await process_frame
			
		var img = root.get_viewport().get_texture().get_image()
		img.save_png("res://test_nameplate_" + t["name"] + ".png")
		print("Saved test_nameplate_" + t["name"] + ".png")
		
	quit()
