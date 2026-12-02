extends SceneTree

func _init():
    var f = FileAccess.open("res://diagnose_out.txt", FileAccess.WRITE)
    if not f:
        print("Failed to open file!")
        quit()
        return
    f.store_line("START DIAGNOSE")
    
    var farm_res = load("res://scenes/farm_field.tscn")
    if not farm_res:
        f.store_line("Failed to load farm_field.tscn")
        f.close()
        quit()
        return
        
    var farm = farm_res.instantiate()
    root.add_child(farm)
    
    f.store_line("--- WORLD COLLISIONS ---")
    var world_coll = farm.get_node("WorldCollisions")
    for child in world_coll.get_children():
        if child is CollisionShape2D and child.shape:
            f.store_line("%s: pos=%s, shape_size=%s" % [child.name, child.position, child.shape.size if "size" in child.shape else "non-rect"])
            
    f.store_line("\n--- YSORT ENTITIES ---")
    var ysort = farm.get_node("YSortEntities")
    for child in ysort.get_children():
        f.store_line("Entity: %s at pos=%s" % [child.name, child.position])
        var wall = child.get_node_or_null("WallBody")
        if wall:
            for wchild in wall.get_children():
                if wchild is CollisionShape2D and wchild.shape:
                    f.store_line("  -> WallShape: pos=%s, global_pos=%s, size=%s" % [wchild.position, child.position + wchild.position, wchild.shape.size if "size" in wchild.shape else "non-rect"])
        var sprite = child.get_node_or_null("Sprite")
        if sprite:
            f.store_line("  -> Sprite: pos=%s, tex_size=%s" % [sprite.position, sprite.texture.get_size() if sprite.texture else "none"])

    f.close()
    quit()
