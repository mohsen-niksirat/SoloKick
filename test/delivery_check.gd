extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var failures = await preload("res://core/DeliveryProbe.gd").run(self)
	quit(1 if failures else 0)
