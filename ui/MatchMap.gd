extends Control

var data: RefCounted
var size_per_team := 5
var width_m := 24.0
var length_m := 40.0
var selected := -1
var roles := []

func setup(source: RefCounted, game: Node) -> void:
	data = source
	size_per_team = GameManager.team_size
	width_m = GameManager.get_pitch_width()
	length_m = GameManager.get_pitch_length()
	roles.resize(2 * size_per_team)
	for p in game.all_players:
		roles[p.net_slot_id] = str(p.get_meta("sub_role",p.role))
	custom_minimum_size = Vector2(440,284)
	mouse_filter = MOUSE_FILTER_IGNORE

func _draw() -> void:
	var font := get_theme_default_font()
	for side in 2:
		var origin := Vector2(12+side*221,33)
		var pitch := Rect2(origin,Vector2(196,197))
		var ink := Color("73d8ff") if side==0 else Color("ff9591")
		var slot := side*size_per_team+selected
		var label := "BLUE" if side==0 else "RED"
		if selected>=0:
			label += "  " + roles[slot]
		draw_string(font,origin-Vector2(0,10),label, HORIZONTAL_ALIGNMENT_LEFT,100,15,ink)
		draw_string(font,origin-Vector2(0,10),"%.2f xG" % data.xg[side],HORIZONTAL_ALIGNMENT_RIGHT,196,15,Color.WHITE)
		draw_rect(pitch,Color("103f3d"))
		var bins := []
		bins.resize(48)
		bins.fill(0)
		for id in data.maps:
			if (selected>=0 and id!=slot) or int(id/size_per_team)!=side:
				continue
			for i in 48:
				bins[i] += data.maps[id][i]
		var peak := maxi(1,bins.max())
		var cell := pitch.size/Vector2(6,8)
		for i in 48:
			var intensity := float(bins[i])/peak
			draw_rect(Rect2(origin+cell*Vector2(i%6,7-int(i/6)),cell),Color(0.28+0.7*intensity,0.89,0.32,intensity*0.82))
		var line := Color(1,1,1,0.55)
		draw_rect(pitch,line,false,1)
		draw_line(origin+Vector2(0,98),origin+Vector2(196,98),line)
		draw_arc(pitch.get_center(),18,0,TAU,32,line)
		for y in [0,164]:
			draw_rect(Rect2(origin+Vector2(51,y),Vector2(94,33)),line,false,1)
		if selected == -2:
			var marked := 0
			var attempts := 0
			var blocked := 0
			for i in data.shots.size():
				var shot: Array = data.shots[i]
				if shot[0] != side:
					continue
				var contact: Dictionary = data.contacts[i]
				var tight: bool = contact.pressure >= 0.25
				var stopped: bool = contact.outcome == "block"
				attempts += 1
				marked += int(tight)
				blocked += int(stopped)
				var at := origin + pitch.size*Vector2(0.5+shot[3]/width_m,0.5-shot[4]/length_m)
				draw_circle(at,5,Color.BLACK)
				draw_circle(at,4,Color("ffc85b") if tight else Color.WHITE)
				if stopped:
					draw_arc(at,7,0,TAU,20,Color("ff7065"),2)
			var line_text := "Pressure %d/%d   Blocked %d" % [marked,attempts,blocked]
			draw_string(font,origin+Vector2(0,216),line_text,HORIZONTAL_ALIGNMENT_CENTER,196,13,ink)
			continue
		var lost := 0
		for event in data.turnovers:
			if event[0]!=side:
				continue
			lost += 1
			if selected<0:
				var pt := origin+pitch.size*Vector2(0.5+event[3]/width_m,0.5-event[4]/length_m)
				draw_line(pt-Vector2(2,2),pt+Vector2(2,2),Color("ff9354"),2)
				draw_line(pt-Vector2(2,-2),pt+Vector2(2,-2),Color("ff9354"),2)
		if selected<0:
			for event in data.shots:
				if event[0]==side:
					var pt := origin+pitch.size*Vector2(0.5+event[3]/width_m,0.5-event[4]/length_m)
					draw_circle(pt,4,Color.BLACK)
					draw_circle(pt,3,Color.WHITE)
		draw_string(font,origin+Vector2(0,216),"Team losses  %d" % lost,HORIZONTAL_ALIGNMENT_CENTER,196,14,ink)
	var caption := "● Shots    × Lost ball    ↑ Attack    •    xG estimate" if selected<0 else "Player movement   ↑ Attack   •   Team xG estimate"
	if selected == -2:
		caption = "Gold = pressure   White = low pressure   Ring = blocked"
	draw_string(font,Vector2(0,273),caption,HORIZONTAL_ALIGNMENT_CENTER,440,14,Color.WHITE)
