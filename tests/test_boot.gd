extends SceneTree


func _init() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	assert(packed != null, "Main scene must load from a clean checkout")
	var instance := packed.instantiate()
	assert(instance != null, "Main scene must instantiate")
	root.add_child(instance)
	await process_frame
	assert(instance.get_node_or_null("BootUI") != null, "Composition root must finish startup")
	print("BOOT_TESTS_OK")
	instance.queue_free()
	await process_frame
	packed = null
	quit(0)
