extends SceneTree

func _init():
	call_deferred("_run")

func _run():
	var node = Control.new()
	node.custom_minimum_size = Vector2(240, 160)
	root.add_child(node)
	
	var rect = ColorRect.new()
	rect.color = Color(1.0, 1.0, 1.0, 1.0)
	rect.size = Vector2(240, 160)
	node.add_child(rect)
	
	var cm = CanvasModulate.new()
	cm.color = Color(0.2, 0.2, 0.8, 1.0)
	node.add_child(cm)
	
	for i in range(5):
		await process_frame
		
	var img = root.get_viewport().get_texture().get_image()
	img.save_png("C:/Users/lucas/.gemini/antigravity/brain/56bd546f-9137-4a4e-a09f-4f142f2c9c88/test_canvas_modulate_pure.png")
	print("Center pixel: ", img.get_pixel(120, 80))
	quit()
