extends Node2D

func _ready():
    var farm_scene = load("res://scenes/farm_field.tscn").instantiate()
    add_child(farm_scene)
    
    # Let's inspect the player and buildings
    var player = farm_scene.get_node("YSortEntities/Player")
    print("Player initial pos:", player.position)
    
    # Test 1: Behind stable
    # Stable is at (664, 112). Peak of roof is at x=700..720, y=24..60.
    player.position = Vector2(716, 50)
    await get_tree().process_frame
    await get_tree().process_frame
    
    # Take screenshot 1
    var img1 = get_viewport().get_texture().get_image()
    # Save window around stable
    print("Test ready")
    get_tree().quit()
