extends SceneTree

func check(cond: bool, msg: String) -> void:
	if not cond:
		printerr("FAIL: " + msg)
		quit(1)

func _init():
	await process_frame
	await process_frame

	var gm = root.get_node("GameManager")
	check(gm != null, "GameManager missing")
	gm.held_item = {}

	var player = load("res://scenes/player.tscn").instantiate()
	root.add_child(player)
	await process_frame

	var old_tool = gm.equipped_tool.get("id", "")
	gm.cycle_tool()
	var new_tool = gm.equipped_tool.get("id", "")
	check(new_tool != old_tool, "Tool did not cycle")
	check(player.is_acting == true, "Player should be acting during tool show")
	check(player.held_item_sprite.visible == true, "Tool icon should be visible above head")
	check(is_equal_approx(player.held_item_sprite.position.y, -22.0), "Tool icon should be at HELD_ITEM_Y")

	await create_timer(0.4).timeout
	check(player.is_acting == false, "Player should finish acting after 20 ROM frames")
	check(player.held_item_sprite.visible == false, "Tool icon should hide after 20 ROM frames")

	print("VERIFY_TOOL_SWAP_OK: %s -> %s" % [old_tool, new_tool])
	quit(0)
