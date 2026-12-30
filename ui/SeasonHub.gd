extends ColorRect

const GREEN := Color("c5fc50")
var page := Control.new()
var menu: Variant
var clip: Dictionary
var pitch: Control
var scrub: HSlider
var play: Button
var cursor := 0.0
var playing := false
var selected := 0

func open(host: Control,training: bool) -> void:
	menu = host
	name = "SeasonHub"
	color = Color("091724")
	z_index = 92
	host.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(page)
	resized.connect(_fit)
	_fit()
	if training:
		_training()
	else:
		_season()

func _fit() -> void:
	var scale_factor := minf(size.x/1260,size.y/710)
	page.scale = Vector2.ONE*scale_factor
	page.position = (size-Vector2(1120,620)*scale_factor)/2

func _text(value: String,x: int,y: int,font := 20,tint := Color.WHITE) -> Label:
	var label := Label.new()
	label.text = value
	label.position = Vector2(x,y)
	label.add_theme_font_size_override("font_size",font)
	label.add_theme_color_override("font_color",tint)
	page.add_child(label)
	return label

func _button(value: String,x: int,y: int,w: int,action: Callable) -> Button:
	var b := Button.new()
	b.position = Vector2(x,y)
	b.size = Vector2(w,58)
	b.text = value
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",20)
	for state in ["normal","pressed","hover"]:
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(10)
		box.bg_color = Color("1e384e") if state=="normal" else Color("305672")
		b.add_theme_stylebox_override(state,box)
	b.pressed.connect(action)
	page.add_child(b)
	return b

func _header(title: String) -> void:
	playing = false
	for child in page.get_children():
		page.remove_child(child)
		child.queue_free()
	_text(title,0,4,36,GREEN)
	_button("BACK",938,0,180,queue_free)

func _training() -> void:
	_header("TRAINING GROUND")
	var records: Dictionary = ProfileManager.career.get("drills",{})
	var names := ["Free practice","Close control","Finishing"]
	var tips := ["Explore the pitch and try any shot.","Carry the ball through five green gates.","Beat the keeper in five attempts."]
	var best := ["No limits","Best    %.2f s" % (int(records.get("gates",0))/100.0) if records.has("gates") else "No time yet","Best    %d / 5" % int(records.get("finish",0))]
	for i in 3:
		var y := 125+i*158
		_text("0%d" % (i+1),0,y,31,GREEN)
		_text(names[i],85,y,27)
		_text(tips[i],85,y+47,20,Color("aac2cf"))
		_text(best[i],650,y+16,19,GREEN)
		_button("START   ›",934,y+6,184,menu._on_practice_pressed.bind(i))

func _table(previous:=false) -> void:
	_header("LEAGUE TABLE")
	_button("SEASON",748,0,170,_season)
	var pm:=ProfileManager
	var history:Array=pm.career.get("seasons",[])
	var data:Dictionary=history.back() if previous and not history.is_empty() else pm.league
	var rounds:Array=data.get("rounds",[])
	if not history.is_empty() and history.back().get("rank",0)>0:
		_button("CURRENT" if previous else "LAST SEASON",500,0,220,_table.bind(not previous))
	_text("Season %d    /    %d of 5 played" % [data.season,data.matchday if previous else int(data.matchday)-1],0,96,23,GREEN)
	if rounds.size()!=(5 if previous else int(data.matchday)-1):
		_text("This season started before league tables. Reach 10 points to win.",0,185,23)
		_text("Full standings start next season.",0,245,21,GREEN)
		return
	var table:=pm.LeagueSim.standings(rounds,pm.RIVALS)
	var columns:=[0,52,270,338,406,474,542,610,688]
	for j in columns.size():
		_text(["#","CLUB","W","D","L","GF","GA","GD","PTS"][j],columns[j],160,17,Color("94bacc"))
	for i in table.size():
		var r:Dictionary=table[i]
		var values:=[i+1,r.club,r.w,r.d,r.l,r.gf,r.ga,r.gd,r.pts]
		for j in columns.size():
			_text(str(values[j]),columns[j],207+i*53,20,GREEN if r.club==pm.LeagueSim.CLUB else Color.WHITE)
	_text("LATEST RESULTS",780,160,18,GREEN)
	if rounds.is_empty():
		_text("No matches yet",780,213,19)
	else:
		for i in 3:
			var f:Dictionary=rounds.back()[i]
			_text("%s   /   %s" % [f.home,f.away],780,209+i*94,17)
			var score:="%d - %d" % [f.gf,f.ga]
			if f.gf==f.ga and f.result!=0:
				score+="   pens: "+str(f.home if f.result>0 else f.away)
			_text(score,780,240+i*94,19,GREEN)
	_text("First place wins 500 CR. Ties use goal difference, goals scored, wins, then club name.",0,562,18,Color("94bacc"))

func _transfers(confirm:=-1) -> void:
	_header("TRANSFERS")
	_button("SEASON",740,0,178,_season)
	var pm:=ProfileManager
	var roster:Dictionary=pm.career.get("signings",{})
	_text("%d CR" % pm.wallet_credits,445,12,24,GREEN)
	_text("Signed players join your bench. Use Pause > Tactics / Subs during a match.",0,88,20)
	_text("Every 2 appearances add 1 specialty point, up to +6.",0,126,18,Color("94bacc"))
	for i in pm.LeagueSim.SCOUTS.size():
		var played:=int(roster.get(str(i),0))
		var entry:=pm.LeagueSim.signing(i,played)
		var y:=185+i*70
		_text(entry.role,0,y,20,GREEN)
		_text(entry.name,100,y,21)
		_text("%s   %d" % [str(entry.skill).to_upper(),entry.stats[entry.skill]],290,y,20)
		if roster.has(str(i)):
			_text("SIGNED    /    %d games" % played,650,y,19,GREEN)
		else:
			var action:=_buy.bind(i) if confirm==i else _transfers.bind(i)
			var btn:=_button(("CONFIRM  " if confirm==i else "SIGN  ")+"%d CR" % entry.fee,798,y-14,316,action)
			btn.disabled=pm.wallet_credits<entry.fee
			if btn.disabled:
				_text("Need %d CR" % (entry.fee-pm.wallet_credits),560,y,18)
			elif confirm==i:
				_button("CANCEL",590,y-14,178,_transfers)

func _buy(id:int) -> void:
	if ProfileManager.sign_reserve(id) and menu.has_method("_refresh_ui"):
		menu._refresh_ui()
	_transfers()

func _redeem() -> void:
	if ProfileManager.redeem_growth() and menu.has_method("_refresh_ui"):
		menu._refresh_ui()
	_development()

func _development(confirm:=false) -> void:
	_header("PLAYER GROWTH")
	_button("SEASON",740,0,178,_season)
	var p:=ProfileManager.get_active_profile()
	var points:=ProfileManager.growth_points()
	_text("%s    /    %s    /    Level %d" % [str(p.name).left(18),p.role,p.level],0,92,25,GREEN)
	_text("%d XP to next level" % (200-int(p.xp)%200),730,94,21)
	_text("%d matches    /    %d goals    /    %d available points" % [p.matches_played,p.goals_scored,points],0,153,21)
	if ProfileManager.fully_trained():
		_text("All skills maxed. Exchange one point for %d CR." % ProfileManager.MAX_GROWTH_CREDIT,0,202,18,Color("94bacc"))
		_button("CONFIRM" if confirm else "EXCHANGE",730,177,190,_redeem if confirm else _development.bind(true)).disabled=points<1
		if confirm:
			_button("CANCEL",930,177,175,_development)
	else:
		_text("Each level earns one point. Choose a skill to increase by one.",0,202,18,Color("94bacc"))
	for i in ProfileManager.STAT_KEYS.size():
		var key:String=ProfileManager.STAT_KEYS[i]
		var x:=int(i%2)*560
		var y:=276+int(i/2)*106
		var value:=int(p.attributes[key])
		_text(key.to_upper(),x,y,21)
		_text(str(value),x+208,y,23,GREEN)
		var button:=_button("MAX" if value>=99 else "+1 POINT",x+303,y-13,190,_grow.bind(key))
		button.disabled=points<1 or value>=99

func _grow(key:String) -> void:
	if ProfileManager.spend_growth(key) and menu.has_method("_refresh_ui"):
		menu._refresh_ui()
	_development()

func _season() -> void:
	_header("SEASON   /   %02d" % int(ProfileManager.league.get("season",1)))
	_button("GROWTH",286,0,136,_development)
	_button("MATCH HISTORY",432,0,222,_history)
	_button("SAVED GOALS",670,0,244,_clips)
	_button("TABLE",662,86,192,_table)
	_button("TRANSFERS",870,86,247,_transfers)
	var table := ProfileManager.league
	_text("Matchday %d     •     %d pts     •     %d W    %d D    %d L" % [table.matchday,table.points,table.wins,table.draws,table.losses],0,96,25)
	for column in [["RIVALS",0],["STYLE",196],["W    D    L",353],["LAST",510]]:
		_text(column[0],column[1],185,17,Color("9cbdc8"))
	for i in ProfileManager.RIVALS.size():
		var rival: String = ProfileManager.RIVALS[i]
		var data: Variant = ProfileManager.career.get("rivals",{}).get(rival,{})
		if not data is Dictionary:
			data = {}
		var y := 233+i*69
		var tint := GREEN if i==ProfileManager.rival_index() else Color.WHITE
		_text(rival,0,y,21,tint)
		_text(["Deep block","Balanced","High press"][ProfileManager.STYLES[i]+1],196,y,19,tint)
		_text("%d    %d    %d" % [data.get("W",0),data.get("D",0),data.get("L",0)],353,y,19,tint)
		_text(str(data.get("last","—")),510,y,19,tint)
	var history: Array = ProfileManager.career.get("seasons",[])
	_text("SEASON HISTORY",664,181,20,GREEN)
	if history.is_empty():
		_text("Finish the league to see your first recap.",664,236,18)
	for i in history.size():
		var s: Dictionary = history[-1-i]
		_text("S%02d     %d pts    %d–%d–%d     GF %d    GA %d    %s" % [s.get("season",0),s.get("points",0),s.get("wins",0),s.get("draws",0),s.get("losses",0),s.get("goals_for",0),s.get("goals_against",0),"★" if s.get("champion",false) else ""],664,229+i*36,18)

func _history(index := 0) -> void:
	_header("MATCH HISTORY")
	_button("SEASON",718,0,196,_season)
	var history: Array = ProfileManager.career.get("recent",[])
	if history.is_empty():
		_text("Finish a league match to see its stats here.",0,150,24)
		return
	index = clampi(index,0,history.size()-1)
	var entry: Dictionary = history[-1-index]
	_text("LAST %d" % history.size(),0,94,17,GREEN)
	for i in range(int(index/5)*5,mini(history.size(),int(index/5)*5+5)):
		var m: Dictionary = history[-1-i]
		var row := _button("%s    %s" % [m.get("result",""),m.get("rival","")],0,133+(i%5)*73,284,_history.bind(i))
		if index == i:
			row.add_theme_color_override("font_color",GREEN)
	_button("NEWER",0,514,134,_history.bind(index-1)).disabled = index==0
	_button("OLDER",150,514,134,_history.bind(index+1)).disabled = index==history.size()-1
	var n := int(entry.get("size",5))
	var seconds := int(entry.get("seconds",120))
	var level: String = ["Easy","Normal","Pro"][clampi(int(entry.get("difficulty",1)),0,2)]
	_text("S%02d     MD %d     /     %dv%d     /     %02d:%02d per half     /     %s" % [
		entry.get("season",1),entry.get("day",1),n,n,seconds/60,seconds%60,level],356,96,19,Color("9cbdc8"))
	_text("BLUE     %s     %s" % [entry.get("score",""),str(entry.get("rival","")).to_upper()],356,151,30,GREEN)
	_text(str(entry.get("venue","")),356,207,18)
	var control := int(entry.get("control",50))
	var values := [entry.get("shots",[0,0]),entry.get("passes",[0,0]),[control,100-control],entry.get("xg",[0,0])]
	var labels := ["Shots","Passes","Possession","Estimated xG"]
	if entry.has("on_target"):
		values.append_array([entry.on_target,entry.blocks,entry.saves])
		labels.append_array(["On target","Defensive blocks","Keeper saves"])
	for i in values.size():
		var y := 248+i*(47 if values.size()>4 else 77)
		var pair: Array = values[i]
		var fmt := "%.2f" if i==3 else "%d%%" if i==2 else "%d"
		_text(fmt % pair[0],356,y,22,Color("73d8ff"))
		_text(labels[i],655,y,20)
		_text(fmt % pair[1],1030,y,22,Color("ff9591"))
		var share := float(pair[0])/maxf(0.001,pair[0]+pair[1]) if pair[0]+pair[1]>0 else 0.5
		for side in 2:
			var bar := ColorRect.new()
			bar.position = Vector2(356+(720*share if side else 0),y+36)
			bar.size = Vector2(720*(1-share if side else share),6)
			bar.color = Color("ff9591") if side else Color("73d8ff")
			page.add_child(bar)
	_text("Parentheses show the penalty shootout score.",356,585,16,Color("9cbdc8"))

func _clips() -> void:
	_header("SAVED GOALS")
	_button("SEASON",730,0,184,_season)
	var goals := ProfileManager.saved_replays
	if goals.is_empty():
		_text("Tap SAVE GOAL during a goal replay to keep it here.",0,162,24)
		return
	for i in goals.size():
		_button("Goal %02d   /   %d km/h" % [goals.size()-i,int(goals[-1-i].get("speed_kmh",0))],0,84+i*53,305,_select.bind(i)).size.y = 47
	pitch = Control.new()
	pitch.position = Vector2(365,101)
	pitch.size = Vector2(750,385)
	page.add_child(pitch)
	pitch.draw.connect(_draw_clip)
	play = _button("PAUSE",365,536,165,_toggle)
	scrub = HSlider.new()
	scrub.position = Vector2(555,540)
	scrub.size = Vector2(558,48)
	scrub.value_changed.connect(func(value: float):
		cursor = value
		pitch.queue_redraw())
	page.add_child(scrub)
	_select(selected)

func _select(i: int) -> void:
	selected = i
	clip = ProfileManager.saved_replays[-1-i]
	cursor = 0
	var count: int = clip.get("samples",[]).size()
	playing = count>1
	play.disabled = not playing
	play.text = "PAUSE" if playing else "ARCHIVE"
	scrub.max_value = maxi(1,count-1)
	scrub.value = 0
	scrub.editable = playing
	pitch.queue_redraw()

func _toggle() -> void:
	playing = not playing
	play.text = "PAUSE" if playing else "PLAY"

func _process(delta: float) -> void:
	if playing:
		cursor = fmod(cursor+delta*20,clip.samples.size())
		scrub.set_value_no_signal(floorf(cursor))
		pitch.queue_redraw()

func _draw_clip() -> void:
	var s := pitch.size
	pitch.draw_rect(Rect2(Vector2.ZERO,s),Color("145346"))
	pitch.draw_rect(Rect2(Vector2.ZERO,s),Color("80b8a1"),false,2)
	pitch.draw_line(Vector2(s.x/2,0),Vector2(s.x/2,s.y),Color("80b8a1"),2)
	pitch.draw_arc(s/2,54,0,TAU,64,Color("80b8a1"),2)
	for edge in [0.0,s.x-104]:
		pitch.draw_rect(Rect2(edge,97,104,191),Color("80b8a1"),false,2)
		pitch.draw_rect(Rect2(edge if edge==0 else s.x-36,142,36,101),Color("80b8a1"),false,2)
	var title := "Goal %d   /   %s   /   %s" % [ProfileManager.saved_replays.size()-selected,clip.get("opponent","Archive"),"Blue" if int(clip.get("scoring_team",0))==0 else "Red"]
	pitch.draw_string(ThemeDB.fallback_font,Vector2(0,415),title,HORIZONTAL_ALIGNMENT_LEFT,-1,18,GREEN)
	if clip.get("samples",[]).is_empty():
		pitch.draw_string(ThemeDB.fallback_font,Vector2(155,190),"This older goal has no position data.",HORIZONTAL_ALIGNMENT_LEFT,-1,22)
		return
	var frame: Array = clip.samples[int(cursor)]
	var following: Array = clip.samples[mini(int(cursor)+1,clip.samples.size()-1)]
	var fraction := fmod(cursor,1.0)
	var previous := Vector2.ZERO
	for tick in range(maxi(0,int(cursor)-9),int(cursor)+1):
		var sample: Array = clip.samples[tick]
		var point := s/2+Vector2(-sample[1]/(100.0*clip.length),sample[0]/(100.0*clip.width))*s
		if not previous.is_zero_approx():
			pitch.draw_line(previous,point,GREEN,3,true)
		previous = point
	for i in range(frame.size()-2,-1,-2):
		var pos := s/2+Vector2(-lerpf(frame[i+1],following[i+1],fraction)/(100.0*clip.length),lerpf(frame[i],following[i],fraction)/(100.0*clip.width))*s
		var tint := Color.WHITE if i==0 else Color("55baff") if i<=(frame.size()-2)/2 else Color("ff7865")
		pitch.draw_circle(pos,10,Color("092333"))
		pitch.draw_circle(pos,7 if i==0 else 8,tint)
