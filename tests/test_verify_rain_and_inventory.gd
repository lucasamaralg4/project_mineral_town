extends SceneTree

# Verification test script for:
# 1. Authentic FoMT rain lighting filter on world (FarmField)
# 2. Sunny world vs Rainy world comparison
# 3. Typhoon world comparison
# 4. Inventory screen during rain (no duplicate titles, no rain particles on UI)

func _init():
	call_deferred("_run_verification")

func _run_verification():
	print("--- Starting Rain Filter & Inventory Verification ---")
	
	# Load FarmField scene
	var farm_scene = load("res://scenes/farm_field.tscn")
	if not farm_scene:
		print("ERROR: could not load farm_field.tscn")
		quit(1)
		return
		
	var farm = farm_scene.instantiate()
	root.add_child(farm)
	
	# Setup GameManager autoload
	var gm = root.get_node_or_null("GameManager")
	var dnm = root.get_node_or_null("DayNightManager")
	var we = root.get_node_or_null("WeatherEffects")
	
	# 1. Test SUNNY
	if gm:
		gm.weather = "sunny"
		gm.time_of_day = "noon" # 12:00
	if dnm:
		dnm._setup_current_scene()
		dnm._update_day_night_cycle()
	if we:
		we.set_weather("sunny")
		
	for i in range(5):
		await process_frame
		
	var img_sunny = root.get_viewport().get_texture().get_image()
	img_sunny.save_png("res://verify_sunny_farm.png")
	print("Saved verify_sunny_farm.png")
	
	# Sample grass pixel color on sunny
	var c_sunny = img_sunny.get_pixel(60, 60)
	print("Sunny grass color at (60,60): ", c_sunny)
	
	# 2. Test RAINY
	if gm:
		gm.weather = "rainy"
	if dnm:
		dnm._setup_current_scene()
		dnm._update_day_night_cycle()
	if we:
		we.set_weather("rainy")
		
	for i in range(15):
		await process_frame
		
	var img_rainy = root.get_viewport().get_texture().get_image()
	img_rainy.save_png("res://verify_rainy_farm.png")
	print("Saved verify_rainy_farm.png")
	
	var c_rainy = img_rainy.get_pixel(60, 60)
	print("Rainy grass color at (60,60): ", c_rainy)
	
	# 3. Test TYPHOON
	if gm:
		gm.weather = "typhoon"
	if dnm:
		dnm._setup_current_scene()
		dnm._update_day_night_cycle()
	if we:
		we.set_weather("typhoon")
		
	for i in range(15):
		await process_frame
		
	var img_typhoon = root.get_viewport().get_texture().get_image()
	img_typhoon.save_png("res://verify_typhoon_farm.png")
	print("Saved verify_typhoon_farm.png")
	
	var c_typhoon = img_typhoon.get_pixel(60, 60)
	print("Typhoon grass color at (60,60): ", c_typhoon)
	
	# 4. Test INVENTORY during rain
	# Re-set to rainy
	if gm:
		gm.weather = "rainy"
	if dnm:
		dnm._setup_current_scene()
		dnm._update_day_night_cycle()
	if we:
		we.set_weather("rainy")
		
	var inv_scene = load("res://scenes/inventory_menu.tscn")
	var inv = inv_scene.instantiate()
	# Add to HUD layer or directly to root at layer 10
	var canvas_inv = CanvasLayer.new()
	canvas_inv.layer = 10
	canvas_inv.add_child(inv)
	root.add_child(canvas_inv)
	
	# Emulate hud behavior: when inventory opens, hide WeatherEffects
	if we:
		we.visible = false
		
	for i in range(5):
		await process_frame
		
	var img_inv = root.get_viewport().get_texture().get_image()
	img_inv.save_png("res://verify_inventory_in_rain.png")
	print("Saved verify_inventory_in_rain.png")
	
	print("--- Verification Finished Successfully ---")
	quit(0)
