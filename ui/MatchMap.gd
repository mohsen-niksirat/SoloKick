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

func _touch_table(font: Font) -> void:
	var muted := Color("a4b5c7")
	var white := Color("edf6ff")
	for side in 2:
		var base := side*222
		var ink := Color("73d8ff") if side==0 else Color("ff9591")
		draw_string(font,Vector2(base+5,17),"BLUE" if side==0 else "RED",HORIZONTAL_ALIGNMENT_LEFT,55,14,ink)
		for col in 3:
			draw_string(font,Vector2(base+43+col*57,17),["First","Won","Cut"][col],HORIZONTAL_ALIGNMENT_CENTER,56,13,muted)
		for row in size_per_team:
			var slot := side*size_per_team+row
			var y := 24+row*19
			var entry: Dictionary = data.receptions.get(slot,{})
			if row%2==0:
				draw_rect(Rect2(base+2,y,214,19),Color(ink,0.08))
			draw_string(font,Vector2(base+6,y+14),roles[slot],HORIZONTAL_ALIGNMENT_LEFT,37,12,ink)
			var values := ["–","–","–"]
			if not entry.is_empty():
				if entry.reached>0:
					values[0] = "%d/%d" % [entry.first,entry.reached]
				values[1] = "%d/%d" % [entry.controlled,entry.targeted]
				values[2] = str(entry.cut)
			for col in 3:
				draw_string(font,Vector2(base+43+col*57,y+14),values[col],HORIZONTAL_ALIGNMENT_CENTER,56,13,white if values[col]!="–" else muted)
	draw_string(font,Vector2(0,254),"First: instant traps / ground balls in reach",HORIZONTAL_ALIGNMENT_CENTER,440,13,white)
	draw_string(font,Vector2(0,273),"Won: controlled / targeted    •    Cut: intercepted",HORIZONTAL_ALIGNMENT_CENTER,440,13,white)


func _draw() -> void:
	var font := get_theme_default_font()
	if selected == -3:
		_touch_table(font)
		return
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
		var m := MatchRules.markings(length_m)
		var scale_m := pitch.size/Vector2(width_m,length_m)
		draw_arc(pitch.get_center(),m.circle*minf(scale_m.x,scale_m.y),0,TAU,32,line)
		for box in [m.box,m.goal_area]:
			var extent: Vector2 = box*scale_m
			for y in [0.0,pitch.size.y-extent.y]:
				draw_rect(Rect2(origin+Vector2((pitch.size.x-extent.x)*0.5,y),extent),line,false,1)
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
