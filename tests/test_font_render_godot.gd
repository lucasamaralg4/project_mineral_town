extends SceneTree

func _init():
	call_deferred("_run")

func _run():
	var root_node = Control.new()
	root_node.custom_minimum_size = Vector2(480, 320)
	root.add_child(root_node)
	
	var bg = ColorRect.new()
	bg.size = Vector2(480, 320)
	bg.color = Color(0.95, 0.92, 0.82, 1.0)
	root_node.add_child(bg)
	
	var fonts = {
		"lanapixel": load("res://assets/fonts/lanapixel.ttf"),
		"pixeloperator": load("res://assets/fonts/PixelOperator.ttf"),
		"m5x7": load("res://assets/fonts/m5x7.ttf"),
	}
	
	var tests = [
		{"font": "lanapixel", "size": 11, "y": 10},
		{"font": "lanapixel", "size": 12, "y": 70},
		{"font": "pixeloperator", "size": 16, "y": 130},
		{"font": "m5x7", "size": 16, "y": 190},
		{"font": "m5x7", "size": 14, "y": 250},
	]
	
	var sample_text = "Control Pad: change channels.\n▲: Weather forecast   ▼: Life on Farm"
	
	for t in tests:
		var f = fonts[t["font"]]
		var lbl = Label.new()
		lbl.position = Vector2(10, t["y"])
		lbl.size = Vector2(460, 50)
		lbl.add_theme_font_override("font", f)
		lbl.add_theme_font_size_override("font_size", t["size"])
		lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1, 1.0))
		lbl.text = "[%s @ sz %d]\n%s" % [t["font"], t["size"], sample_text]
		root_node.add_child(lbl)
		
	for i in range(5):
		await process_frame
		
	var img = root.get_viewport().get_texture().get_image()
	img.save_png("C:/Users/lucas/.gemini/antigravity/brain/56bd546f-9137-4a4e-a09f-4f142f2c9c88/godot_actual_font_rasterization.png")
	print("Saved godot_actual_font_rasterization.png!")
	quit()
