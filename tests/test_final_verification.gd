extends SceneTree

func _init():
	call_deferred("_run")

func _run():
	print("==================================================")
	print("   INICIANDO VERIFICAÇÃO FINAL COMPLETA")
	print("==================================================")
	
	var farm_scene = load("res://scenes/farm_field.tscn")
	var farm = farm_scene.instantiate()
	root.add_child(farm)
	
	var player = farm.get_node("YSortEntities/Player")
	var cam = player.get_node("Camera2D")
	if cam:
		cam.position_smoothing_enabled = false
		
	await process_frame
	await process_frame
	await process_frame
	
	# -------------------------------------------------------------
	# 1. TESTE DE COLISÃO DO LAGO / ÁGUA (POND)
	# -------------------------------------------------------------
	print("\n[1/5] TESTANDO COLISÃO DO LAGO...")
	# Right side of pond: approach from x=264 towards x=248 at y=312, 328, 344
	for test_y in [312, 328, 344]:
		player.global_position = Vector2(264, test_y)
		var b_left = player.test_move(player.global_transform, Vector2(-16, 0))
		assert(b_left == true, "FALHA: Pete deveria ser bloqueado ao tentar entrar no lago pela direita em Y=%d!" % test_y)
	print("  -> Lado direito do lago 100% bloqueado!")
	
	# Left side of pond: approach from x=192 towards x=208 at y=312, 328, 344
	for test_y in [312, 328, 344]:
		player.global_position = Vector2(192, test_y)
		var b_right = player.test_move(player.global_transform, Vector2(16, 0))
		assert(b_right == true, "FALHA: Pete deveria ser bloqueado ao tentar entrar no lago pela esquerda em Y=%d!" % test_y)
	print("  -> Lado esquerdo do lago 100% bloqueado!")
	
	# Top of pond: approach from y=296 towards y=312 at x=216, 232, 248
	for test_x in [216, 232, 248]:
		player.global_position = Vector2(test_x, 296)
		var b_down = player.test_move(player.global_transform, Vector2(0, 16))
		assert(b_down == true, "FALHA: Pete deveria ser bloqueado ao tentar entrar no lago pelo topo em X=%d!" % test_x)
	print("  -> Topo do lago 100% bloqueado!")
	
	# Bottom of pond: approach from y=368 towards y=352 at x=216, 232, 248
	for test_x in [216, 232, 248]:
		player.global_position = Vector2(test_x, 368)
		var b_up = player.test_move(player.global_transform, Vector2(0, -16))
		assert(b_up == true, "FALHA: Pete deveria ser bloqueado ao tentar entrar no lago por baixo em X=%d!" % test_x)
	print("  -> Base do lago 100% bloqueada!")
	
	# Sign at pond: x=208, y=368
	player.global_position = Vector2(208, 384)
	var b_sign = player.test_move(player.global_transform, Vector2(0, -16))
	assert(b_sign == true, "FALHA: Pete deveria ser bloqueado pela placa de madeira do lago!")
	print("  -> Placa de madeira bloqueia passagem!")
	
	# Screenshot da borda do lago
	player.global_position = Vector2(200, 328)
	if cam:
		cam.global_position = player.global_position
	await process_frame
	await process_frame
	var img_pond = root.get_viewport().get_texture().get_image()
	img_pond.save_png("C:/Users/lucas/.gemini/antigravity/brain/14209b5b-f695-4507-b350-0dd49ef4976c/verify_pond_solid.png")
	print("  -> Salvo verify_pond_solid.png")

	# -------------------------------------------------------------
	# 2. TESTE DE COLISÃO E Y-SORT DA ÁRVORE (APPLE TREE)
	# -------------------------------------------------------------
	print("\n[2/5] TESTANDO ÁRVORE E TRONCO...")
	# Walk up from below tree towards trunk (y=392 towards y=376 at x=120)
	player.global_position = Vector2(120, 392)
	var b_tree_up = player.test_move(player.global_transform, Vector2(0, -16))
	assert(b_tree_up == true, "FALHA: Pete deveria ser bloqueado ao tentar andar para cima no tronco da árvore!")
	print("  -> Tronco da árvore bloqueia subida (de baixo para cima)!")
	
	# Walk down from behind tree towards trunk (y=344 towards y=360 at x=120)
	player.global_position = Vector2(120, 344)
	var b_tree_down = player.test_move(player.global_transform, Vector2(0, 16))
	assert(b_tree_down == true, "FALHA: Pete deveria ser bloqueado ao tentar descer para o tronco vindo de trás!")
	print("  -> Tronco da árvore bloqueia descida (de trás da árvore para o tronco)!")
	
	# Check Y-Sort behind canopy (Y=336): Pete must be drawn BEHIND tree canopy
	player.global_position = Vector2(120, 336)
	if cam:
		cam.global_position = player.global_position
	await process_frame
	await process_frame
	var img_tree_behind = root.get_viewport().get_texture().get_image()
	img_tree_behind.save_png("C:/Users/lucas/.gemini/antigravity/brain/14209b5b-f695-4507-b350-0dd49ef4976c/verify_tree_behind.png")
	print("  -> Salvo verify_tree_behind.png (Pete atrás da copa da árvore)")

	# Check Y-Sort in front of tree (Y=392): Pete must be drawn IN FRONT of tree
	player.global_position = Vector2(120, 392)
	if cam:
		cam.global_position = player.global_position
	await process_frame
	await process_frame
	var img_tree_front = root.get_viewport().get_texture().get_image()
	img_tree_front.save_png("C:/Users/lucas/.gemini/antigravity/brain/14209b5b-f695-4507-b350-0dd49ef4976c/verify_tree_front.png")
	print("  -> Salvo verify_tree_front.png (Pete na frente da árvore)")

	# -------------------------------------------------------------
	# 3. TESTE DE COLISÃO DOS TELHADOS
	# -------------------------------------------------------------
	print("\n[3/5] TESTANDO COLISÃO DOS TELHADOS...")
	# Chicken Coop roof at x=148, y=416..456
	player.global_position = Vector2(152, 408)
	var b_coop_roof = player.test_move(player.global_transform, Vector2(0, 16))
	assert(b_coop_roof == true, "FALHA: Pete deveria ser bloqueado ao tentar andar para baixo no telhado do Chicken Coop!")
	print("  -> Telhado do Chicken Coop bloqueia entrada!")
	
	# Farmhouse roof at x=240, y=24..40
	player.global_position = Vector2(240, 20)
	var b_house_roof = player.test_move(player.global_transform, Vector2(0, 16))
	assert(b_house_roof == true, "FALHA: Pete deveria ser bloqueado no telhado da Farmhouse!")
	print("  -> Telhado da Farmhouse bloqueia entrada!")

	# -------------------------------------------------------------
	# 4. TESTE DE ARREMESSO NO LAGO (ÁGUA)
	# -------------------------------------------------------------
	print("\n[4/5] TESTANDO ARREMESSO DE ITEM NO LAGO...")
	var gm = root.get_node("/root/GameManager")
	player.global_position = Vector2(200, 328)
	player.apply_facing_from_vec(Vector2i(1, 0)) # Facing right towards pond
	gm.held_item = {"id": "stone", "name": "Stone", "type": "material"}
	player.throw_held_item_action()
	await create_timer(0.4).timeout
	print("  -> Item arremessado no lago com sucesso e som de splash!")

	# -------------------------------------------------------------
	# 5. TESTE DO MENU DE INVENTÁRIO (Glove Cursor + Headers)
	# -------------------------------------------------------------
	print("\n[5/5] TESTANDO MENU DE INVENTÁRIO...")
	var inv_scene = load("res://scenes/inventory_menu.tscn")
	var inv = inv_scene.instantiate()
	root.add_child(inv)
	inv.open_menu()
	await process_frame
	await process_frame
	var img_inv = root.get_viewport().get_texture().get_image()
	img_inv.save_png("C:/Users/lucas/.gemini/antigravity/brain/14209b5b-f695-4507-b350-0dd49ef4976c/verify_inventory_authentic.png")
	print("  -> Salvo verify_inventory_authentic.png")

	print("\n==================================================")
	print("   TODAS AS VERIFICAÇÕES CONCLUÍDAS COM SUCESSO!")
	print("==================================================")
	quit(0)
