extends SceneTree

## verify_animals_rom.gd
## Verifica paridade do sistema de animais com a ROM:
## - Coop/Barn capacities, Chicken/Cow/Sheep growth stages
## - Feeding, DayUpdate, Egg laying, Incubation (3 dias)
## - Milking, Shearing (7 dias), Pregnancy (21 dias -> nascimento)
## - Product ranks (S/M/L/G/P) e cura de doença
## - AnimalActor loading & SaveSystem v2 persistence

const ANIMAL_ACTOR_SCENE := preload("res://scenes/animal_actor.tscn")

func _init() -> void:
	await process_frame

	var gm = root.get_node_or_null("GameManager")
	var ss = root.get_node_or_null("SaveSystem")
	assert(gm != null and ss != null, "Autoloads missing")

	gm.reset_new_game()
	var am = gm.animals

	# 1. Coop & Chicken (idade 7 -> adulta, alimentada -> bota ovo no DayUpdate)
	var c_idx: int = am.add_chicken("Clucky", 7, 7)
	assert(c_idx == 0, "1a galinha no slot 0")
	var ch: Dictionary = gm.story.coop["chickens"][0]
	assert(am.get_growth_stage(ch) == 1, "Galinha idade 7 deve ser adulta")
	assert(am.feed_chicken(0), "feed_chicken(0) deve funcionar")
	assert(am.talk_to_animal(ch) == "chicken_cluck", "Voz da galinha adulta")

	# 2. Cow & Sheep (estágio adulto, Rank G com affection=250 + festival_winner)
	var cow_idx: int = am.add_cow("Bessie", 34, 21)
	var cow: Dictionary = gm.story.barn["animals"][cow_idx]
	cow["affection"] = 250
	cow["festival_winner"] = true
	assert(am.get_growth_stage(cow) == 2, "Vaca adulta STAGE_2")
	assert(am.milk_cow(cow) == "milk_g", "Vaca festival_winner + 250 affection -> milk_g")
	assert(am.milk_cow(cow) == "", "Nao pode ordenhar 2x no mesmo dia")
	assert(am.brush_animal(cow), "Escovar vaca deve funcionar")

	var sheep_idx: int = am.add_sheep("Fluffy", 20, 14)
	var sheep: Dictionary = gm.story.barn["animals"][sheep_idx]
	sheep["affection"] = 150
	assert(am.shear_sheep(sheep) == "wool_m", "Ovelha affection 150 -> wool_m")
	assert(int(sheep["days_until_product"]) == 7, "Lã leva 7 dias para crescer")
	assert(am.shear_sheep(sheep) == "", "Nao pode tosquiar novamente no mesmo dia")

	# 3. Cura de doença
	cow["sick"] = true
	assert(am.talk_to_animal(cow) == "cow_moo_unhappy", "Vaca doente faz som unhappy")
	assert(am.heal_animal(cow), "Animal Medicine cura vaca")
	assert(not bool(cow["sick"]), "Vaca curada")

	# 4. DayUpdate: postura de ovo, reset de milked, decremento de lã
	am.day_update()
	assert(gm.story.coop["eggs"].size() == 1, "Galinha feliz/alimentada botou 1 ovo")
	assert(not bool(cow["milked"]), "milked reseta no novo dia")
	assert(int(sheep["days_until_product"]) == 6, "days_until_product decrementa para 6")
	assert(am.collect_coop_egg(0) == "regular_quality_egg", "Coleta ovo do Coop")

	# 5. Incubação (3 dias -> nasce pintinho)
	assert(am.incubate_egg(0), "Colocar ovo na incubadora 0")
	for _d in range(3):
		am.day_update()
	assert(gm.story.coop["chickens"].size() == 2, "Incubadora choca novo pintinho após 3 dias")

	# 6. Gravidez da vaca (21 dias saudáveis -> nasce bezerro)
	am.heal_animal(cow)
	cow["unhappy"] = false
	cow["days_unhappy"] = 0
	assert(am.impregnate_barn_animal(cow_idx, "cow"), "Iniciar gravidez da vaca")
	for _d in range(21):
		am.feed_barn_animal(cow_idx)
		am.day_update()
	assert(gm.story.barn["animals"].size() == 3, "Vaca dá à luz bezerro após 21 dias saudáveis")

	# 7. AnimalActor sprites carregam sem erro
	for sp in ["chicken", "cow", "sheep", "dog", "horse"]:
		var actor = ANIMAL_ACTOR_SCENE.instantiate()
		actor.species = sp
		root.add_child(actor)
		assert(actor.sprite.texture != null, "Sprite ausente para %s" % sp)
		actor.queue_free()

	# 8. Save/Load preserva animais
	assert(ss.save_game(2), "save_game(2) failed")
	gm.reset_new_game()
	assert(gm.story.coop["chickens"].size() == 0, "Reset limpa galinhas")
	assert(ss.load_game(2), "load_game(2) failed")
	assert(gm.story.coop["chickens"].size() == 2, "Save/Load preserva galinhas")
	assert(gm.story.barn["animals"].size() == 3, "Save/Load preserva animais do celeiro")
	ss.delete_save(2)

	print("VERIFY_ANIMALS_ROM_OK")
	quit(0)
