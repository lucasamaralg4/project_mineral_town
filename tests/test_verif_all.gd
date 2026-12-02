extends SceneTree

func _init():
	call_deferred("_run")

func _run():
	var farm_scene = load("res://scenes/farm_field.tscn").instantiate()
	root.add_child(farm_scene)
	
	for i in range(15):
		await process_frame
		
	var gm = root.get_node("/root/GameManager")
	var dnm = root.get_node("/root/DayNightManager")
	var we = root.get_node("/root/WeatherEffects")
	var hud = root.get_node_or_null("/root/HUD")
	
	# Test 1: Sunny Day at 12:00
	gm.weather = "Sunny"
	gm.hour = 12
	gm.minute = 0
	dnm.update_lighting(true)
	if we:
		we.update_weather_state()
	
	for i in range(5):
		await process_frame
		
	var img_sunny = root.get_viewport().get_texture().get_image()
	img_sunny.save_png("C:/Users/lucas/.gemini/antigravity/brain/56bd546f-9137-4a4e-a09f-4f142f2c9c88/verif_sunny.png")
	
	# Test 2: Rainy Day at 12:00
	gm.weather = "Rainy"
	gm.weather_changed.emit("Rainy")
	dnm.update_lighting(true)
	if we:
		we.update_weather_state()
		
	for i in range(10):
		await process_frame
		
	var img_rainy = root.get_viewport().get_texture().get_image()
	img_rainy.save_png("C:/Users/lucas/.gemini/antigravity/brain/56bd546f-9137-4a4e-a09f-4f142f2c9c88/verif_rainy.png")
	
	# Test 3: Typhoon
	gm.weather = "Typhoon"
	gm.weather_changed.emit("Typhoon")
	dnm.update_lighting(true)
	if we:
		we.update_weather_state()
		
	for i in range(10):
		await process_frame
		
	var img_typhoon = root.get_viewport().get_texture().get_image()
	img_typhoon.save_png("C:/Users/lucas/.gemini/antigravity/brain/56bd546f-9137-4a4e-a09f-4f142f2c9c88/verif_typhoon.png")
	
	# Test 4: Open Inventory in Rain
	if hud:
		hud.toggle_inventory()
	else:
		var inv_scene = load("res://scenes/inventory_menu.tscn").instantiate()
		var cl = CanvasLayer.new()
		cl.layer = 10
		cl.add_child(inv_scene)
		root.add_child(cl)
		if we:
			we.visible = false
			
	for i in range(5):
		await process_frame
		
	var img_inv = root.get_viewport().get_texture().get_image()
	img_inv.save_png("C:/Users/lucas/.gemini/antigravity/brain/56bd546f-9137-4a4e-a09f-4f142f2c9c88/verif_inv_rain.png")
	
	print("SUCCESS: All verification images saved successfully!")
	quit()
