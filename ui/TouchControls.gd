class_name TouchControls
extends CanvasLayer

signal camera_cycle_requested

@onready var joystick_base: Panel = $Root/JoystickBase
@onready var joystick_knob: Panel = $Root/JoystickBase/JoystickKnob
@onready var pass_btn: Button = $Root/ActionButtons/PassBtn
@onready var shoot_btn: Button = $Root/ActionButtons/ShootBtn
@onready var shot_power_bar: ProgressBar = $Root/ActionButtons/ShotPowerBar
@onready var tackle_btn: Button = $Root/ActionButtons/TackleBtn
@onready var cross_btn: Button = $Root/ActionButtons/CrossBtn

var _joystick_touch_index: int = -1
var _shoot_touch_index: int = -1
var _pass_touch_index: int = -1
var _tackle_touch_index: int = -1
var _cross_touch_index: int = -1
var _joystick_origin: Vector2 = Vector2.ZERO
var _joystick_max_radius: float = 110.0
var _joystick_sensitivity: float = 1.0
var _touch_move_dir: Vector2 = Vector2.ZERO
var _auto_sprint: bool = false
var _key_shift_held: bool = false

var _pass_origin := Vector2.ZERO
var _shot_origin := Vector2.ZERO
var _defer_pass := false
var _through := false
var _chip := false
var _curve := 0.0
var _queued_pass: bool = false
var _queued_shoot: bool = false
var _queued_shoot_power: float = 0.95
var _shoot_charging: bool = false
var _shoot_charge: float = 0.0
const SHOOT_CHARGE_TIME: float = 0.55
var _queued_tackle: bool = false
var _queued_cross: bool = false
var _power_bar_fill: StyleBoxFlat = null

var _last_aim_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
var restart_receiver: Node3D
var _cmd: PlayerCommand = null
var _last_has_ball_ui: bool = false

func set_has_ball(has_ball: bool) -> void:
	if has_ball == _last_has_ball_ui:
		return
	_last_has_ball_ui = has_ball
	if tackle_btn != null:
		tackle_btn.text = "SKILL\n(E)" if has_ball else "TACKLE\n(E)"

var _knob_style_normal: StyleBoxFlat = null
var _knob_style_sprint: StyleBoxFlat = null

var _penalty_guide := false
var _guide := Control.new()
var _seen_strike := 0
var _flash := 0.0
var _origin := Vector3.ZERO
var _route := Vector3.ZERO
var _tint := Color.WHITE

func _draw_guide() -> void:
	if _route.is_zero_approx():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(_origin) or cam.is_position_behind(_origin+_route):
		return
	var start := cam.unproject_position(_origin)
	var end := cam.unproject_position(_origin+_route)
	var dir := start.direction_to(end)
	var normal := dir.orthogonal()
	if dir.is_zero_approx():
		return
	var size := get_viewport().get_visible_rect().size
	var unit := clampf(size.y/540.0,0.8,2.5)
	if _penalty_guide:
		_guide.draw_line(start,end,Color(_tint,0.65),2*unit,true)
		_guide.draw_circle(end,10*unit,Color("102433"))
		_guide.draw_arc(end,8*unit,0,TAU,32,_tint,3*unit,true)
		_guide.draw_circle(end,2*unit,Color.WHITE)
		return
	var length := maxf(start.distance_to(end),unit*(88.0+_shoot_charge*62.0))
	for axis in 2:
		if absf(dir[axis])>0.001:
			var limit := size[axis]-unit*16 if dir[axis]>0 else unit*16
			length = minf(length,(limit-start[axis])/dir[axis])
	if length < 25*unit:
		return
	end = start + dir*length
	var tip := end-dir*14*unit
	var fill := _tint
	fill.a = smoothstep(0.0,0.16,_flash) if _flash>0 else 0.92
	var edge := Color(0.02,0.07,0.12,fill.a*0.82)
	_guide.draw_line(start+dir*9*unit,tip,edge,8*unit,true)
	_guide.draw_line(start+dir*9*unit,tip,fill,4*unit,true)
	_guide.draw_colored_polygon(PackedVector2Array([end+dir*3*unit,tip+normal*10*unit,tip-normal*10*unit]),edge)
	_guide.draw_colored_polygon(PackedVector2Array([end,tip+normal*7*unit,tip-normal*7*unit]),fill)

func _update_guide(delta: float) -> void:
	var game: Variant = get_parent()
	if game == null or not ("human_player" in game) or game.human_player == null or game.ball == null:
		return
	var player: Variant = game.human_player
	var ball: Variant = game.ball
	_flash = maxf(0,_flash-delta)
	if ball.strike_id != _seen_strike:
		_seen_strike = ball.strike_id
		_flash = 0
		if ball.last_kicker == player:
			_flash = 0.42
			_origin = ball.global_position
			_route = Vector3(ball.velocity.x,0,ball.velocity.z).normalized()*4.5
			_tint = Color("4cdeff") if ball.intended_receiver != null else Color("ffb43e")
	_penalty_guide=game.get("_restart_kind")=="PENALTY" and game.get("_restart_taker")==player
	if GameManager.is_penalty_shootout and GameManager.penalty_kicker_team==player.team and not game.get("_penalty_shot_taken"):
		_penalty_guide=true
	if _penalty_guide and game.has_method("penalty_direction"):
		_origin=ball.global_position
		var lane:Vector3=game.penalty_direction(player.team,game.penalty_axis)
		var goal_z:=float(GameManager.get_attack_dir_z(player.team))*GameManager.get_pitch_length()*0.5
		_route=lane*absf(goal_z-_origin.z)/maxf(0.1,absf(lane.z))
		_tint=Color("c5fc50").lerp(Color("ff613d"),_shoot_charge)
		_guide.queue_redraw()
		return
	if ball.owner_player == player:
		_flash = 0
		_origin = ball.global_position
		var mate: Variant = restart_receiver if ball.restart_frozen and is_instance_valid(restart_receiver) else player.find_best_pass_target(_last_aim_dir)
		if _shoot_charging:
			_route = _last_aim_dir*(3.6+3.6*_shoot_charge)
			_tint = Color("ffe359").lerp(Color("ff613d"),_shoot_charge)
		else:
			_route = player.pass_route(mate).normalized()*minf(4.0,_origin.distance_to(mate.global_position)) if mate != null else _last_aim_dir*3.0
			_tint = Color("4cdeff")
	elif _flash <= 0:
		if _route.is_zero_approx():
			return
		_route = Vector3.ZERO
	_guide.queue_redraw()

func _ready() -> void:
	_guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_guide)
	move_child(_guide,0)
	_guide.draw.connect(_draw_guide)
	_cmd = PlayerCommand.new()
	_setup_styles()
	_apply_touch_layout()

	if joystick_base != null:
		joystick_base.visible = fixed_stick

	# On touchscreens, disable Button mouse_filter so Godot's single-focus Button state
	# never steals or drops multi-touch fingers; we track each finger index in _input().
	var is_touch_device: bool = DisplayServer.is_touchscreen_available()
	for b in [pass_btn, shoot_btn, tackle_btn, cross_btn]:
		if b != null and is_touch_device:
			b.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if not is_touch_device:
		if pass_btn != null:
			pass_btn.button_down.connect(func(): _queued_pass = true)
		if shoot_btn != null:
			shoot_btn.button_down.connect(_start_shoot_charge)
			shoot_btn.button_up.connect(_release_shoot_charge)
			shoot_btn.pressed.connect(func():
				if _shoot_charging:
					_release_shoot_charge()
			)
		if tackle_btn != null:
			tackle_btn.button_down.connect(func():
				_queued_tackle = true
			)
		if cross_btn != null:
			cross_btn.button_down.connect(func(): _queued_cross = true)

var fixed_stick := false
var layout: Dictionary
const DEFAULT_CENTERS := [Vector2(93,93),Vector2(238,82),Vector2(192,220),Vector2(310,200)]

func controls() -> Array:
	return [shoot_btn,pass_btn,tackle_btn,cross_btn,joystick_base]

func place(index: int, center: Vector2) -> void:
	var item: Control = controls()[index]
	var screen := get_viewport().get_visible_rect().size
	var edge := item.size * item.scale * 0.5 + Vector2(14,14)
	center.x = clampf(center.x,edge.x,screen.x-edge.x)
	center.y = clampf(center.y,edge.y+112,screen.y-edge.y)
	item.global_position += center - item.get_global_rect().get_center()
	if index == 0:
		shot_power_bar.global_position += center - Vector2(0,edge.y+1) - shot_power_bar.get_global_rect().get_center()
	elif index == 4:
		_joystick_origin = center

func apply_layout(settings: Dictionary) -> void:
	layout = settings
	fixed_stick = settings.get("fixed",false)
	var factor := clampf(float(settings.get("button_scale",1.0)),0.75,1.35)
	var screen := get_viewport().get_visible_rect().size
	var items := controls()
	for i in items.size():
		var item: Control = items[i]
		item.pivot_offset = item.size*0.5
		item.scale = Vector2.ONE * (factor if i < 4 else 1.0)
		item.modulate.a = clampf(settings.get("opacity",1.0),0.3,1.0)
		var center: Vector2 = screen - DEFAULT_CENTERS[i]*factor if i<4 else Vector2(158,screen.y-190)
		var xy: Variant = settings.get("offsets",{}).get(str(i))
		if xy is Array and xy.size()==2 and (xy[0] is float or xy[0] is int):
			if xy[1] is float or xy[1] is int:
				center = Vector2(xy[0],xy[1])*screen
		place(i,center)
	joystick_base.visible = fixed_stick

func _resize_controls() -> void:
	reset_input()
	apply_layout(layout)

func _apply_touch_layout() -> void:
	if ProfileManager == null:
		return
	var st: Variant = ProfileManager.get("settings")
	if not (st is Dictionary):
		return
	var tl: Variant = st.get("touch_layout", {})
	if not (tl is Dictionary):
		return
	_joystick_sensitivity = clampf(float(tl.get("joystick_sensitivity", 1.0)), 0.7, 1.5)
	apply_layout(tl)
	get_viewport().size_changed.connect(_resize_controls)

func _process(delta: float) -> void:
	_update_guide(delta)
	if _shoot_charging:
		_shoot_charge = minf(1.0, _shoot_charge + delta / SHOOT_CHARGE_TIME)
		if shot_power_bar != null:
			shot_power_bar.value = _shoot_charge * 100.0
			if _power_bar_fill != null:
				if _shoot_charge < 0.5:
					_power_bar_fill.bg_color = Color(0.2, 0.85, 0.35).lerp(Color(1.0, 0.85, 0.15), _shoot_charge * 2.0)
				else:
					_power_bar_fill.bg_color = Color(1.0, 0.85, 0.15).lerp(Color(0.95, 0.2, 0.18), (_shoot_charge - 0.5) * 2.0)

func _start_shoot_charge() -> void:
	_shoot_charging = true
	_shoot_charge = 0.0
	if shot_power_bar != null:
		shot_power_bar.value = 0.0
		shot_power_bar.visible = true

func _release_shoot_charge() -> void:
	if not _shoot_charging:
		return
	_shoot_charging = false
	_queued_shoot = true
	_queued_shoot_power = lerpf(0.95, 1.95, _shoot_charge)
	_shoot_charge = 0.0
	if shot_power_bar != null:
		shot_power_bar.visible = false
		shot_power_bar.value = 0.0

func _setup_styles() -> void:
	# Circular floating joystick base
	if joystick_base != null:
		var base_style: StyleBoxFlat = StyleBoxFlat.new()
		base_style.bg_color = Color(1.0, 1.0, 1.0, 0.14)
		base_style.border_color = Color(1.0, 1.0, 1.0, 0.38)
		base_style.set_border_width_all(3)
		base_style.set_corner_radius_all(110)
		joystick_base.add_theme_stylebox_override("panel", base_style)

	# Circular joystick knob (normal vs auto-sprint gold/orange)
	_knob_style_normal = StyleBoxFlat.new()
	_knob_style_normal.bg_color = Color(1.0, 1.0, 1.0, 0.72)
	_knob_style_normal.set_corner_radius_all(42)

	_knob_style_sprint = StyleBoxFlat.new()
	_knob_style_sprint.bg_color = Color(1.0, 0.72, 0.15, 0.94)
	_knob_style_sprint.border_color = Color(1.0, 0.92, 0.55, 1.0)
	_knob_style_sprint.set_border_width_all(3)
	_knob_style_sprint.set_corner_radius_all(42)

	if joystick_knob != null:
		joystick_knob.add_theme_stylebox_override("panel", _knob_style_normal)

	# Ergonomic circular action buttons
	_style_action_button(shoot_btn, Color(0.88, 0.24, 0.22, 0.85), Color(1.0, 0.35, 0.32, 0.95), 65)
	_style_action_button(pass_btn, Color(0.18, 0.56, 0.92, 0.85), Color(0.28, 0.68, 1.0, 0.95), 58)
	_style_action_button(tackle_btn, Color(0.16, 0.70, 0.42, 0.85), Color(0.24, 0.84, 0.52, 0.95), 56)
	_style_action_button(cross_btn, Color(0.85, 0.55, 0.14, 0.85), Color(1.0, 0.68, 0.22, 0.95), 52)

	if shot_power_bar != null:
		_power_bar_fill = StyleBoxFlat.new()
		_power_bar_fill.bg_color = Color(0.2, 0.85, 0.35, 0.95)
		_power_bar_fill.set_corner_radius_all(6)
		shot_power_bar.add_theme_stylebox_override("fill", _power_bar_fill)

func _style_action_button(btn: Button, bg: Color, pressed_bg: Color, radius: int) -> void:
	if btn == null:
		return
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = bg
	normal.border_color = Color(1.0, 1.0, 1.0, 0.45)
	normal.set_border_width_all(3)
	normal.set_corner_radius_all(radius)

	var pressed: StyleBoxFlat = StyleBoxFlat.new()
	pressed.bg_color = pressed_bg
	pressed.border_color = Color(1.0, 1.0, 1.0, 0.85)
	pressed.set_border_width_all(4)
	pressed.set_corner_radius_all(radius)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", normal)
	btn.add_theme_stylebox_override("pressed", pressed)

func reset_input() -> void:
	_reset_joystick()
	_key_shift_held = false
	_shoot_touch_index = -1
	_pass_touch_index = -1
	_tackle_touch_index = -1
	_cross_touch_index = -1
	_through = false
	_chip = false
	_curve = 0.0
	_queued_pass = false
	_queued_tackle = false
	_queued_cross = false
	_queued_shoot = false
	_queued_shoot_power = 1.0
	_cancel_charge()


func _cancel_charge() -> void:
	_shoot_charging = false
	_shoot_charge = 0.0
	if shot_power_bar != null:
		shot_power_bar.visible = false
		shot_power_bar.value = 0.0


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_PAUSED]:
		reset_input()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	# Independent multi-touch finger tracking (left joystick + right action buttons simultaneously)
	if event is InputEventScreenTouch:
		var touch_ev: InputEventScreenTouch = event as InputEventScreenTouch
		var pos: Vector2 = touch_ev.position
		if touch_ev.pressed and not touch_ev.canceled:
			# 1. Check right-side action buttons first (generous 14px touch slop)
			if shoot_btn != null and _shoot_touch_index == -1 and shoot_btn.get_global_rect().grow(14.0).has_point(pos):
				_shoot_touch_index = touch_ev.index
				_shot_origin = pos
				_start_shoot_charge()
				return
			if pass_btn != null and _pass_touch_index == -1 and pass_btn.get_global_rect().grow(14.0).has_point(pos):
				_pass_touch_index = touch_ev.index
				_pass_origin = pos
				_defer_pass = _last_has_ball_ui and not is_instance_valid(restart_receiver) and not NetworkManager.is_online()
				if not _defer_pass:
					_queued_pass = true
				return
			if tackle_btn != null and _tackle_touch_index == -1 and tackle_btn.get_global_rect().grow(14.0).has_point(pos):
				_tackle_touch_index = touch_ev.index
				_queued_tackle = true
				return
			if cross_btn != null and _cross_touch_index == -1 and cross_btn.get_global_rect().grow(14.0).has_point(pos):
				_cross_touch_index = touch_ev.index
				_queued_cross = true
				return
			# 2. Left half of screen -> floating dynamic joystick
			var half_width: float = get_viewport().get_visible_rect().size.x * 0.5
			if _joystick_touch_index == -1 and (joystick_base.get_global_rect().grow(28).has_point(pos) if fixed_stick else pos.x < half_width):
				_joystick_touch_index = touch_ev.index
				if not fixed_stick:
					_joystick_origin = pos
				if joystick_base != null:
					joystick_base.position = _joystick_origin - (joystick_base.size * 0.5)
					joystick_base.visible = true
				_update_joystick(pos)
		else:
			if touch_ev.index == _joystick_touch_index:
				_reset_joystick()
			elif touch_ev.index == _shoot_touch_index:
				_shoot_touch_index = -1
				if touch_ev.canceled:
					_cancel_charge()
				else:
					var swipe := touch_ev.position-_shot_origin
					if not NetworkManager.is_online():
						_chip = swipe.y < -44 and -swipe.y > absf(swipe.x)
						_curve = clampf(swipe.x/90.0,-1,1) if not _chip and absf(swipe.x)>30 else 0.0
					_release_shoot_charge()
			elif touch_ev.index == _pass_touch_index:
				_pass_touch_index = -1
				if _defer_pass and not touch_ev.canceled:
					_queued_pass = true
					_through = touch_ev.position.y < _pass_origin.y-40
				_defer_pass = false
			elif touch_ev.index == _tackle_touch_index:
				_tackle_touch_index = -1
			elif touch_ev.index == _cross_touch_index:
				_cross_touch_index = -1
	elif event is InputEventScreenDrag:
		var drag_ev: InputEventScreenDrag = event as InputEventScreenDrag
		if drag_ev.index == _joystick_touch_index:
			_update_joystick(drag_ev.position)

func _unhandled_input(event: InputEvent) -> void:
	# Keyboard actions (PC fallback)
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.keycode == KEY_SHIFT:
			_key_shift_held = key_ev.pressed
		if key_ev.keycode == KEY_K:
			if key_ev.pressed and not key_ev.echo:
				_start_shoot_charge()
			elif not key_ev.pressed:
				_release_shoot_charge()
		if key_ev.pressed and not key_ev.echo:
			match key_ev.keycode:
				KEY_I:
					_queued_pass = true
					_through = true
				KEY_J, KEY_SPACE:
					_queued_pass = true
				KEY_E:
					_queued_tackle = true
				KEY_L:
					_queued_cross = true
				KEY_C:
					camera_cycle_requested.emit()

func _update_joystick(touch_pos: Vector2) -> void:
	if joystick_base == null or joystick_knob == null:
		return
	var offset: Vector2 = touch_pos - _joystick_origin
	if offset.length() > _joystick_max_radius:
		offset = offset.normalized() * _joystick_max_radius
	joystick_knob.position = (joystick_base.size * 0.5) - (joystick_knob.size * 0.5) + offset
	_touch_move_dir = (offset / _joystick_max_radius) * _joystick_sensitivity
	if _touch_move_dir.length() > 1.0:
		_touch_move_dir = _touch_move_dir.normalized()

	var is_sprinting_now: bool = _touch_move_dir.length_squared() > (0.49 if _auto_sprint else 0.5625)
	if is_sprinting_now != _auto_sprint:
		_auto_sprint = is_sprinting_now
		joystick_knob.add_theme_stylebox_override("panel", _knob_style_sprint if _auto_sprint else _knob_style_normal)

func _reset_joystick() -> void:
	_joystick_touch_index = -1
	_touch_move_dir = Vector2.ZERO
	_auto_sprint = false
	if joystick_base != null:
		joystick_base.visible = fixed_stick
	if joystick_base != null and joystick_knob != null:
		joystick_knob.position = (joystick_base.size * 0.5) - (joystick_knob.size * 0.5)
		joystick_knob.add_theme_stylebox_override("panel", _knob_style_normal)

func _get_keyboard_move() -> Vector2:
	var x: float = 0.0
	var y: float = 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		y += 1.0
	var v: Vector2 = Vector2(x, y)
	if v.length_squared() > 1.0:
		v = v.normalized()
	return v

func build_player_command(camera_rig: CameraRig) -> PlayerCommand:
	if _cmd == null:
		_cmd = PlayerCommand.new()

	var raw_input: Vector2 = _touch_move_dir
	if raw_input.length_squared() < 0.01:
		raw_input = _get_keyboard_move()

	var world_xz: Vector2 = raw_input
	if camera_rig != null:
		world_xz = camera_rig.project_input_to_world_xz(raw_input)

	_cmd.move_dir = world_xz
	_cmd.sprint = _auto_sprint or _key_shift_held or Input.is_key_pressed(KEY_SHIFT)
	_cmd.kick_pass = _queued_pass
	_cmd.kick_shoot = _queued_shoot
	_cmd.shoot_power = _queued_shoot_power
	_cmd.tackle = _queued_tackle
	_cmd.call_pass = false
	_cmd.kick_cross = _queued_cross
	_cmd.skill_dash = false
	_cmd.through_pass = _through and _queued_pass
	_cmd.chip_shot = _queued_shoot and (_chip or Input.is_key_pressed(KEY_Q))
	_cmd.curve_input = _curve
	if _queued_shoot and not _cmd.chip_shot:
		if Input.is_key_pressed(KEY_Z):
			_cmd.curve_input = -1.0
		elif Input.is_key_pressed(KEY_X):
			_cmd.curve_input = 1.0

	if world_xz.length_squared() > 0.01:
		_last_aim_dir = Vector3(world_xz.x, 0.0, world_xz.y).normalized()
	_cmd.aim_dir = _last_aim_dir

	_through = false
	_chip = false
	_curve = 0.0
	_queued_pass = false
	_queued_shoot = false
	_queued_shoot_power = 1.0
	_queued_tackle = false
	_queued_cross = false

	return _cmd
