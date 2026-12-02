extends Node2D

func _ready():
    var farm_scene = load("res://scenes/farm_field.tscn").instantiate()
    add_child(farm_scene)
    
    var player = farm_scene.get_node("YSortEntities/Player")
    var space_state = get_world_2d().direct_space_state
    
    # Check 1: Can Pete stand behind Stable at (716, 50)?
    # Test collision point or shape query
    var shape = player.get_node("CollisionShape2D").shape
    var query = PhysicsShapeQueryParameters2D.new()
    query.shape = shape
    query.collision_mask = player.collision_mask
    
    print("=== TEST 1: Behind Stable ===")
    for y in range(40, 90, 4):
        query.transform = Transform2D(0, Vector2(716, y))
        var res = space_state.intersect_shape(query)
        print("At (716, %d): collided = %s" % [y, res.size() > 0])
        
    print("\n=== TEST 2: In Front of FarmHouse ===")
    for y in range(100, 130, 4):
        query.transform = Transform2D(0, Vector2(240, y))
        var res = space_state.intersect_shape(query)
        print("At (240, %d): collided = %s" % [y, res.size() > 0])
        
    print("\n=== TEST 3: Behind and In Front of Pond ===")
    for y in range(290, 360, 4):
        query.transform = Transform2D(0, Vector2(228, y))
        var res = space_state.intersect_shape(query)
        print("At (228, %d): collided = %s" % [y, res.size() > 0])

    get_tree().quit()
