extends Node2D

func _ready():
	print("=== INITIATING AUTOMATED VERIFICATION ===")
	call_deferred("_run_verification")

func _run_verification():
	var farm = get_node_or_null("FarmField")
	if not farm:
		farm = get_tree().current_scene
	if not farm:
		print("ERROR: Current scene is null!")
		get_tree().quit(1)
		return
	
	var player = farm.get_node_or_null("YSortEntities/Player")
	var apple_tree = farm.get_node_or_null("YSortEntities/AppleTree")
	var hud = farm.get_node_or_null("HUD")
	
	if not player or not apple_tree:
		print("ERROR: Nodes not found! player=", player, " tree=", apple_tree)
		get_tree().quit(1)
		return
	
	# TEST 1: HUD Clock verification
	await get_tree().process_frame
	await get_tree().process_frame
	var img = get_viewport().get_texture().get_image()
	img.save_png("C:/Users/lucas/.gemini/antigravity/brain/14209b5b-f695-4507-b350-0dd49ef4976c/verify_hud_authentic.png")
	print("TEST 1: Captured verify_hud_authentic.png")
	
	# TEST 2: Pete behind the tree (Y=340)
	player.position = Vector2(124, 335)
	player.current_facing = 0 # Down
	player._update_sprite()
	await get_tree().create_timer(0.2).timeout
	img = get_viewport().get_texture().get_image()
	img.save_png("C:/Users/lucas/.gemini/antigravity/brain/14209b5b-f695-4507-b350-0dd49ef4976c/verify_pete_behind_tree.png")
	print("TEST 2: Captured verify_pete_behind_tree.png")
	
	# TEST 3: Pete in front of the tree (Y=385)
	player.position = Vector2(124, 385)
	player.current_facing = 1 # Up
	player._update_sprite()
	await get_tree().create_timer(0.2).timeout
	img = get_viewport().get_texture().get_image()
	img.save_png("C:/Users/lucas/.gemini/antigravity/brain/14209b5b-f695-4507-b350-0dd49ef4976c/verify_pete_front_tree.png")
	print("TEST 3: Captured verify_pete_front_tree.png")
	
	# TEST 4: Pete at Pond edge - test collision towards pond
	player.position = Vector2(200, 320)
	# Try moving right directly into pond (X: 208..248, Y: 304..352)
	var collision = player.move_and_collide(Vector2(20, 0))
	if collision:
		print("TEST 4: Pond collision SUCCESS! Collided with: ", collision.get_collider())
	else:
		print("TEST 4 WARNING: No collision detected moving into pond!")
	
	img = get_viewport().get_texture().get_image()
	img.save_png("C:/Users/lucas/.gemini/antigravity/brain/14209b5b-f695-4507-b350-0dd49ef4976c/verify_pond_collision.png")
	print("ALL VERIFICATIONS COMPLETED!")
	get_tree().quit(0)
