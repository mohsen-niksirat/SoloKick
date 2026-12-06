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


func _ready() -> void:
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SFXPlayer_%d" % i
		add_child(p)
		_players.append(p)


func set_sfx_enabled(enabled: bool) -> void:
	sfx_enabled = enabled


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


func play_kick(power: float = 1.0) -> void:
	if _wav_kick == null:
		_wav_kick = _gen_kick()
	var clamped_p: float = clampf(power, 0.4, 1.6)
	var vol: float = lerpf(-8.0, 0.0, clampf((clamped_p - 0.4) / 1.2, 0.0, 1.0))
	var pitch: float = lerpf(1.12, 0.88, clampf((clamped_p - 0.4) / 1.2, 0.0, 1.0))
	_play_stream(_wav_kick, vol, pitch)


func play_whistle(long_whistle: bool = false) -> void:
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
	if _wav_tackle == null:
		_wav_tackle = _gen_tackle()
	_play_stream(_wav_tackle, -7.0, randf_range(0.95, 1.08))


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
