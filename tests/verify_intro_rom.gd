extends SceneTree

func _init() -> void:
	await process_frame
	var scene = load("res://scenes/intro_cutscene.tscn").instantiate()
	root.add_child(scene)

	assert(scene.state == scene.State.TITLE, "Deve iniciar na tela titulo")
	assert(scene.prologue_steps.size() >= 30, "Prologo deve ter todas as falas extraidas da ROM")
	assert(scene.arrival_steps.size() >= 10, "Chegada deve ter todas as falas de Mayor Thomas da ROM")

	scene.player_name = "Lucas"
	scene.farm_name = "Verde"
	scene.dog_name = "Rex"
	scene._start_arrival(0)
	assert(scene.state == scene.State.ARRIVAL, "Apos criacao deve iniciar em Arrival (Mayor Thomas na fazenda)")
	assert(scene._farm_viewport.get_child_count() > 0 and scene._thomas_sprite != null, "FarmField e Mayor Thomas devem ser instanciados em Arrival")

	scene._start_prologue()
	assert(scene.state == scene.State.PROLOGUE, "Deve entrar no Flashback do Prologo")
	var dlg = root.get_node_or_null("DialogueBox")
	assert(dlg != null and dlg.visible, "DialogueBox deve abrir no Prologo")

	scene.step_idx = scene.prologue_steps.size() - 1
	scene._on_dialogue_finished()
	assert(scene.state == scene.State.ARRIVAL and scene.step_idx == 10, "Ao fim do Prologo deve voltar para Arrival passo 10 (Mayor Thomas)")

	scene.step_idx = 13
	scene._on_dialogue_finished()
	assert(scene.state == scene.State.ARRIVAL_CHOICE, "Passo 13 deve abrir escolha Yes/No")

	scene._finish_intro_to_farm()
	var gm = root.get_node_or_null("GameManager")
	var hud = root.get_node_or_null("HUD")
	assert(gm.player_name == "Lucas", "Nome do jogador deve ser aplicado")
	assert(gm.story.farm_name == "Verde", "Nome da fazenda deve ser aplicado")
	assert(gm.story.dog["name"] == "Rex", "Nome do cachorro deve ser aplicado")
	assert(hud.visible and not gm.time_frozen, "HUD e tempo devem ser reativados ao entrar na Farm House")
	if dlg and dlg.visible:
		dlg.close()

	print("VERIFY_INTRO_ROM_OK")
	quit(0)
