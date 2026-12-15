extends ColorRect

const ROWS := {5:[["ST"],["LM","RM"],["CB"],["GK"]],7:[["ST"],["LM","RM"],["LB","CB","RB"],["GK"]],11:[["LW","ST","RW"],["LCM","CDM","RCM"],["LB","LCB","RCB","RB"],["GK"]]}
const ORDERS := ["Balanced","Hold position","Join attack","Stay wide"]
const CORNERS := ["Standard","Short corner","Near post","Far post"]
const FREE := ["Standard","Short option","Attack box"]
const LIME := Color("c5fc50")
var game: Variant
var board := Control.new()
var selected := "CB"
var draft: Dictionary
var slot_buttons := {}
var order: Button
var corner: Button
var free: Button
var bench: Button
var swap: Button
var caption: Label
var options: Array = []
var index := 0
var format: int

func open(parent: Node, match_node: Variant = null) -> void:
	game = match_node
	format = GameManager.team_size
	draft = ProfileManager.team_sheet(format)
	selected = "LCB" if format==11 else "CB"
	name = "TeamSheet"
	process_mode = Node.PROCESS_MODE_ALWAYS
	color = Color("091724")
	z_index = 90
	parent.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(board)
	board.size = Vector2(1120,620)
	resized.connect(_fit)
	_fit()
	_label("TEAM PLAN     /     %dv%d" % [format,format],32,12,26,LIME)
	_button("BACK",886,10,190,close)
	var grass := ColorRect.new()
	grass.color = Color("124641")
	grass.position = Vector2(32,90)
	grass.size = Vector2(535,494)
	board.add_child(grass)
	grass.draw.connect(func():
		var chalk := Color("5b9585")
		grass.draw_rect(Rect2(1,1,533,492),chalk,false,2)
		grass.draw_line(Vector2(0,247),Vector2(535,247),chalk,2)
		grass.draw_arc(Vector2(267,247),57,0,TAU,64, chalk,2,true)
		for y in [1,413]:
			grass.draw_rect(Rect2(154,y,226,80),chalk,false,2))
	for row in 4:
		var positions: Array = ROWS[format][row]
		for i in positions.size():
			var role: String = positions[i]
			var x := 251.0 + (i-(positions.size()-1)*0.5)*125
			slot_buttons[role] = _button(role,x,125+row*122,97,_select.bind(role))
	caption = _label("",608,76,20,LIME)
	order = _button("",608,128,468,func(): _cycle(selected,ORDERS))
	_label("RESTART ROUTINES",608,196,17,Color("9ebbc9"))
	corner = _button("",608,246,468,func(): _cycle("corner",CORNERS))
	free = _button("",608,310,468,func(): _cycle("free",FREE))
	if game != null:
		bench = _button("",608,388,468,_next)
		swap = _button("",608,453,468,_swap)
	else:
		_label("Change your bench from Pause during a match.",608,399,17,Color("abc5d2"))
		_label("Your own player stays under manual control.",608,441,17,Color("abc5d2"))
	_button("SAVE PLAN",608,531,468,_save,true)
	_select(selected)

func _fit() -> void:
	var inset := Vector2.ZERO
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		var screen := DisplayServer.screen_get_size()
		if safe.has_area() and screen.x>0 and screen.y>0:
			inset = Vector2(safe.position.max(screen-safe.end))*size/Vector2(screen)
	var room := size-inset*2
	var ratio := minf(room.x/1120,room.y/620)
	board.scale = Vector2.ONE*ratio
	board.position = (size-board.size*ratio)*0.5

func _label(text: String,x: float,y: float,px: int,tint: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.position = Vector2(x,y)
	l.size = Vector2(475,48)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",tint)
	board.add_child(l)
	return l

func _button(text: String,x: float,y: float,w: float,action: Callable,accent := false) -> Button:
	var b := Button.new()
	b.position = Vector2(x,y)
	b.size = Vector2(w,54)
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",19)
	for state in ["normal","hover","pressed","disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = LIME if accent else Color("203b50") if state=="normal" else Color("31546a")
		style.set_corner_radius_all(10)
		b.add_theme_stylebox_override(state,style)
		b.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",Color("09212a") if accent else Color.WHITE)
	b.pressed.connect(action)
	board.add_child(b)
	return b

func _cycle(key: String, values: Array) -> void:
	draft[key] = (int(draft.get(key,0))+1)%values.size()
	_refresh()

func _select(role: String) -> void:
	selected = role
	index = 0
	if game != null:
		options = game.reserves_for(role)
	_refresh()

func _next() -> void:
	if not options.is_empty():
		index = (index+1)%options.size()
	_refresh()

func _refresh() -> void:
	for key in slot_buttons:
		var active: bool = key==selected
		var style := StyleBoxFlat.new()
		style.bg_color = LIME if active else Color("1e384c")
		style.set_corner_radius_all(12)
		for state in ["normal","hover","pressed"]:
			slot_buttons[key].add_theme_stylebox_override(state,style)
			slot_buttons[key].add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",Color("0a1927") if active else Color.WHITE)
		slot_buttons[key].text = key + (" •" if draft.get(key,0)!=0 else "")
	caption.text = selected+"    /    OFF-BALL MOVEMENT"
	order.disabled = selected=="GK"
	order.text = "Keeper AI" if order.disabled else "Instruction    /    "+ORDERS[int(draft.get(selected,0))]+"    ›"
	corner.text = "Corner    /    "+CORNERS[int(draft.get("corner",0))]+"    ›"
	free.text = "Free kick    /    "+FREE[int(draft.get("free",0))]+"    ›"
	if game != null:
		var p: Variant = game.player_in_role(selected)
		caption.text = "%s   /   %s   /   %d%% stamina" % [selected,str(p.get_meta("sub_name","You" if p.is_human else "Starter")).left(16),roundi(p.current_stamina)]
		order.disabled = order.disabled or p.is_human
		if p.is_human:
			order.text = "Manual control"
		bench.disabled = options.is_empty()
		swap.disabled = bench.disabled
		bench.text = "Unavailable for this slot" if bench.disabled else "Bench    /    "+str(options[index].name).left(20)+"    ›"
		swap.text = "SUB NOW     /     %d LEFT" % (3-game.used_reserves.size())

func _swap() -> void:
	if not options.is_empty() and game.substitute(selected,options[index].key):
		_select(selected)

func _save() -> void:
	var plans: Dictionary = ProfileManager.settings.get("team_sheets",{}).duplicate(true)
	plans[str(format)] = draft.duplicate()
	ProfileManager.settings["team_sheets"] = plans
	ProfileManager.save_profiles()
	if game != null:
		game.apply_sheet()
	close()

func close() -> void:
	hide()
	queue_free()
