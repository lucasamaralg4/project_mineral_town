extends SceneTree

func _init():
	call_deferred("_run")

func _run():
	var farm_scene = load("res://scenes/farm_field.tscn").instantiate()
	root.add_child(farm_scene)
	
	for i in range(15):
		await process_frame
	
	var gm = root.get_node("/root/GameManager")
	var hud = root.get_node("/root/HUD")
	
	# Add cookies to held_item and rucksack
	gm.held_item = gm.get_item_def("cookies")
	gm.rucksack_items[0] = gm.get_item_def("chocolate_cookies")
	gm.rucksack_items[1] = gm.get_item_def("cookies")
	gm.held_item_changed.emit(gm.held_item)
	gm.inventory_changed.emit()
	
	hud.toggle_inventory()
	
	for i in range(15):
		await process_frame
	
	var img = root.get_viewport().get_texture().get_image()
	img.save_png("screenshot_inventory_new_selection.png")
	print("Saved screenshot_inventory_new_selection.png!")
	
	var inv = hud.get_node("InventoryMenu")
	inv.navigate_vertical(1) # row 1, col 0 (chocolate cookies)
	for i in range(10):
		await process_frame
	
	var img2 = root.get_viewport().get_texture().get_image()
	img2.save_png("screenshot_inventory_navigate_row1.png")
	print("Saved screenshot_inventory_navigate_row1.png!")
	
	inv.handle_select_action() # select chocolate cookies to swap
	inv.navigate_horizontal(1) # move cursor to col 1 (cookies)
	for i in range(10):
		await process_frame
	
	var img3 = root.get_viewport().get_texture().get_image()
	img3.save_png("screenshot_inventory_swap_origin.png")
	print("Saved screenshot_inventory_swap_origin.png!")
	
	quit()
