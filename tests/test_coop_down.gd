extends SceneTree

func _init():
    var farm = load("res://scenes/farm_field.tscn").instantiate()
    root.add_child(farm)
    
    var player = farm.get_node("YSortEntities/Player")
    var space_state = farm.get_world_2d().direct_space_state
    
    var shape = player.get_node("CollisionShape2D").shape
    var query = PhysicsShapeQueryParameters2D.new()
    query.shape = shape
    query.collision_mask = player.collision_mask
    
    var f = FileAccess.open("res://coop_test_log.txt", FileAccess.WRITE)
    f.store_line("Testing vertical column above chicken coop (x=140):")
    for y in range(350, 500, 4):
        query.transform = Transform2D(0, Vector2(140, y))
        var res = space_state.intersect_shape(query)
        if res.size() > 0:
            var names = []
            for r in res:
                var col_obj = r.collider
                names.append(col_obj.get_parent().name if col_obj.get_parent() else col_obj.name)
            f.store_line("At y=%d: COLLIDED with %s" % [y, names])
        else:
            f.store_line("At y=%d: free" % y)
    f.close()
    quit()
