extends Control

const TARGET_SCENE: String = "res://levels/MainMatch.tscn"
const TIPS: Array[String] = [
	"TIP: Hold SHOOT to charge a 36 m/s Power Shot rocket!",
	"TIP: Drag the joystick left/right while shooting to curve the ball!",
	"TIP: Tap PASS when off the ball to call for a pass from AI teammates!",
	"TIP: Press SKILL (E) while dribbling to dash past defenders!",
	"TIP: Switch TACTIC (ATK / BAL / DEF) mid-match to control your team!"
]

@onready var title_label: Label = $CenterVBox/TitleLabel
@onready var subtitle_label: Label = $CenterVBox/SubtitleLabel
@onready var progress_bar: ProgressBar = $CenterVBox/ProgressBar
@onready var tip_label: Label = $CenterVBox/TipLabel

var _elapsed: float = 0.0
var _switched: bool = false
const LOAD_DELAY: float = 0.25

func _ready() -> void:
	if ResourceLoader.exists("res://assets/fonts/Sora-VF.subset.woff2"):
		var f: Font = load("res://assets/fonts/Sora-VF.subset.woff2")
		if title_label != null:
			title_label.add_theme_font_override("font", f)
		if subtitle_label != null:
			subtitle_label.add_theme_font_override("font", f)

	if subtitle_label != null and GameManager != null:
		if GameManager.get("is_practice_mode") == true:
			subtitle_label.text = "LOADING FREE PRACTICE..."
		elif GameManager.get("is_boss_duel") == true:
			subtitle_label.text = "LOADING 1v1 BOSS DUEL..."
		else:
			var ts: int = int(GameManager.get("team_size"))
			if ts != 5 and ts != 7 and ts != 11:
				ts = 5
			var st: String = GameManager.get_stadium_name() if GameManager.has_method("get_stadium_name") else "STREET CAGE"
			subtitle_label.text = "LOADING %dv%d  —  %s..." % [ts, ts, st]

	if tip_label != null:
		tip_label.text = TIPS[randi() % TIPS.size()]

	if progress_bar != null:
		var fill_sb: StyleBoxFlat = StyleBoxFlat.new()
		fill_sb.bg_color = Color(0.22, 0.94, 0.62, 1.0)
		fill_sb.set_corner_radius_all(8)
		progress_bar.add_theme_stylebox_override("fill", fill_sb)
		progress_bar.value = 15.0

func _process(delta: float) -> void:
	if _switched:
		return
	_elapsed += delta
	var pct: float = clampf(15.0 + (_elapsed / LOAD_DELAY) * 85.0, 15.0, 100.0)
	if progress_bar != null:
		progress_bar.value = pct
	if _elapsed >= LOAD_DELAY:
		_switched = true
		get_tree().change_scene_to_file(TARGET_SCENE)
