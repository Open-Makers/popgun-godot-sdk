extends Node
## Space combat SFX and dynamic multi-layer ship engine audio backed by CC0 OGG assets.
##
## Assets live under `res://addons/popgun/demo/audio/sfx/` (Kenney Sci-Fi Sounds, CC0).
## Engine audio layers three looping OGG streams modulated by speed, thrust, and boost:
## - Reactor hum (`spaceEngineLow_000.ogg`)
## - Ion turbine (`spaceEngineSmall_000.ogg`)
## - Afterburner roar (`thrusterFire_000.ogg`)

const SFX_DIR := "res://addons/popgun/demo/audio/sfx/"

var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_idx := 0
var _sfx_laser_player: Array[AudioStream] = []
var _sfx_laser_bot: Array[AudioStream] = []
var _sfx_hit: Array[AudioStream] = []
var _sfx_shield_hit: AudioStream
var _sfx_explosion: Array[AudioStream] = []
var _sfx_lock_beep: AudioStreamWAV
var _sfx_lock_acquired: AudioStreamWAV
var _sfx_lock_denied: AudioStreamWAV
var _sfx_missile_launch: AudioStreamWAV

var _hum_player: AudioStreamPlayer
var _turbine_player: AudioStreamPlayer
var _boost_player: AudioStreamPlayer

var _master_vol := 0.7
var _sfx_enabled := true
var _smooth_thrust := 0.0
var _smooth_speed := 0.0
var _smooth_boost := 0.0
var _engine_active := false


func _ready() -> void:
	for i in range(12):
		var p := AudioStreamPlayer.new()
		p.name = "SfxPlayer_%d" % i
		add_child(p)
		_sfx_pool.append(p)

	_sfx_laser_player = _load_variants([
		"laserLarge_000.ogg",
		"laserLarge_001.ogg",
		"laserLarge_002.ogg",
	])
	_sfx_laser_bot = _load_variants([
		"laserSmall_000.ogg",
		"laserSmall_001.ogg",
		"laserSmall_002.ogg",
	])
	_sfx_hit = _load_variants([
		"impactMetal_000.ogg",
		"impactMetal_002.ogg",
	])
	_sfx_shield_hit = _load_ogg("forceField_000.ogg", false)
	_sfx_explosion = _load_variants([
		"explosionCrunch_000.ogg",
		"explosionCrunch_002.ogg",
		"lowFrequency_explosion_000.ogg",
	])

	_hum_player = _make_loop_player("EngineHum", _load_ogg("spaceEngineLow_000.ogg", true))
	_turbine_player = _make_loop_player("EngineTurbine", _load_ogg("spaceEngineSmall_000.ogg", true))
	_boost_player = _make_loop_player("EngineBoost", _load_ogg("thrusterFire_000.ogg", true))

	_sfx_lock_beep = _synth_tone(880.0, 940.0, 0.055, 0.38)
	_sfx_lock_acquired = _synth_dual_tone(1240.0, 1660.0, 0.19, 0.45)
	_sfx_lock_denied = _synth_tone(240.0, 185.0, 0.11, 0.32)
	_sfx_missile_launch = _synth_missile_whoosh(0.28)


func set_mix(master_vol: float, sfx_enabled: bool) -> void:
	_master_vol = clampf(master_vol, 0.0, 1.0)
	_sfx_enabled = sfx_enabled
	if not _sfx_enabled:
		_stop_engine_loops()


func play_laser_player() -> void:
	_play_variant(_sfx_laser_player, 0.65, 0.07)


func play_laser_bot() -> void:
	_play_variant(_sfx_laser_bot, 0.45, 0.09)


func play_shield_hit(vol_scale := 0.80, pitch_jitter := 0.08) -> void:
	if _sfx_shield_hit != null:
		_play_sfx(_sfx_shield_hit, vol_scale * 0.85, pitch_jitter)
	else:
		_play_variant(_sfx_hit, vol_scale * 0.70, pitch_jitter)


func play_hit(vol_scale := 0.85, pitch_jitter := 0.08) -> void:
	_play_variant(_sfx_hit, vol_scale * 0.85, pitch_jitter)


func play_explosion(vol_scale := 1.05, pitch_jitter := 0.06) -> void:
	_play_variant(_sfx_explosion, vol_scale, pitch_jitter)


func play_lock_beep(progress: float) -> void:
	if _sfx_lock_beep == null:
		return
	_play_sfx_pitched(_sfx_lock_beep, 0.55, lerpf(0.92, 1.38, clampf(progress, 0.0, 1.0)), 0.0)


func play_lock_acquired() -> void:
	if _sfx_lock_acquired != null:
		_play_sfx_pitched(_sfx_lock_acquired, 0.72, 1.0, 0.0)


func play_lock_denied() -> void:
	if _sfx_lock_denied != null:
		_play_sfx_pitched(_sfx_lock_denied, 0.52, 1.0, 0.0)


func play_missile_launch() -> void:
	if _sfx_missile_launch != null:
		_play_sfx(_sfx_missile_launch, 0.88, 0.05)


static func _make_wav(samples: PackedByteArray, rate: int) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = samples
	return wav


static func _synth_tone(f0: float, f1: float, dur: float, amp: float) -> AudioStreamWAV:
	var rate := 22050
	var count := maxi(1, int(round(dur * float(rate))))
	var buf := PackedByteArray()
	buf.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var freq := lerpf(f0, f1, t)
		phase += TAU * freq / float(rate)
		var env := minf(1.0, t * 14.0) * minf(1.0, (1.0 - t) * 8.0)
		var sample := int(clampf(sin(phase) * amp * env, -1.0, 1.0) * 32767.0)
		buf.encode_s16(i * 2, sample)
	return _make_wav(buf, rate)


static func _synth_dual_tone(f_a: float, f_b: float, dur: float, amp: float) -> AudioStreamWAV:
	var rate := 22050
	var count := maxi(1, int(round(dur * float(rate))))
	var buf := PackedByteArray()
	buf.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var freq := f_a if t < 0.45 else f_b
		phase += TAU * freq / float(rate)
		var env := minf(1.0, t * 20.0) * minf(1.0, (1.0 - t) * 6.0)
		var sample := int(clampf((sin(phase) * 0.8 + sin(phase * 2.0) * 0.2) * amp * env, -1.0, 1.0) * 32767.0)
		buf.encode_s16(i * 2, sample)
	return _make_wav(buf, rate)


static func _synth_missile_whoosh(dur: float) -> AudioStreamWAV:
	var rate := 22050
	var count := maxi(1, int(round(dur * float(rate))))
	var buf := PackedByteArray()
	buf.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var lp := 0.0
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var noise := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, lerpf(0.32, 0.08, t))
		phase += TAU * lerpf(165.0, 58.0, t) / float(rate)
		var thump := sin(phase) * exp(-t * 9.0) * 0.55
		var env := minf(1.0, t * 24.0) * pow(1.0 - t, 1.25)
		var sample := int(clampf((lp * 0.65 + thump) * env * 0.85, -1.0, 1.0) * 32767.0)
		buf.encode_s16(i * 2, sample)
	return _make_wav(buf, rate)


func play_collision(impact_speed: float) -> void:
	var intensity := clampf(impact_speed / 120.0, 0.6, 1.5)
	var pitch_base := lerpf(1.12, 0.7, clampf(intensity / 1.5, 0.0, 1.0))
	if not _sfx_hit.is_empty():
		var stream: AudioStream = _sfx_hit[randi() % _sfx_hit.size()]
		_play_sfx_pitched(stream, intensity * 1.9, pitch_base, 0.06)
	if _sfx_explosion.size() >= 3:
		# Always layer deep bass crunch so hull impacts cut through engine + music.
		_play_sfx_pitched(_sfx_explosion[2], intensity * 1.45, lerpf(1.05, 0.78, clampf(intensity / 1.5, 0.0, 1.0)), 0.05)


func update_engine(
	delta: float,
	active: bool,
	speed_ratio: float,
	thrust_mag: float,
	boosting: bool,
) -> void:
	var should_play := active and _sfx_enabled and _master_vol > 0.01
	if not should_play:
		if _engine_active:
			_stop_engine_loops()
		_smooth_thrust = 0.0
		_smooth_speed = 0.0
		_smooth_boost = 0.0
		return

	if not _engine_active:
		_engine_active = true
		for p in [_hum_player, _turbine_player, _boost_player]:
			if p != null and p.stream != null and not p.playing:
				p.play()

	var spd := clampf(speed_ratio, 0.0, 1.35)
	var thr := clampf(thrust_mag, 0.0, 1.0)
	var bst := 1.0 if boosting else 0.0
	var rate := minf(1.0, delta * 7.5)
	_smooth_speed = lerpf(_smooth_speed, spd, rate)
	_smooth_thrust = lerpf(_smooth_thrust, thr, rate)
	_smooth_boost = lerpf(_smooth_boost, bst, minf(1.0, delta * 9.0))

	var master := maxf(0.18, _master_vol)
	var drive := clampf(_smooth_thrust * 0.65 + _smooth_speed * 0.35, 0.0, 1.2)

	if _hum_player != null:
		var hum_gain := master * lerpf(0.18, 0.42, clampf(drive + _smooth_boost * 0.35, 0.0, 1.0))
		_hum_player.volume_db = linear_to_db(maxf(0.001, hum_gain))
		_hum_player.pitch_scale = lerpf(0.82, 1.35, clampf(drive * 0.85, 0.0, 1.0)) + _smooth_boost * 0.20

	if _turbine_player != null:
		var turb_gain := master * lerpf(0.03, 0.28, clampf(drive * 0.9 + _smooth_boost * 0.4, 0.0, 1.0))
		_turbine_player.volume_db = linear_to_db(maxf(0.001, turb_gain))
		_turbine_player.pitch_scale = lerpf(0.75, 1.65, clampf(drive * 0.85, 0.0, 1.0)) + _smooth_boost * 0.32

	if _boost_player != null:
		var roar_amt := clampf(_smooth_boost * 0.95 + maxf(0.0, _smooth_thrust - 0.55) * 0.30, 0.0, 1.0)
		var boost_gain := master * roar_amt * 0.45
		_boost_player.volume_db = -60.0 if boost_gain < 0.003 else linear_to_db(boost_gain)
		_boost_player.pitch_scale = lerpf(0.92, 1.26, _smooth_boost)


func _stop_engine_loops() -> void:
	_engine_active = false
	for p in [_hum_player, _turbine_player, _boost_player]:
		if p != null and p.playing:
			p.stop()


func _make_loop_player(node_name: String, stream: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.stream = stream
	p.volume_db = -60.0
	add_child(p)
	return p


func _load_variants(names: Array[String]) -> Array[AudioStream]:
	var out: Array[AudioStream] = []
	for fname in names:
		var s := _load_ogg(fname, false)
		if s != null:
			out.append(s)
	return out


func _load_ogg(filename: String, loop: bool) -> AudioStream:
	var path := SFX_DIR + filename
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		var loaded := ResourceLoader.load(path)
		if loaded is AudioStream:
			stream = (loaded as AudioStream).duplicate()
	if stream == null and FileAccess.file_exists(path):
		var ogg := AudioStreamOggVorbis.load_from_file(path)
		if ogg != null:
			stream = ogg
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = loop
	return stream


func _play_variant(pool: Array[AudioStream], vol_scale: float, pitch_jitter: float) -> void:
	if pool.is_empty():
		return
	var stream: AudioStream = pool[randi() % pool.size()]
	_play_sfx(stream, vol_scale, pitch_jitter)


func _play_sfx(stream: AudioStream, vol_scale := 1.0, pitch_jitter := 0.06) -> void:
	_play_sfx_pitched(stream, vol_scale, 1.0, pitch_jitter)


func _play_sfx_pitched(stream: AudioStream, vol_scale: float, base_pitch: float, pitch_jitter: float) -> void:
	if not _sfx_enabled or stream == null or _sfx_pool.is_empty():
		return
	var eff := maxf(0.15, _master_vol) * vol_scale
	var p := _sfx_pool[_sfx_idx % _sfx_pool.size()]
	_sfx_idx = (_sfx_idx + 1) % _sfx_pool.size()
	p.stream = stream
	var jitter := randf_range(-pitch_jitter, pitch_jitter) if pitch_jitter > 0.0 else 0.0
	p.pitch_scale = maxf(0.25, base_pitch + jitter)
	p.volume_db = linear_to_db(clampf(eff, 0.01, 2.8))
	p.play()
