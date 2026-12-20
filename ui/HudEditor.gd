extends CanvasLayer

var draft: Dictionary
var preview: TouchControls
var dragging := -1
var drag_delta := Vector2.ZERO
var fixed: Button
var opacity := HSlider.new()
var note := Label.new()
var save: Button

func action(row: HBoxContainer,title: String,callback: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(112,48)
	b.text = title
	b.pressed.connect(callback)
	row.add_child(b)
	return b

func _ready() -> void:
	layer = 30
	draft = ProfileManager.settings.get("touch_layout",{}).duplicate(true)
	draft["offsets"] = draft.get("offsets",{}).duplicate(true)
	var bg := ColorRect.new()
	bg.color = Color("092532")
	bg.layout_direction = Control.LAYOUT_DIRECTION_LTR
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row := HBoxContainer.new()
	bg.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	row.offset_top = 16
	row.offset_bottom = 64
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation",16)
	action(row,"Cancel",queue_free)
	action(row,"Reset positions",func():
		draft.offsets = {}
		draft.fixed = false
		refresh())
	fixed = action(row,"Floating stick",func():
		draft.fixed = not draft.get("fixed",false)
		refresh())
	var label := Label.new()
	label.text = "Opacity"
	row.add_child(label)
	opacity.min_value = 0.30
	opacity.max_value = 1
	opacity.step = 0.05
	opacity.value = draft.get("opacity",1.0)
	opacity.custom_minimum_size.x = 190
	opacity.value_changed.connect(func(v):
		draft.opacity = v
		refresh())
	row.add_child(opacity)
	save = action(row,"SAVE HUD",commit)
	save.add_theme_color_override("font_color",Color("abfb72"))
	bg.add_child(note)
	note.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	note.offset_top = 80
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview = load("res://ui/TouchControls.tscn").instantiate()
	add_child(preview)
	preview.layer = 31
	preview.set_process_input(false)
	preview.set_process_unhandled_input(false)
	preview.set_process(false)
	preview.get_node("Root/PcHintLabel").hide()
	for item in preview.controls():
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.joystick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(refresh)
	refresh()

func refresh() -> void:
	preview.apply_layout(draft)
	preview.joystick_base.show()
	fixed.text = "Fixed stick" if preview.fixed_stick else "Floating stick"
	note.text = "Drag the four buttons or the stick. Moving the stick fixes its position."
	note.modulate = Color("9ee8de")
	save.disabled = false
	var items := preview.controls()
	for i in items.size():
		var a: Rect2 = items[i].get_global_rect()
		for j in i:
			var b: Rect2 = items[j].get_global_rect()
			if a.get_center().distance_to(b.get_center()) < (a.size.x+b.size.x)*0.5:
				note.text = "Separate overlapping controls to save."
				note.modulate = Color("ffa68d")
				save.disabled = true

func commit() -> void:
	if not save.disabled:
		ProfileManager.update_settings({"touch_layout":draft})
		queue_free()

func _input(event: InputEvent) -> void:
	# Primary touch is emulated as a mouse on Android.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = -1
		if not event.pressed:
			return
		for i in 5:
			var rect: Rect2 = preview.controls()[i].get_global_rect()
			if rect.has_point(event.position):
				dragging = i
				drag_delta = rect.get_center()-event.position
				get_viewport().set_input_as_handled()
				break
	elif event is InputEventMouseMotion and dragging >= 0:
		preview.place(dragging,event.position+drag_delta)
		var rect: Rect2 = preview.controls()[dragging].get_global_rect()
		var uv := rect.get_center()/get_viewport().get_visible_rect().size
		draft.offsets[str(dragging)] = [uv.x,uv.y]
		if dragging == 4:
			draft.fixed = true
		refresh()
		get_viewport().set_input_as_handled()
