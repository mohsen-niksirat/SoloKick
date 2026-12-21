extends Node

const SAMPLE_RATE: int = 11025
const POOL_SIZE: int = 8

var _players: Array[AudioStreamPlayer] = []
var _pool_index: int = 0
var sfx_enabled: bool = true

var _wav_kick: AudioStreamWAV
var _wav_whistle_short: AudioStreamWAV
var _wav_whistle_long: AudioStreamWAV
var _wav_goal_cheer: AudioStreamWAV
var _wav_bounce: AudioStreamWAV
var _wav_tackle: AudioStreamWAV


const CLIP_COUNTS := {"post":5,"net":6,"glove":3,"shot":2,"pass":1,"cross":1,
	"slide":2,"short":1,"long":1,"final":1}
var clips := {}
var clip_indices := {}

func _ready() -> void:
	for key in CLIP_COUNTS:
		var bank := []
		for i in CLIP_COUNTS[key]:
			var path := "res://assets/local_training/sounds/%s%d.wav" % [key,i+1]
			if ResourceLoader.exists(path):
				var sample := load(path) as AudioStreamWAV
				if sample:
					bank.append(sample)
		if not bank.is_empty():
			clips[key] = bank
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SFXPlayer_%d" % i
		add_child(p)
		_players.append(p)


func _stop_sounds() -> void:
	for player in _players:
		if is_instance_valid(player):
			player.stop()
			player.stream = null

func _exit_tree() -> void:
	_stop_sounds()
	clips.clear()

func set_sfx_enabled(enabled: bool) -> void:
	sfx_enabled = enabled
	if not enabled:
		_stop_sounds()


func vibrate_haptic(duration_ms: int = 35) -> void:
	if ProfileManager != null and not bool(ProfileManager.settings.get("haptics_enabled", true)):
		return
	Input.vibrate_handheld(maxi(10, duration_ms))


func _play_stream(stream: AudioStreamWAV, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	if not sfx_enabled or stream == null or _players.is_empty():
		return
	var p: AudioStreamPlayer = _players[_pool_index]
	_pool_index = (_pool_index + 1) % _players.size()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch_scale
	p.play()


func _clip(key: String, volume: float, pitch := 1.0) -> bool:
	if not sfx_enabled:
		return true
	if not clips.has(key):
		return false
	var bank: Array = clips[key]
	var index := int(clip_indices.get(key,0))
	clip_indices[key] = (index+1)%bank.size()
	_play_stream(bank[index],volume,pitch)
	return true

func play_kick(power: float = 1.0, kind := "shot") -> void:
	var clamped_p: float = clampf(power, 0.4, 1.6)
	var vol: float = lerpf(-8.0, 0.0, clampf((clamped_p - 0.4) / 1.2, 0.0, 1.0))
	var pitch: float = lerpf(1.12, 0.88, clampf((clamped_p - 0.4) / 1.2, 0.0, 1.0))
	if _clip(kind,vol,pitch):
		return
	if _wav_kick == null:
		_wav_kick = _gen_kick()
	_play_stream(_wav_kick, vol, pitch)


func play_final_whistle() -> void:
	if not _clip("final",-6.0):
		play_whistle(true)

func play_whistle(long_whistle: bool = false) -> void:
	if _clip("long" if long_whistle else "short",-6.0):
		return
	if long_whistle:
		if _wav_whistle_long == null:
			_wav_whistle_long = _gen_whistle(0.45)
		_play_stream(_wav_whistle_long, -5.0, 1.0)
	else:
		if _wav_whistle_short == null:
			_wav_whistle_short = _gen_whistle(0.25)
		_play_stream(_wav_whistle_short, -5.0, 1.0)


func play_goal_cheer() -> void:
	if _wav_goal_cheer == null:
		_wav_goal_cheer = _gen_goal_cheer()
	_play_stream(_wav_goal_cheer, -3.0, 1.0)


func play_bounce() -> void:
	if _wav_bounce == null:
		_wav_bounce = _gen_bounce()
	_play_stream(_wav_bounce, -9.0, randf_range(0.92, 1.08))


func play_tackle() -> void:
	if _clip("slide",-7.0):
		return
	if _wav_tackle == null:
		_wav_tackle = _gen_tackle()
	_play_stream(_wav_tackle, -7.0, randf_range(0.95, 1.08))


# Locally synthesized cues. Keep variations independent of the AI random stream.
var _contact_bank := {}
var _contact_cycle := 0

func play_contact(kind: String, speed: float) -> void:
	if not sfx_enabled or speed<1.0:
		return
	var volume := lerpf(-15.0,-4.0,clampf(speed/26,0,1))
	if _clip(kind,volume):
		return
	if not _contact_bank.has(kind):
		_contact_bank[kind] = _contact_sound(kind)
	_contact_cycle = (_contact_cycle+1)%5
	_play_stream(_contact_bank[kind],volume,0.96+0.02*_contact_cycle)

func _contact_sound(kind: String) -> AudioStreamWAV:
	var local := RandomNumberGenerator.new()
	local.seed = 3001
	var samples := PackedFloat32Array()
	samples.resize(int(SAMPLE_RATE*(0.42 if kind=="post" else 0.24)))
	var low := 0.0
	for i in samples.size():
		var t := float(i)/SAMPLE_RATE
		var noise := local.randf_range(-1,1)
		low = lerpf(low,noise,0.32)
		var v := 0.0
		match kind:
			"post":
				v = 0.42*sin(TAU*553*t)*exp(-13*t)+0.22*sin(TAU*1476*t)*exp(-21*t)+0.25*noise*exp(-130*t)
			"net":
				v = (noise-low)*exp(-16*t)*(0.24+0.27*pow(cos(t*88),6))+low*0.32*exp(-28*t)
			"glove":
				v = 0.46*sin(TAU*(166-210*t)*t)*exp(-32*t)+0.46*low*exp(-36*t)+0.22*noise*exp(-130*t)
		samples[i] = v*minf(1.0,(samples.size()-i)/80.0)
	return _make_wav(samples)

func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v: int = clampi(int(samples[i] * 32767.0), -32768, 32767)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav


func _gen_kick() -> AudioStreamWAV:
	var dur: float = 0.12
	var count: int = int(dur * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 28.0)
		var freq: float = lerpf(155.0, 46.0, minf(1.0, t / 0.06))
		phase += TAU * freq / float(SAMPLE_RATE)
		var thump: float = sin(phase) * env
		var snap: float = (randf() * 2.0 - 1.0) * exp(-t * 95.0) * 0.35
		samples[i] = clampf((thump * 0.85 + snap), -1.0, 1.0)
	return _make_wav(samples)


func _gen_whistle(dur: float) -> AudioStreamWAV:
	var count: int = int(dur * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var attack: float = minf(1.0, t / 0.015)
		var release: float = minf(1.0, (dur - t) / 0.04)
		var env: float = attack * release
		var trill: float = 0.72 + 0.28 * sin(TAU * 34.0 * t)
		var tone: float = 0.65 * sin(TAU * 2760.0 * t) + 0.35 * sin(TAU * 2940.0 * t)
		samples[i] = clampf(tone * env * trill * 0.55, -1.0, 1.0)
	return _make_wav(samples)


func _gen_goal_cheer() -> AudioStreamWAV:
	var dur: float = 0.65
	var count: int = int(dur * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var lp: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var attack: float = minf(1.0, t / 0.12)
		var decay: float = exp(-maxf(0.0, t - 0.35) * 1.8)
		var crowd_env: float = attack * decay
		var n: float = randf() * 2.0 - 1.0
		lp = lp * 0.82 + n * 0.18
		var chime_env: float = exp(-t * 4.2)
		var chime: float = (
			sin(TAU * 523.25 * t) * 0.4 +
			sin(TAU * 659.25 * t) * 0.35 +
			sin(TAU * 783.99 * t) * 0.25
		) * chime_env * 0.35
		samples[i] = clampf(lp * crowd_env * 0.75 + chime, -1.0, 1.0)
	return _make_wav(samples)


func _gen_bounce() -> AudioStreamWAV:
	var dur: float = 0.08
	var count: int = int(dur * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 42.0)
		var freq: float = lerpf(120.0, 62.0, minf(1.0, t / 0.05))
		phase += TAU * freq / float(SAMPLE_RATE)
		samples[i] = clampf(sin(phase) * env * 0.75, -1.0, 1.0)
	return _make_wav(samples)


func _gen_tackle() -> AudioStreamWAV:
	var dur: float = 0.15
	var count: int = int(dur * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var lp: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = sin(PI * clampf(t / dur, 0.0, 1.0)) * exp(-t * 6.0)
		var n: float = randf() * 2.0 - 1.0
		lp = lp * 0.72 + n * 0.28
		samples[i] = clampf(lp * env * 0.85, -1.0, 1.0)
	return _make_wav(samples)
