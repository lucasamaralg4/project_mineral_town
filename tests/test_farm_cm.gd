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
	
	var cm = CanvasModulate.new()
	cm.name = "TestModulate"
	cm.color = Color(0.2, 0.2, 0.8, 1.0)
	farm_scene.add_child(cm)
	
	for i in range(5):
		await process_frame
		
	var img = root.get_viewport().get_texture().get_image()
	print("Pixel at (50, 50) with blue CanvasModulate inside farm_scene: ", img.get_pixel(50, 50))
	quit()
