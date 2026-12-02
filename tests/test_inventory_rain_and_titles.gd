extends SceneTree

func _init():
	call_deferred("_run_test")

func _run_test():
	var farm_scene = load("res://scenes/farm_field.tscn").instantiate()
	root.add_child(farm_scene)
	
	for i in range(15):
		await process_frame
		
	var gm = root.get_node("/root/GameManager")
	var hud = root.get_node("/root/HUD")
	var we = root.get_node("/root/WeatherEffects")
	
	# Set rainy weather
	gm.weather = "Rainy"
	gm.weather_changed.emit("Rainy")
	
	for i in range(10):
		await process_frame
		
	# Check rain emitting
	assert(we.rain_particles.emitting, "Rain particles should be emitting in rain!")
	print("PASS: Rain particles active on farm field.")
	
	# Take outdoor rain screenshot
	var img_outdoor = root.get_viewport().get_texture().get_image()
	img_outdoor.save_png("C:/Users/lucas/.gemini/antigravity/brain/56bd546f-9137-4a4e-a09f-4f142f2c9c88/screenshot_rain_outdoor.png")
	
	# Open inventory
	hud.toggle_inventory()
	
	for i in range(10):
		await process_frame
		
	assert(hud.inventory_menu.visible, "Inventory menu should be visible!")
	print("PASS: Inventory menu opened.")
	
	# Capture screenshot of inventory while raining in the world
	var img_inv = root.get_viewport().get_texture().get_image()
	img_inv.save_png("C:/Users/lucas/.gemini/antigravity/brain/56bd546f-9137-4a4e-a09f-4f142f2c9c88/screenshot_inventory_in_rain.png")
	print("Saved screenshot_inventory_in_rain.png!")
	
	# Close inventory
	hud.toggle_inventory()
	
	for i in range(10):
		await process_frame
		
	assert(not hud.inventory_menu.visible, "Inventory menu should be closed!")
	assert(we.visible, "WeatherEffects should be visible again after inventory closes!")
	print("PASS: Inventory closed and rain restored.")
	
	quit()
