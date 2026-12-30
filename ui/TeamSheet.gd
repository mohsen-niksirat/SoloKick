extends ColorRect

const ROWS := {5:[["ST"],["LM","RM"],["CB"],["GK"]],7:[["ST"],["LM","RM"],["LB","CB","RB"],["GK"]],11:[["LW","ST","RW"],["LCM","CDM","RCM"],["LB","LCB","RCB","RB"],["GK"]]}
const ORDERS := ["Balanced","Hold position","Join attack","Stay wide"]
const CORNERS := ["Standard","Short corner","Near post","Far post"]
const FREE := ["Standard","Short option","Attack box"]
const LIME := Color("c5fc50")
var plan_board: Control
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
	if game != null:
		_button("MATCH STATS",620,10,245,_show_stats,true)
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
		slot_buttons[key].text = key + (" â€¢" if draft.get(key,0)!=0 else "")
		if game!=null:
			var member:Variant=game.player_in_role(key)
			if member==null:
				slot_buttons[key].text=key+" RC"
				style.bg_color=Color("ad2638")
			elif member.get_meta("cautions",0)>0:
				slot_buttons[key].text=key+" YC"
				style.bg_color=Color("e6ae31")
	caption.text = selected+"    /    OFF-BALL MOVEMENT"
	order.disabled = selected=="GK"
	order.text = "Keeper AI" if order.disabled else "Instruction    /    "+ORDERS[int(draft.get(selected,0))]+"    â€º"
	corner.text = "Corner    /    "+CORNERS[int(draft.get("corner",0))]+"    â€º"
	free.text = "Free kick    /    "+FREE[int(draft.get("free",0))]+"    â€º"
	if game != null:
		var p: Variant = game.player_in_role(selected)
		if p==null:
			caption.text=selected+"  /  SENT OFF"
			order.disabled=true
			bench.disabled=true
			swap.disabled=true
			bench.text="No replacement"
			return
		caption.text = "%s   /   %s   /   %d%% stamina" % [selected,str(p.get_meta("sub_name","You" if p.is_human else "Starter")).left(16),roundi(p.current_stamina)]
		order.disabled = order.disabled or p.is_human
		if p.is_human:
			order.text = "Manual control"
		bench.disabled = options.is_empty()
		swap.disabled = bench.disabled
		bench.text = "Unavailable for this slot" if bench.disabled else "Bench    /    "+str(options[index].name).left(20)+"    â€º"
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
	if plan_board:
		board.queue_free()
		board=plan_board
		plan_board=null
		board.show()
		_fit()
		return
	hide()
	queue_free()


const BLUE := Color("67cfff")
const RED := Color("ff8780")

func _show_stats() -> void:
	if plan_board or game==null:
		return
	plan_board=board
	plan_board.hide()
	board=Control.new()
	add_child(board)
	board.size=plan_board.size
	_fit()
	var stats: Dictionary=game.match_summary()
	_label("SHOT MAP",32,12,26,LIME)
	_label("Both teams attack up. Larger dots mean higher xG.",32,61,18,Color("acc5d9"))
	_button("TACTICS",886,10,190,close,true)
	var pitch := ColorRect.new()
	pitch.position=Vector2(32,120)
	pitch.size=Vector2(520,450)
	pitch.color=Color("124641")
	board.add_child(pitch)
	pitch.draw.connect(_draw_shots.bind(pitch))
	if game.metrics.shots.is_empty():
		_label("No shots yet",226,320,20,Color.WHITE)
	_label("BLUE",606,68,21,BLUE)
	_label("RED",1012,68,21,RED)
	_label("Fouls %d-%d    Yellow %d-%d    Red %d-%d" % [stats.fouls[0],stats.fouls[1],stats.yellow[0],stats.yellow[1],stats.red[0],stats.red[1]],602,562,18,LIME)
	var rows := [["Possession",[stats.control,100-stats.control]],["Shots",stats.shots],
		["On target",stats.on_target],["Expected goals",stats.xg],
		["Passes",stats.passes],["Saves",stats.saves],["Blocks",stats.blocks]]
	for i in rows.size():
		var y := 120+i*65
		var values: Array=rows[i][1]
		var fmt := "%d%%" if i==0 else "%.2f" if i==3 else "%d"
		var title := _label(rows[i][0],600,y,19,Color.WHITE)
		title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		_label(fmt % values[0],606,y,21,BLUE)
		var right := _label(fmt % values[1],594,y,21,RED)
		right.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		var total := float(values[0]+values[1])
		for side in 2:
			var bar := ColorRect.new()
			var width := 460.0*float(values[side])/total if total>0 else 230.0
			bar.size=Vector2(width,5)
			bar.position=Vector2(606 if side==0 else 1066-width,y+49)
			bar.color=(BLUE if side==0 else RED) if total>0 else Color("345065")
			board.add_child(bar)

func _draw_shots(pitch:ColorRect) -> void:
	var chalk := Color("609784")
	pitch.draw_rect(Rect2(1,1,518,448),chalk,false,2)
	pitch.draw_line(Vector2(0,225),Vector2(520,225),chalk,2)
	pitch.draw_arc(Vector2(260,225),50,0,TAU,48,chalk,2)
	for y in [1,373]:
		pitch.draw_rect(Rect2(132,y,256,76),chalk,false,2)
	for shot in game.metrics.shots:
		var point := Vector2(0.5+shot[3]/GameManager.get_pitch_width(),0.5-shot[4]/GameManager.get_pitch_length())*pitch.size
		var radius := 5.0+8.0*clampf(shot[7],0,1)
		point=point.clamp(Vector2.ONE*radius,pitch.size-Vector2.ONE*radius)
		pitch.draw_circle(point,radius,Color("071724"))
		pitch.draw_circle(point,radius-2,BLUE if shot[0]==0 else RED)
