extends PanelContainer

var game: Variant
var clip: Variant
var data: Dictionary
var timeline := HSlider.new()
var clock := Label.new()
var play: Button
var save: Button
var loop: Button
var rate := OptionButton.new()
var views := OptionButton.new()
var players := OptionButton.new()
var orbit := HSlider.new()
var zoom := HSlider.new()
const SPEEDS := [0.25,0.5,1.0,1.5,2.0]

func button(row: HBoxContainer, title: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(74,46)
	b.pressed.connect(action)
	row.add_child(b)
	return b

func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	offset_left = 24
	offset_right = -24
	offset_top = -167
	offset_bottom = -12
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var style := StyleBoxFlat.new()
	style.bg_color = Color("081928ed")
	style.set_corner_radius_all(14)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel",style)
	var box := VBoxContainer.new()
	add_child(box)
	var scrub := HBoxContainer.new()
	var row := HBoxContainer.new()
	var angles := HBoxContainer.new()
	for line in [scrub,row,angles]:
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation",9)
		box.add_child(line)
	clock.custom_minimum_size.x = 185
	clock.add_theme_color_override("font_color",Color("65ffd1"))
	scrub.add_child(clock)
	timeline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timeline.custom_minimum_size.y = 34
	timeline.step = 0.001
	timeline.value_changed.connect(seek)
	scrub.add_child(timeline)
	button(row,"-1s",func(): seek(clip.time-1))
	button(row,"-1f",func(): seek(clip.time-clip.step))
	play = button(row,"Pause",func():
		if clip.time >= clip.duration:
			clip.time = 0.0
		clip.paused = not clip.paused
		sync())
	button(row,"+1f",func(): seek(clip.time+clip.step))
	button(row,"+1s",func(): seek(clip.time+1))
	for speed in SPEEDS:
		rate.add_item(str(speed)+"x")
	rate.item_selected.connect(func(i): clip.speed = SPEEDS[i])
	row.add_child(rate)
	loop = button(row,"Loop",func(): clip.loop = loop.button_pressed)
	loop.toggle_mode = true
	save = button(row,"Save goal",func():
		ProfileManager.save_goal_replay(data)
		save.disabled = true
		save.text = "Saved")
	button(row,"Continue",func(): game._stop_goal_replay()).add_theme_color_override("font_color",Color("c5fc50"))
	angles.add_child(views)
	angles.add_child(players)
	views.item_selected.connect(func(i):
		clip.view = i
		clip.update_camera(game))
	players.item_selected.connect(func(i):
		clip.focus = i
		if clip.view not in [3,4]:
			clip.view = 3
			views.select(3)
		clip.update_camera(game))
	for slider in [orbit,zoom]:
		var label := Label.new()
		label.text = "Orbit" if slider==orbit else "Zoom"
		angles.add_child(label)
		slider.custom_minimum_size = Vector2(156,44)
		slider.min_value = -PI if slider==orbit else 0.75
		slider.max_value = PI if slider==orbit else 2.0
		slider.step = 0.01
		angles.add_child(slider)
	orbit.value_changed.connect(func(v):
		clip.view = 5
		views.select(5)
		clip.orbit = v
		clip.update_camera(game))
	zoom.value_changed.connect(func(v):
		clip.zoom = v
		clip.update_camera(game))

func begin(scene: Node, bookmark: Dictionary) -> void:
	game = scene
	clip = scene.replay
	data = bookmark
	save.text = "Save goal"
	save.disabled = false
	loop.button_pressed = false
	rate.select(2)
	views.clear()
	for title in clip.VIEWS:
		views.add_item(title)
	players.clear()
	for p in game.all_players:
		players.add_item("%s %02d  %s" % ["Blue" if p.team==0 else "Red",1+p.net_slot_id%GameManager.team_size,p.get_meta("sub_role",p.role)])
	players.select(clip.focus)
	orbit.set_value_no_signal(0)
	zoom.set_value_no_signal(1)
	timeline.set_value_no_signal(0)
	timeline.max_value = clip.duration
	sync()

func seek(seconds: float) -> void:
	clip.paused = true
	clip.time = clampf(seconds,0,clip.duration)
	clip.draw_frame(game)
	sync()

func sync() -> void:
	play.text = "Play" if clip.paused else "Pause"
	clock.text = "REPLAY   %.2f / %.2f" % [clip.time,clip.duration]
	timeline.set_value_no_signal(clip.time)

func release_clip() -> void:
	clip = null
	game = null
	data = {}
