extends SceneTree

func _init():
	call_deferred("_run_hud_inv_test")

func _run_hud_inv_test():
	var font = load("res://assets/fonts/m5x7.ttf")
	
	# 1. Test HUD
	var hud_scene = load("res://scenes/hud.tscn").instantiate()
	root.add_child(hud_scene)
	
	for i in range(5):
		await process_frame
		
	var img_hud = root.get_viewport().get_texture().get_image()
	img_hud.save_png("res://test_m5x7_hud.png")
	print("Saved test_m5x7_hud.png")
	
	# 2. Test Inventory
	hud_scene.toggle_inventory()
	for i in range(5):
		await process_frame
		
	var img_inv = root.get_viewport().get_texture().get_image()
	img_inv.save_png("res://test_m5x7_inv.png")
	print("Saved test_m5x7_inv.png")
	
	quit()
