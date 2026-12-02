extends SceneTree

func _init():
	call_deferred("_run")

func _run():
	var tv_scene = load("res://scenes/tv_dialog.tscn").instantiate()
	root.add_child(tv_scene)
	
	# Open TV
	tv_scene.open_tv()
	
	for i in range(5):
		await process_frame
		
	var img = root.get_viewport().get_texture().get_image()
	img.save_png("C:/Users/lucas/.gemini/antigravity/brain/56bd546f-9137-4a4e-a09f-4f142f2c9c88/current_tv_dialog_capture.png")
	print("Saved current_tv_dialog_capture.png!")
	quit()
