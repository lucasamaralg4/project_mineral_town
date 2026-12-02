extends SceneTree

func _init():
    var f = FileAccess.open("res://test_log.txt", FileAccess.WRITE)
    f.store_line("Godot executed successfully!")
    f.close()
    quit()
