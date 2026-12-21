extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var profile: Variant = root.get_node("ProfileManager")
	var host := Control.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var hub: Variant = load("res://ui/SeasonHub.gd").new()
	hub.open(host,false)
	hub._history()
	await process_frame
	for i in 6:
		profile.record_league_match(2 if i%2==0 else 1,2,4 if i%2==0 else 0,3 if i%2==0 else 0,{
			"on_target":[6,7],"blocks":[1,3],"saves":[5,4],"shots":[11,9],"passes":[122,116],"control":53,"xg":[2.142,1.71],
			"venue":"GRAND STADIUM","size":11,"difficulty":1,"seconds":120})
	hub._history(5)
	await process_frame
	hub._history(1)
	await process_frame
	var seen := false
	for child in hub.page.get_children():
		if child is Label and "SOLAR ATHLETIC" in child.text:
			seen = child.text.contains("2 – 2 (4–3)")
		if child is Control and child.position.x+child.size.x>1121:
			print("FAIL bounds ",child.name)
			quit(1)
			return
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("TEMP")+"/sk300/history.png")
	print("History page ",seen)
	quit(0 if seen else 1)
