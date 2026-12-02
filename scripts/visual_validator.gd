extends SceneTree

# Visual Validator - Takes high-fidelity screenshots of scenes to verify rendering

func _init():
	print("[Validator] Starting visual validation...")
	run_validation()

func run_validation():
	# 1. Load Farm House
	var house_scene = load("res://scenes/farm_house.tscn").instantiate()
	root.add_child(house_scene)
	
	# Wait for rendering
	for i in range(15):
		await process_frame
	
	var img1 = root.get_viewport().get_texture().get_image()
	if img1:
		img1.save_png("D:/PessoalVM/HMFoMT/HMFoMT_Godot/farm_house_rendered.png")
		print("[Validator] Saved farm_house_rendered.png!")
	
	house_scene.queue_free()
	for i in range(5):
		await process_frame
	
	# 2. Load Farm Field
	var field_scene = load("res://scenes/farm_field.tscn").instantiate()
	root.add_child(field_scene)
	
	for i in range(15):
		await process_frame
	
	var img2 = root.get_viewport().get_texture().get_image()
	if img2:
		img2.save_png("D:/PessoalVM/HMFoMT/HMFoMT_Godot/farm_field_rendered.png")
		print("[Validator] Saved farm_field_rendered.png!")
	
	quit()
