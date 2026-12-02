extends SceneTree

func _init():
	var farm_scene = load('res://scenes/farm_field.tscn').instantiate()
	root.add_child(farm_scene)
	
	var player = farm_scene.get_node('YSortEntities/Player')
	player.global_position = Vector2(144, 440)
	player.apply_facing_from_vec(Vector2i(0, 1))
	
	# wait 2 frames
	await root.process_frame
	await root.process_frame
	
	var img = root.get_viewport().get_texture().get_image()
	img.save_png('screenshot_roof_test.png')
	print('Saved screenshot_roof_test.png!')
	quit()
