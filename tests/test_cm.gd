extends SceneTree

func _init():
	print('Testing CanvasModulate...')
	var cm = CanvasModulate.new()
	root.add_child(cm)
	print('Added CanvasModulate to root: ', cm)
	quit()
