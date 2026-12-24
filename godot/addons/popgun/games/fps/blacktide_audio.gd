extends Node
class_name BlacktideAudio

## Sea-shanty soundtrack manager + procedural 18th-century pirate SFX.

signal track_changed(title: String)

const MUSIC_DIR := "res://addons/popgun/games/fps/audio/music/"
const MENU_TRACK := {
	"title": "Never Take Our Souls",
	"path": MUSIC_DIR + "never_take_our_souls_menu.mp3",
}
const BATTLE_TRACKS := [
	{"title": "Batten Down the Hatches", "path": MUSIC_DIR + "batten_down_the_hatches.mp3"},
	{"title": "The Captain's Watch", "path": MUSIC_DIR + "the_captains_watch.mp3"},
	{"title": "The Captain's Lullaby", "path": MUSIC_DIR + "the_captains_lullaby.mp3"},
	{"title": "The Captain's Watch (Reprise)", "path": MUSIC_DIR + "the_captains_watch_reprise.mp3"},
]

const SFX_DIR := "res://addons/popgun/games/fps/audio/sfx/"
const SAMPLE_RATE := 44100
const MUSIC_DB := -8.0
const OCEAN_DB := -18.0
const SFX_POOL_SIZE := 10
const SFX_3D_POOL_SIZE := 8
const STEP_3D_POOL_SIZE := 8

var _music_player: AudioStreamPlayer
var _ocean_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_3d_pool: Array[AudioStreamPlayer3D] = []
var _step_3d_pool: Array[AudioStreamPlayer3D] = []
var _sfx_cursor := 0
var _sfx_3d_cursor := 0
var _step_3d_cursor := 0
var _sfx_cache: Dictionary = {}
var _step_parity_1p := 0
var _step_idx_3d := 0

var _in_menu := true
var _battle_idx := 0
var _muted := false
var _current_title := ""


func _ready() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.volume_db = MUSIC_DB
	_music_player.finished.connect(_on_music_finished)
	add_child(_music_player)

	_ocean_player = AudioStreamPlayer.new()
	_ocean_player.volume_db = OCEAN_DB
	add_child(_ocean_player)

	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.volume_db = -3.0
		add_child(p)
		_sfx_pool.append(p)

	for i in range(SFX_3D_POOL_SIZE):
		var p3 := AudioStreamPlayer3D.new()
		p3.max_distance = 55.0
		p3.unit_size = 14.0
		p3.max_db = 3.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		_sfx_3d_pool.append(p3)

	for i in range(STEP_3D_POOL_SIZE):
		var ps := AudioStreamPlayer3D.new()
		ps.max_distance = 22.0
		ps.unit_size = 7.5
		ps.max_db = 3.0
		ps.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(ps)
		_step_3d_pool.append(ps)

	_build_sfx_cache()
	if AudioServer.bus_count > 0:
		AudioServer.set_bus_mute(0, false)
	_start_ocean_ambience()
	set_menu_mode(true)


func set_menu_mode(in_menu: bool) -> void:
	if _in_menu == in_menu and (_music_player.playing or _music_player.stream_paused):
		return
	_in_menu = in_menu
	if _in_menu:
		_play_track(MENU_TRACK["path"], MENU_TRACK["title"], true)
	else:
		var t: Dictionary = BATTLE_TRACKS[_battle_idx % BATTLE_TRACKS.size()]
		_play_track(t["path"], t["title"], false)


func next_battle_track() -> void:
	_battle_idx = (_battle_idx + 1) % BATTLE_TRACKS.size()
	if not _in_menu:
		var t: Dictionary = BATTLE_TRACKS[_battle_idx]
		_play_track(t["path"], t["title"], false)


func set_muted(muted: bool) -> void:
	_muted = muted
	if _music_player != null:
		_music_player.volume_db = -80.0 if _muted else MUSIC_DB
		_music_player.stream_paused = _muted


func toggle_mute() -> bool:
	set_muted(not _muted)
	return _muted


func is_muted() -> bool:
	return _muted


func is_music_playing() -> bool:
	return _music_player != null and _music_player.playing and not _music_player.stream_paused and not _muted


func get_current_track_title() -> String:
	return _current_title


func _cutlass_combo_pitch(combo_step: int) -> float:
	match posmod(combo_step, 3):
		1:
			# Rising backhand riposte: brisk, brighter steel whip.
			return randf_range(1.07, 1.14)
		2:
			# Centerline boarding lunge thrust: sharp, piercing high-speed whistle.
			return randf_range(1.17, 1.24)
		_:
			# Heavy forehand diagonal cleave: deep, weighty blade whoosh.
			return randf_range(0.90, 0.96)


func play_weapon_fire(weapon: int, is_local: bool = true, combo_step: int = 0) -> void:
	var key := "flintlock"
	var pitch := randf_range(0.94, 1.07)
	var vol := -2.0 if is_local else -12.0
	if weapon == 1:
		key = "cutlass"
		pitch = _cutlass_combo_pitch(combo_step)
		if posmod(combo_step, 3) == 2 and is_local:
			vol = -1.0
	elif weapon == 2:
		key = "blunderbuss"
	_play_sfx(key, vol, pitch)


func play_weapon_fire_3d(weapon: int, pos: Vector3, combo_step: int = 0) -> void:
	if weapon == 1:
		_play_sfx_3d("cutlass", pos, -3.0, _cutlass_combo_pitch(combo_step))
	elif weapon == 2:
		_play_sfx_3d("blunderbuss", pos, 0.0, randf_range(0.90, 1.00))
	else:
		_play_sfx_3d("flintlock", pos, -1.5, randf_range(0.95, 1.05))


func play_hit(is_headshot: bool) -> void:
	_play_sfx("headshot" if is_headshot else "hit", -2.5, randf_range(0.97, 1.04))


func play_kill() -> void:
	_play_sfx("bell", -3.5, randf_range(0.98, 1.02))


func play_bell_3d(world_pos: Vector3) -> void:
	_play_sfx_3d("ship_bell_hit", world_pos, 2.5, randf_range(0.985, 1.025))


func play_glass_shatter_3d(world_pos: Vector3) -> void:
	_play_sfx_3d("glass_shatter", world_pos, -1.0, randf_range(0.94, 1.08))


func _footstep_mix(sprint: bool, crouched: bool, spatial_3d: bool) -> Vector2:
	var boost := 2.0 if spatial_3d else 0.0
	if crouched:
		return Vector2(-15.5 + boost, randf_range(0.89, 0.95))
	if sprint:
		return Vector2(-7.0 + boost, randf_range(1.01, 1.07))
	return Vector2(-9.5 + boost, randf_range(0.96, 1.03))


func play_footstep(sprint: bool = false, crouched: bool = false) -> void:
	var foot := _step_parity_1p % 2
	_step_parity_1p += 1
	var variant := foot + (randi() % 2) * 2
	var key := "step%d" % (variant + 1)
	var mix := _footstep_mix(sprint, crouched, false)
	_play_sfx(key, mix.x, mix.y)


func play_land() -> void:
	_play_sfx("land", -6.5, randf_range(0.96, 1.03))


func play_footstep_3d(pos: Vector3, listener_pos: Vector3, sprint: bool = false, crouched: bool = false) -> void:
	if pos.distance_squared_to(listener_pos) > 22.0 * 22.0:
		return
	_step_idx_3d = (_step_idx_3d + 1 + (randi() % 2)) % 4
	var key := "step%d" % (_step_idx_3d + 1)
	var mix := _footstep_mix(sprint, crouched, true)
	_play_step_3d(key, pos, mix.x, mix.y)


func play_land_3d(pos: Vector3, listener_pos: Vector3) -> void:
	if pos.distance_squared_to(listener_pos) > 24.0 * 24.0:
		return
	_play_step_3d("land", pos, -4.0, randf_range(0.96, 1.03))


func _on_music_finished() -> void:
	if _in_menu:
		_play_track(MENU_TRACK["path"], MENU_TRACK["title"], true)
	else:
		next_battle_track()


func _play_track(path: String, title: String, loop_track: bool) -> void:
	var stream: AudioStream = null
	if FileAccess.file_exists(path):
		var mp3 := AudioStreamMP3.new()
		mp3.data = FileAccess.get_file_as_bytes(path)
		mp3.loop = loop_track
		stream = mp3
	elif ResourceLoader.exists(path):
		stream = ResourceLoader.load(path)
		if stream is AudioStreamMP3:
			(stream as AudioStreamMP3).loop = loop_track
	if stream == null:
		return
	_music_player.stream = stream
	_music_player.volume_db = -80.0 if _muted else MUSIC_DB
	_music_player.play()
	_music_player.stream_paused = _muted
	_current_title = title
	track_changed.emit(title)


func _play_sfx(key: String, vol_db: float, pitch: float) -> void:
	if not _sfx_cache.has(key) or _sfx_pool.is_empty():
		return
	var p := _sfx_pool[_sfx_cursor % _sfx_pool.size()]
	_sfx_cursor += 1
	p.stream = _sfx_cache[key]
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()


func _play_sfx_3d(key: String, world_pos: Vector3, vol_db: float, pitch: float) -> void:
	if not _sfx_cache.has(key) or _sfx_3d_pool.is_empty():
		return
	var p := _sfx_3d_pool[_sfx_3d_cursor % _sfx_3d_pool.size()]
	_sfx_3d_cursor += 1
	p.global_position = world_pos
	p.stream = _sfx_cache[key]
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()


func _play_step_3d(key: String, world_pos: Vector3, vol_db: float, pitch: float) -> void:
	if not _sfx_cache.has(key) or _step_3d_pool.is_empty():
		return
	var p := _step_3d_pool[_step_3d_cursor % _step_3d_pool.size()]
	_step_3d_cursor += 1
	p.global_position = world_pos
	p.stream = _sfx_cache[key]
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()


func _start_ocean_ambience() -> void:
	var stream := _load_wav_file(SFX_DIR + "ocean.wav")
	if stream == null:
		stream = _make_ocean_loop(5.0)
	else:
		stream = stream.duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	var frames := int(round(stream.get_length() * float(stream.mix_rate)))
	if frames <= 0:
		frames = maxi(1, stream.data.size() / (4 if stream.stereo else 2))
	stream.loop_end = frames
	_ocean_player.stream = stream
	_ocean_player.play()


func _build_sfx_cache() -> void:
	var files := {
		"flintlock": "flintlock.wav",
		"blunderbuss": "blunderbuss.wav",
		"cutlass": "cutlass.wav",
		"hit": "hit.wav",
		"headshot": "headshot.wav",
		"bell": "kill_bell.wav",
		"step1": "step_wood_1.wav",
		"step2": "step_wood_2.wav",
		"step3": "step_wood_3.wav",
		"step4": "step_wood_4.wav",
		"land": "land_wood.wav",
	}
	for key: String in files.keys():
		var wav := _load_wav_file(SFX_DIR + str(files[key]))
		if wav != null:
			_sfx_cache[key] = wav
	# Procedural fallback only if an sfx wav file is missing.
	if not _sfx_cache.has("flintlock"):
		_sfx_cache["flintlock"] = _make_black_powder(0.52, 92.0, 9.5, 0.95, 0.016)
	if not _sfx_cache.has("blunderbuss"):
		_sfx_cache["blunderbuss"] = _make_black_powder(0.85, 48.0, 4.8, 1.0, 0.022)
	if not _sfx_cache.has("cutlass"):
		_sfx_cache["cutlass"] = _make_cutlass_slash(0.28)
	if not _sfx_cache.has("hit"):
		_sfx_cache["hit"] = _make_hit_thud(0.11, false)
	if not _sfx_cache.has("headshot"):
		_sfx_cache["headshot"] = _make_hit_thud(0.18, true)
	if not _sfx_cache.has("bell"):
		_sfx_cache["bell"] = _make_ship_bell(1.05)
	_sfx_cache["ship_bell_hit"] = _make_resonant_ship_bell(2.35)
	_sfx_cache["glass_shatter"] = _make_glass_shatter(0.46)
	if not _sfx_cache.has("step1"):
		_sfx_cache["step1"] = _make_deck_step(0.165, 1.000, 801)
	if not _sfx_cache.has("step2"):
		_sfx_cache["step2"] = _make_deck_step(0.170, 0.978, 802)
	if not _sfx_cache.has("step3"):
		_sfx_cache["step3"] = _make_deck_step(0.162, 1.018, 803)
	if not _sfx_cache.has("step4"):
		_sfx_cache["step4"] = _make_deck_step(0.172, 0.986, 804)
	if not _sfx_cache.has("land"):
		_sfx_cache["land"] = _make_deck_land(0.24)


func _load_wav_file(path: String) -> AudioStreamWAV:
	if ResourceLoader.exists(path):
		var res := ResourceLoader.load(path)
		if res is AudioStreamWAV:
			return res as AudioStreamWAV
	if not FileAccess.file_exists(path):
		return null
	var raw := FileAccess.get_file_as_bytes(path)
	if raw.size() < 44:
		return null
	var channels := raw.decode_u16(22)
	var rate := raw.decode_u32(24)
	var offset := 12
	while offset + 8 <= raw.size():
		var chunk_id := raw.slice(offset, offset + 4).get_string_from_ascii()
		var chunk_size := raw.decode_u32(offset + 4)
		offset += 8
		if chunk_id == "data":
			var end_idx := mini(offset + chunk_size, raw.size())
			var wav := AudioStreamWAV.new()
			wav.format = AudioStreamWAV.FORMAT_16_BITS
			wav.mix_rate = rate
			wav.stereo = (channels >= 2)
			wav.data = raw.slice(offset, end_idx)
			return wav
		offset += chunk_size + (chunk_size & 1)
	return null


func _make_black_powder(dur: float, sub_hz: float, decay: float, gain: float, click_delay: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(sub_hz * 137.0)
	var lp1 := 0.0
	var lp2 := 0.0
	var echo_samples := int(0.095 * float(SAMPLE_RATE))
	var ring_buf := PackedFloat32Array()
	ring_buf.resize(count)

	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var s := 0.0
		# 1. Metallic flint-strikes-frizzen click before ignition
		if t < click_delay:
			var ct := t / click_delay
			s += (sin(TAU * 3400.0 * t) * 0.45 + rng.randf_range(-0.35, 0.35)) * exp(-ct * 6.0) * 0.5
		else:
			var bt := t - click_delay
			var noise := rng.randf_range(-1.0, 1.0)
			lp1 = lerpf(lp1, noise, 0.22)
			lp2 = lerpf(lp2, lp1, 0.09)
			# Sharp supersonic muzzle crack
			var crack := (noise - lp1) * exp(-bt * (decay * 2.4)) * 0.95
			# Heavy chest-thumping sub-bass punch
			var sub := sin(TAU * sub_hz * bt * exp(-bt * 3.8)) * exp(-bt * (decay * 1.15)) * 0.95
			# Mid-low rolling black-powder roar
			var roar := lp2 * exp(-bt * (decay * 0.65)) * 1.35
			# Subtle deck slap-back echo
			var echo := 0.0
			if i >= echo_samples:
				echo = ring_buf[i - echo_samples] * 0.26
			s = crack + sub + roar + echo
		# Soft tape saturation for punch without harsh digital clipping
		s = tanh(s * 1.45 * gain)
		ring_buf[i] = s
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _wrap_wav(data)


func _make_cutlass_slash(dur: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1718
	var lp := 0.0
	var hp := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var frac := clampf(t / dur, 0.0, 1.0)
		var env := pow(sin(PI * frac), 1.4)
		var noise := rng.randf_range(-1.0, 1.0)
		var cutoff := lerpf(0.06, 0.36, env)
		lp = lerpf(lp, noise, cutoff)
		hp = lerpf(hp, lp, 0.04)
		var whoosh := (lp - hp) * env * 1.45
		var steel := (
			sin(TAU * (2150.0 - 700.0 * frac) * t) * 0.24
			+ sin(TAU * (3480.0 - 900.0 * frac) * t) * 0.14
		) * exp(-t * 14.0)
		var sample := tanh((whoosh + steel) * 1.2)
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	return _wrap_wav(data)


func _make_hit_thud(dur: float, is_headshot: bool) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 404 if is_headshot else 202
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var thud := sin(TAU * lerpf(210.0, 75.0, t / dur) * t) * exp(-t * 32.0) * 0.75
		var snap := rng.randf_range(-1.0, 1.0) * exp(-t * 65.0) * 0.45
		var ring := 0.0
		if is_headshot:
			ring = (sin(TAU * 1480.0 * t) * 0.45 + sin(TAU * 2210.0 * t) * 0.25) * exp(-t * 18.0)
		var sample := tanh((thud + snap + ring) * 1.3)
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	return _wrap_wav(data)


func _make_ship_bell(dur: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var s := (
			sin(TAU * 622.0 * t) * exp(-t * 2.6) * 0.42
			+ sin(TAU * 1244.0 * t) * exp(-t * 3.8) * 0.28
			+ sin(TAU * 1878.0 * t) * exp(-t * 5.5) * 0.20
			+ sin(TAU * 2640.0 * t) * exp(-t * 8.5) * 0.14
		)
		var sample := tanh(s * 1.15)
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	return _wrap_wav(data)


func _make_resonant_ship_bell(dur: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xBE11C1A9
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var impact_click := (
			rng.randf_range(-1.0, 1.0) * 0.55
			+ sin(TAU * 3120.0 * t) * 0.45
		) * exp(-t * 145.0)
		var hum := sin(TAU * 587.33 * t) * 0.28 * exp(-t * 1.15)
		var prime := (sin(TAU * 1174.66 * t) * 0.42 + sin(TAU * 1178.4 * t) * 0.22) * exp(-t * 1.65)
		var tierce := sin(TAU * 1396.91 * t) * 0.26 * exp(-t * 2.10)
		var quint := sin(TAU * 1760.0 * t) * 0.18 * exp(-t * 2.85)
		var nominal := (sin(TAU * 2349.32 * t) * 0.22 + sin(TAU * 2355.1 * t) * 0.12) * exp(-t * 3.40)
		var shimmer := sin(TAU * 3520.0 * t) * 0.10 * exp(-t * 5.20)
		var rebound := 0.0
		if t >= 0.28:
			var tr := t - 0.28
			rebound = (
				sin(TAU * 1174.66 * tr) * 0.20
				+ sin(TAU * 1396.91 * tr) * 0.12
				+ sin(TAU * 2349.32 * tr) * 0.08
			) * exp(-tr * 2.60)
		var sample := tanh((impact_click + hum + prime + tierce + quint + nominal + shimmer + rebound) * 0.85)
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	return _wrap_wav(data)


func _make_glass_shatter(dur: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x61A55B17
	var shard_times := [0.0, 0.022, 0.051, 0.088, 0.135, 0.192, 0.265, 0.330]
	var shard_freqs := [4280.0, 5620.0, 3490.0, 6180.0, 4890.0, 3920.0, 5340.0, 4510.0]
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var crack := rng.randf_range(-1.0, 1.0) * exp(-t * 58.0) * 0.75
		var tinkles := 0.0
		for k in range(shard_times.size()):
			var dt := t - float(shard_times[k])
			if dt >= 0.0:
				var f := float(shard_freqs[k])
				tinkles += (
					sin(TAU * f * dt) * 0.22
					+ sin(TAU * (f * 1.47) * dt) * 0.13
				) * exp(-dt * 26.0)
		var sample := tanh((crack + tinkles) * 0.92)
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	return _wrap_wav(data)


static func _boot_env(t: float, rise_s: float, decay_s: float) -> float:
	if t <= 0.0:
		return 0.0
	var attack := 0.5 * (1.0 - cos(PI * (t / rise_s))) if t < rise_s else 1.0
	return attack * exp(-maxf(0.0, t - rise_s * 0.65) / decay_s)


func _encode_clean_foley(samples: PackedFloat32Array, target_peak: float) -> AudioStreamWAV:
	var count := samples.size()
	var data := PackedByteArray()
	data.resize(count * 2)
	if count == 0:
		return _wrap_wav(data)
	var hp_a := 0.9946
	var hp_y := 0.0
	var hp_prev := 0.0
	var mean := 0.0
	for i in range(count):
		hp_y = hp_a * (hp_y + samples[i] - hp_prev)
		hp_prev = samples[i]
		samples[i] = hp_y
		mean += hp_y
	mean /= float(count)
	var fade_n := mini(count, maxi(1, int(SAMPLE_RATE * 0.006)))
	var peak := 0.00001
	for i in range(count):
		var v := samples[i] - mean
		if i >= count - fade_n:
			var k := float(i - (count - fade_n)) / float(fade_n)
			v *= 0.5 * (1.0 + cos(PI * k))
		samples[i] = v
		peak = maxf(peak, absf(v))
	var gain := target_peak / peak
	for i in range(count):
		data.encode_s16(i * 2, int(clampf(samples[i] * gain, -1.0, 1.0) * 32767.0))
	return _wrap_wav(data)


func _make_deck_step(dur: float, pitch_mul: float = 1.0, seed_val: int = 808) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	# Damped hull-beam & thick-oak biquad states (zero pure sine waves)
	var w_hull := TAU * (76.0 * pitch_mul) / float(SAMPLE_RATE)
	var a_hull := sin(w_hull) / (2.0 * 1.15)
	var c_hull := -2.0 * cos(w_hull)
	var w_oak := TAU * (182.0 * pitch_mul) / float(SAMPLE_RATE)
	var a_oak := sin(w_oak) / (2.0 * 1.25)
	var c_oak := -2.0 * cos(w_oak)
	var hx1 := 0.0
	var hx2 := 0.0
	var hy1 := 0.0
	var hy2 := 0.0
	var ox1 := 0.0
	var ox2 := 0.0
	var oy1 := 0.0
	var oy2 := 0.0
	var lp_leather := 0.0
	var hp_leather := 0.0
	var pink := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		pink = pink * 0.86 + white * 0.38
		var hull := (a_hull * (pink - hx2) - c_hull * hy1 - (1.0 - a_hull) * hy2) / (1.0 + a_hull)
		hx2 = hx1
		hx1 = pink
		hy2 = hy1
		hy1 = hull
		var oak := (a_oak * (pink - ox2) - c_oak * oy1 - (1.0 - a_oak) * oy2) / (1.0 + a_oak)
		ox2 = ox1
		ox1 = pink
		oy2 = oy1
		oy1 = oak
		lp_leather = lerpf(lp_leather, white, 0.34)
		hp_leather = lerpf(hp_leather, lp_leather, 0.11)
		var leather := lp_leather - hp_leather
		var heel := (
			hull * 1.25 * _boot_env(t, 0.0056, 0.023)
			+ oak * 1.05 * _boot_env(t, 0.0045, 0.015)
			+ leather * 0.34 * _boot_env(t, 0.0034, 0.009)
		)
		var sole := (
			(hull * 0.42 + oak * 0.38) * _boot_env(t - 0.041, 0.011, 0.021)
			+ leather * 0.15 * _boot_env(t - 0.041, 0.009, 0.015)
		)
		samples[i] = heel + sole
	return _encode_clean_foley(samples, 0.76)


func _make_deck_land(dur: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var w_hull := TAU * 68.0 / float(SAMPLE_RATE)
	var a_hull := sin(w_hull) / (2.0 * 1.10)
	var c_hull := -2.0 * cos(w_hull)
	var w_oak := TAU * 172.0 / float(SAMPLE_RATE)
	var a_oak := sin(w_oak) / (2.0 * 1.22)
	var c_oak := -2.0 * cos(w_oak)
	var hx1 := 0.0
	var hx2 := 0.0
	var hy1 := 0.0
	var hy2 := 0.0
	var ox1 := 0.0
	var ox2 := 0.0
	var oy1 := 0.0
	var oy2 := 0.0
	var lp_leather := 0.0
	var hp_leather := 0.0
	var pink := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		pink = pink * 0.88 + white * 0.36
		var hull := (a_hull * (pink - hx2) - c_hull * hy1 - (1.0 - a_hull) * hy2) / (1.0 + a_hull)
		hx2 = hx1
		hx1 = pink
		hy2 = hy1
		hy1 = hull
		var oak := (a_oak * (pink - ox2) - c_oak * oy1 - (1.0 - a_oak) * oy2) / (1.0 + a_oak)
		ox2 = ox1
		ox1 = pink
		oy2 = oy1
		oy1 = oak
		lp_leather = lerpf(lp_leather, white, 0.36)
		hp_leather = lerpf(hp_leather, lp_leather, 0.11)
		var leather := lp_leather - hp_leather
		var b1 := (
			hull * 1.40 * _boot_env(t, 0.0055, 0.030)
			+ oak * 1.05 * _boot_env(t, 0.0044, 0.018)
			+ leather * 0.38 * _boot_env(t, 0.0032, 0.010)
		)
		var b2 := (
			hull * 0.95 * _boot_env(t - 0.027, 0.0060, 0.026)
			+ oak * 0.80 * _boot_env(t - 0.027, 0.0048, 0.017)
			+ leather * 0.28 * _boot_env(t - 0.027, 0.0036, 0.010)
		)
		samples[i] = b1 + b2
	return _encode_clean_foley(samples, 0.84)


func _make_ocean_loop(dur: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	var lp1 := 0.0
	var lp2 := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var swell := 0.58 + 0.42 * sin(TAU * t / dur)
		var noise := rng.randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, noise, 0.025)
		lp2 = lerpf(lp2, lp1, 0.015)
		var surf := lp2 * swell * 1.1 + (lp1 - lp2) * swell * 0.25
		data.encode_s16(i * 2, int(clampf(surf, -1.0, 1.0) * 32767.0))
	return _wrap_wav(data)


func _wrap_wav(data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav
