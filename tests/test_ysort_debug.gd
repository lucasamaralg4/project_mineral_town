extends SceneTree

func _init():
	call_deferred("_run")

func _run():
	var farm = load("res://scenes/farm_field.tscn").instantiate()
	root.add_child(farm)
	
	var ysort = farm.get_node("YSortEntities")
	var coop = farm.get_node("YSortEntities/ChickenCoop")
	var player = farm.get_node("YSortEntities/Player")
	
	print("YSortEntities y_sort_enabled: ", ysort.y_sort_enabled)
	print("ChickenCoop position: ", coop.position, " y_sort_enabled: ", coop.y_sort_enabled)
	print("Player position: ", player.position, " z_index: ", player.z_index, " y_sort_enabled: ", player.y_sort_enabled)
	
	var coop_sprite = coop.get_node("Sprite")
	print("Coop sprite position: ", coop_sprite.position, " z_index: ", coop_sprite.z_index)
	
	quit()
