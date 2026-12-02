extends SceneTree

func _init():
	print("=== INICIANDO TESTE DO SISTEMA DE COLHEITA E INVENTÁRIO HM FoMT ===")
	call_deferred("_run_test")

func _run_test():
	var farm_scene = load("res://scenes/farm_field.tscn").instantiate()
	root.add_child(farm_scene)
	
	# Wait for ready
	for i in range(10):
		await process_frame
	
	var player = farm_scene.get_node("YSortEntities/Player")
	var initial_gold = GameManager.gold
	print("[Teste] Ouro inicial: %d G" % initial_gold)
	print("[Teste] Mochila inicial: %d slots" % GameManager.get_rucksack_capacity())
	
	# Posicionar Pete logo abaixo do plot maduro de Turnip em (0, 0)
	# Origem do campo: X=272, Y=176. Plot (0, 0) centro = (272+8, 176+8) = (280, 184)
	# Pete em (0, 1) = (280, 200), virado para CIMA (UP)
	player.global_position = Vector2(280, 200)
	player.snap_to_grid()
	player.apply_facing_from_vec(Vector2i(0, -1))
	
	for i in range(5):
		await process_frame
	
	print("[Teste] Pete posicionado de frente para o Turnip maduro. Interagindo (Colhendo)...")
	farm_scene.try_interact_front()
	
	for i in range(15):
		await process_frame
	
	# 1. Verificar Colheita Realista
	var held = GameManager.held_item
	assert(not held.is_empty(), "ERRO: Pete deveria estar segurando o item colhido!")
	assert(held["id"] == "turnip", "ERRO: O item segurado deveria ser turnip!")
	assert(GameManager.gold == initial_gold, "ERRO: A colheita NÃO deveria ter dado ouro direto!")
	assert(player.held_item_sprite.visible == true, "ERRO: Sprite do item nas mãos deveria estar visível!")
	print("[Teste SUCESSO] Planta colhida nas mãos! Item: %s (Icon: %d). Ouro permaneceu %d G." % [held["name"], held["icon_id"], GameManager.gold])
	
	# Capturar Screenshot 1: Pete segurando o Turnip colhido acima da cabeça
	var img1 = root.get_viewport().get_texture().get_image()
	img1.save_png("res://test_holding_crop.png")
	print("[Teste] Salvo test_holding_crop.png!")
	
	# 2. Testar Guardar na Mochila (Stow)
	print("[Teste] Pressionando tecla para guardar na mochila (stow)...")
	player.stow_held_item()
	for i in range(15):
		await process_frame
	
	assert(GameManager.held_item.is_empty(), "ERRO: Mãos deveriam estar vazias após guardar!")
	assert(not GameManager.rucksack_items[0].is_empty(), "ERRO: Slot 0 da mochila deveria conter o item!")
	assert(GameManager.rucksack_items[0]["id"] == "turnip", "ERRO: Item na mochila deveria ser turnip!")
	print("[Teste SUCESSO] Item guardado na mochila com sucesso! Slot 0 contém: %s x%d" % [GameManager.rucksack_items[0]["name"], GameManager.rucksack_items[0]["amount"]])
	
	# 3. Testar Abertura da Tela de Inventário
	print("[Teste] Abrindo Tela de Inventário GBA...")
	HUD.toggle_inventory()
	for i in range(10):
		await process_frame
	
	assert(HUD.inventory_menu.visible == true, "ERRO: Menu de inventário deveria estar visível!")
	assert(GameManager.time_frozen == true, "ERRO: O tempo do jogo deveria estar congelado durante o menu!")
	print("[Teste SUCESSO] Menu de inventário aberto e tempo congelado com precisão!")
	
	# Capturar Screenshot 2: Tela de Inventário Autêntica do FoMT
	var img2 = root.get_viewport().get_texture().get_image()
	img2.save_png("res://test_inventory_screen.png")
	print("[Teste] Salvo test_inventory_screen.png!")
	
	# 4. Testar pegar da mochila para a mão de volta via menu de inventário
	print("[Teste] Selecionando o Turnip no slot 0 da mochila para colocar nas mãos...")
	# Navegar cursor para rucksack items: row 1, col 0
	HUD.inventory_menu.current_section = HUD.inventory_menu.Section.ITEMS
	HUD.inventory_menu.current_row = 1
	HUD.inventory_menu.current_col = 0
	HUD.inventory_menu.update_cursor_position()
	HUD.inventory_menu.update_description()
	for i in range(5):
		await process_frame
	
	# Selecionar origem
	HUD.inventory_menu.handle_select_action()
	for i in range(2):
		await process_frame
	
	# Mover para slot em mãos (row 0) e soltar
	HUD.inventory_menu.current_row = 0
	HUD.inventory_menu.update_cursor_position()
	HUD.inventory_menu.handle_select_action()
	for i in range(5):
		await process_frame
	
	assert(not GameManager.held_item.is_empty(), "ERRO: Turnip deveria estar nas mãos agora!")
	print("[Teste SUCESSO] Turnip movido com perfeição do slot da mochila para as mãos!")
	
	# Fechar inventário
	HUD.toggle_inventory()
	for i in range(5):
		await process_frame
	assert(GameManager.time_frozen == false, "ERRO: O tempo deveria voltar a correr após fechar o menu!")
	
	# 5. Testar envio no Shipping Bin (venda autêntica!)
	print("[Teste] Pete indo até o Shipping Bin com o Turnip em mãos...")
	# Leva Pete para perto do Shipping Bin (236, 188)
	player.global_position = Vector2(236, 204)
	player.apply_facing_from_vec(Vector2i(0, -1))
	for i in range(5):
		await process_frame
	
	farm_scene.try_interact_front()
	for i in range(15):
		await process_frame
	
	assert(GameManager.held_item.is_empty(), "ERRO: Turnip deveria ter sido despachado no shipping bin!")
	assert(GameManager.gold == initial_gold + 60, "ERRO: Ouro deveria ser 560 G após vender o Turnip!")
	print("[Teste SUCESSO] Turnip despachado com sucesso no Shipping Bin! Ouro atualizado: %d G (ganhou +60 G)." % GameManager.gold)
	
	print("=== TODOS OS TESTES PASSARAM COM SUCESSO ABSOLUTO! ===")
	quit()
