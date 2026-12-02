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
	
	# Set tool to Hammer (like in user image 2!)
	gm.equipped_tool = gm.get_item_def("Hammer")
	gm.tool_equipped_changed.emit(gm.equipped_tool)
	
	# Set weather to Sunny
	gm.weather = "Sunny"
	gm.weather_changed.emit(gm.weather)
	
	# Advance to Spring 2 Mon AM 6:00
	gm.season = 0 # Spring
	gm.day = 2
	gm.weekday = 1
	gm.hour = 6
	gm.minute = 0
	gm.time_tick.emit(gm.SEASON_NAMES[gm.season], gm.day, gm.WEEKDAY_NAMES[gm.weekday], gm.hour, gm.minute)
	
	for i in range(10):
		await process_frame
	
	# Capture screenshot 1: Spring with Hammer
	var img1 = root.get_viewport().get_texture().get_image()
	img1.save_png("screenshot_hud_hammer_spring.png")
	print("Saved screenshot_hud_hammer_spring.png!")
	
	# Now let's set to Summer 3 Sun PM 9:40 (EXACTLY matching user image 2!)
	gm.season = 1 # Summer
	gm.day = 3
	gm.weekday = 0 # Sunday
	gm.hour = 21 # 9 PM
	gm.minute = 40
	gm.time_tick.emit(gm.SEASON_NAMES[gm.season], gm.day, gm.WEEKDAY_NAMES[gm.weekday], gm.hour, gm.minute)
	
	for i in range(10):
		await process_frame
	
	# Capture screenshot 2: Summer with Hammer PM 9:40 (1:1 replica of user image 2!)
	var img2 = root.get_viewport().get_texture().get_image()
	img2.save_png("screenshot_hud_exact_user_match.png")
	print("Saved screenshot_hud_exact_user_match.png!")
	
	# Also test switching tool to Watering Can
	gm.equipped_tool = gm.get_item_def("WateringCan")
	gm.tool_equipped_changed.emit(gm.equipped_tool)
	for i in range(5):
		await process_frame
	
	var img3 = root.get_viewport().get_texture().get_image()
	img3.save_png("screenshot_hud_wateringcan.png")
	print("Saved screenshot_hud_wateringcan.png!")
	
	quit()
