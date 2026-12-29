extends Control
## Offline starting screen. The line-up diagram doubles as a tactical preview.
const INK := Color("0a141e")
const LIME := Color("c5fc50")
const WHITE := Color("f4faf7")
const MUTED := Color("a5bbca")
const SHAPES := {
	5: [1, 2, 1],
	7: [3, 2, 1],
	11: [4, 3, 3]
}
var display: FontVariation
var host: Variant
var mode: Button
var formation: Button
var canvas := Control.new()


func setup(menu: Control) -> void:
	host = menu
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	display = FontVariation.new()
	display.base_font = load("res://assets/fonts/Sora-VF.subset.woff2")
	display.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("weight"): 850}
	display.variation_transform = Transform2D(Vector2.RIGHT, Vector2(-0.09,1), Vector2.ZERO)
	add_child(canvas)
	resized.connect(_fit)
	_button("TACTICS", Rect2(681,36,165,48), _edit)
	var pitch_button := Button.new()
	pitch_button.flat = true
	pitch_button.focus_mode = Control.FOCUS_NONE
	pitch_button.position = Vector2(682,190)
	pitch_button.size = Vector2(466,322)
	pitch_button.pressed.connect(_edit)
	canvas.add_child(pitch_button)
	_button("MY CLUB", Rect2(858,36,162,48), _open_club)
	_button("SETTINGS", Rect2(1032,36,178,48), func(): host._settings_btn.pressed.emit())
	_button("LAN PLAY", Rect2(392,438,138,82), host._on_play_online_pressed)
	_button("KICK OFF    ➜", Rect2(70,438,308,82), host._on_play_pressed, true)
	_button("TRAINING", Rect2(70,534,222,60), func(): preload("res://ui/SeasonHub.gd").new().open(host,true))
	_button("SEASON", Rect2(495,36,172,48), func(): preload("res://ui/SeasonHub.gd").new().open(host,false))
	_button("BOSS DUEL", Rect2(306,534,224,60), host._on_boss_duel_pressed)
	formation = _button("", Rect2(682,536,218,55), _cycle_size)
	mode = _button("", Rect2(914,536,234,55), _cycle_plan)
	_fit()
	refresh()

func _edit() -> void:
	if not host.has_node("TeamSheet"):
		preload("res://ui/TeamSheet.gd").new().open(host)

func _fit() -> void:
	var ratio := minf(size.x/1280.0, size.y/720.0)
	canvas.scale = Vector2.ONE * ratio
	canvas.position = (size - Vector2(1280,720)*ratio)*0.5
	queue_redraw()

func _open_club() -> void:
	host._refresh_match_setup_ui()
	hide()
	host.get_node("Margin").show()

func _cycle_size() -> void:
	GameManager.team_size = {5:7,7:11,11:5}[GameManager.team_size]
	refresh()

func _cycle_plan() -> void:
	GameManager.team_mentality = (GameManager.team_mentality + 1) % 3
	refresh()

func refresh() -> void:
	var n := GameManager.team_size
	formation.text = "%d v %d    ›" % [n,n]
	mode.text = ["DEEP BLOCK", "BALANCED", "HIGH PRESS"][GameManager.team_mentality] + "    ›"
	queue_redraw()

func _button(title: String, box: Rect2, callback: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = title
	b.position = box.position
	b.size = box.size
	b.add_theme_font_size_override("font_size", 27 if primary else 17)
	b.add_theme_font_override("font", display)
	for state in ["normal","hover","pressed","disabled","focus"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(8)
		style.bg_color = LIME if primary else Color("203547")
		if state == "hover" or state == "pressed":
			style.bg_color = style.bg_color.lightened(0.17)
		if state == "focus":
			style.draw_center = false
			style.set_border_width_all(2)
			style.border_color = WHITE
		b.add_theme_stylebox_override(state,style)
		b.add_theme_color_override("font_" + ("" if state == "normal" else state+"_") + "color", INK if primary else WHITE)
	b.pressed.connect(callback)
	canvas.add_child(b)

	return b

func _label(s: String, x: float, y: float, px: int, color: Color, strong := false) -> void:
	draw_string(display if strong else get_theme_default_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size), INK)
	if host == null:
		return
	draw_set_transform(canvas.position,0,canvas.scale)
	var plan := GameManager.team_mentality
	var n := GameManager.team_size
	var profile: Dictionary = EconomyGateway.match_profile()
	var role := str(profile.get("role","FWD"))
	var number := int(profile.get("jersey_number",10))
	draw_colored_polygon(PackedVector2Array([Vector2(730,0),Vector2(1280,0),Vector2(1280,720),Vector2(480,720)]),Color("0f2130"))
	for i in 25:
		draw_line(Vector2(700+i*31,0),Vector2(450+i*31,720),Color("192f40"),1.0,true)
	for i in 3:
		draw_line(Vector2(74+i*12,75),Vector2(86+i*12,44),LIME,7,true)
	_label("SOLOKICK",126,73,32,WHITE,true)
	_label("NEXT   /   "+ProfileManager.rival_name().to_upper(),70,186,18,LIME,true)
	_label("MATCH",63,285,101,WHITE,true)
	_label("DAY",63,380,101,LIME,true)
	_label("%s    /    %s    /    #%d" % [str(profile.get("name","Player")).left(18),role,number],72,414,21,MUTED)
	draw_line(Vector2(70,117),Vector2(1210,117),Color("314459"),1.5)
	draw_line(Vector2(70,634),Vector2(1210,634),Color("314459"),1.5)
	_label("TEAM PLAN",682,168,19,WHITE,true)
	var rows: Array = SHAPES[n]
	_label("-".join(PackedStringArray(rows)),1072,168,22,LIME,true)
	var pitch := Rect2(682,190,466,322)
	for i in 8:
		draw_rect(Rect2(682,190+i*40.25,466,40.25), Color("164744") if i%2 else Color("15413e"))
	var chalk := Color("52867c")
	draw_rect(pitch,chalk,false,2)
	draw_line(Vector2(682,351),Vector2(1148,351),chalk,2)
	draw_arc(Vector2(915,351),45,0,TAU,64,chalk,2,true)
	for y in [190,454]:
		draw_rect(Rect2(820,y,190,58),chalk,false,2)
	for row in 4:
		var count: int = 1 if row == 0 else rows[row-1]
		var depth: float = [482,412,331,244][row]
		if row > 0:
			depth -= (plan-1)*20
		for i in count:
			var x := 915.0 + (i - (count-1)*0.5)*(350.0/maxi(2,count-1))
			var point := Vector2(x,depth)
			var selected: bool = ["GK","DEF","MID","FWD"][row] == role and i == (floori(count*0.5) if role == "FWD" else 0)
			if row > 0 and plan != 1:
				var tip := point + Vector2(0,(1-plan)*35)
				draw_line(point,tip,LIME,2,true)
				for side in [-1,1]:
					draw_line(tip,tip+Vector2(side*6,(plan-1)*7),LIME,2,true)
			draw_circle(point+Vector2(0,4),17,Color("092e30"),true,-1,true)
			draw_circle(point,16,LIME if selected else WHITE,true,-1,true)
			if selected:
				draw_arc(point,21,0,TAU,36,LIME,2,true)
				_label(str(number),x-(9 if number>9 else 5),depth+6,16,INK,true)
			else:
				draw_circle(point,6,Color("22504e"),true,-1,true)
	_label(["Stay compact and break on the counter.","Keep passing options on both sides.","Press higher and push the fullbacks forward."][plan],682,619,16,MUTED)
	_label("CLUB   /   LV %d" % int(profile.get("level",1)),70,682,18,WHITE,true)
	_label("%d CR" % ProfileManager.get_credits(),1040,682,19,LIME,true)
