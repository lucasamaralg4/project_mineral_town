extends SceneTree

func _init():
	print("=== INITIATING AUTOMATED TEST VIA MAIN.TSCN (FARM FIELD) ===")
	call_deferred("_run_test")

func _run_test():
	var main_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(main_scene)
	
	for i in range(5):
		await process_frame
	
	# Replace default FarmHouse with FarmField in world_container
	var house = main_scene.world_container.get_child(0)
	if house:
		house.queue_free()
	
	var farm = load("res://scenes/farm_field.tscn").instantiate()
	main_scene.world_container.add_child(farm)
	
	for i in range(15):
		await process_frame
	
	var player = farm.get_node("YSortEntities/Player")
	var apple_tree = farm.get_node("YSortEntities/AppleTree")
	var hud = main_scene.get_node("HUD")
	
	print("[1/3] VERIFICANDO HUD CLOCK AUTÊNTICO...")
	assert(hud.clock_container.visible == true, "HUD clock deve estar visível")
	var clock_bg = hud.clock_container.get_node("ClockBG")
	print("  -> ClockBG texture: ", clock_bg.texture.resource_path)
	print("  -> ClockBG size: ", clock_bg.size)
	
	var img_hud = root.get_viewport().get_texture().get_image()
	if img_hud:
		img_hud.save_png("D:/PessoalVM/HMFoMT/HMFoMT_Godot/screenshot_hud_authentic_new.png")
		print("  -> Salvo screenshot_hud_authentic_new.png")
	
	print("[2/3] TESTANDO ÁRVORE E Y-SORTING...")
	# Posicionar Pete atrás da copa da árvore (Y=335 < 376)
	player.global_position = Vector2(124, 335)
	player.apply_facing_from_vec(Vector2i(0, 1)) # Down
	for i in range(10):
		await process_frame
	
	var img_behind = root.get_viewport().get_texture().get_image()
	if img_behind:
		img_behind.save_png("D:/PessoalVM/HMFoMT/HMFoMT_Godot/screenshot_tree_behind.png")
		print("  -> Salvo screenshot_tree_behind.png")
	
	# Posicionar Pete na frente do tronco (Y=385 > 376)
	player.global_position = Vector2(124, 385)
	player.apply_facing_from_vec(Vector2i(0, -1)) # Up
	for i in range(10):
		await process_frame
	
	var img_front = root.get_viewport().get_texture().get_image()
	if img_front:
		img_front.save_png("D:/PessoalVM/HMFoMT/HMFoMT_Godot/screenshot_tree_front.png")
		print("  -> Salvo screenshot_tree_front.png")
	
	# Tentar andar para cima em direção ao tronco (Y=385 -> 364)
	var blocked_trunk = player.test_move(player.global_transform, Vector2(0, -20))
	assert(blocked_trunk == true, "ERRO: Pete deveria ser bloqueado pelo tronco da árvore!")
	print("  -> Colisão do tronco confirmada com sucesso!")
	
	print("[3/3] TESTANDO COLISÃO DO LAGO / ÁGUA (POND)...")
	# Posicionar Pete na borda esquerda do lago (200, 320) e tentar andar para a direita
	player.global_position = Vector2(200, 320)
	for i in range(5):
		await process_frame
	
	var blocked_pond_x = player.test_move(player.global_transform, Vector2(24, 0))
	assert(blocked_pond_x == true, "ERRO: Pete deveria colidir com a borda do lago!")
	print("  -> Colisão lateral com o lago confirmada!")
	
	# Posicionar Pete acima do lago (224, 290) e tentar andar para baixo
	player.global_position = Vector2(224, 290)
	for i in range(5):
		await process_frame
	
	var blocked_pond_y = player.test_move(player.global_transform, Vector2(0, 24))
	assert(blocked_pond_y == true, "ERRO: Pete deveria colidir com o topo do lago!")
	print("  -> Colisão vertical com o topo do lago confirmada!")
	
	var img_pond = root.get_viewport().get_texture().get_image()
	if img_pond:
		img_pond.save_png("D:/PessoalVM/HMFoMT/HMFoMT_Godot/screenshot_pond_collision.png")
		print("  -> Salvo screenshot_pond_collision.png")
	
	print("=== TODOS OS TESTES PASSARAM COM SUCESSO! ===")
	quit(0)
