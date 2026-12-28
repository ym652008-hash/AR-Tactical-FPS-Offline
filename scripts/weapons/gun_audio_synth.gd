extends Node
## Every sound in the game is synthesised at runtime: no audio files ship with
## the project. Weapon reports are pre-rendered into AudioStreamWAV samples and
## fired through one 32-channel AudioStreamPolyphonic voice pool so 1200 RPM
## bursts never cut each other off.

const MIX_RATE := 22050
const POLYPHONY := 32

var _shot_player: AudioStreamPlayer
var _poly: AudioStreamPlaybackPolyphonic
var _samples: Dictionary = {}

var _music_player: AudioStreamPlayer
var _music_playback: AudioStreamGeneratorPlayback = null
var _music_phase: float = 0.0
var _music_step: int = 0
var _music_time: float = 0.0
var _music_enabled: bool = false


func _ready() -> void:
	_shot_player = AudioStreamPlayer.new()
	_shot_player.name = "ShotVoices"
	var poly_stream := AudioStreamPolyphonic.new()
	poly_stream.polyphony = POLYPHONY
	_shot_player.stream = poly_stream
	add_child(_shot_player)
	_shot_player.play()
	_poly = _shot_player.get_stream_playback() as AudioStreamPlaybackPolyphonic

	_build_samples()


# ------------------------------------------------------------- synthesis --
func _build_samples() -> void:
	_samples["SMG"] = _make_shot(0.09, 1400.0, 0.55, 0.09, 0.0)
	_samples["AR"] = _make_shot(0.16, 900.0, 0.85, 0.16, 2.4)
	_samples["SNIPER"] = _make_shot(0.45, 420.0, 1.0, 0.45, 1.6)
	_samples["PISTOL"] = _make_shot(0.11, 1150.0, 0.6, 0.11, 1.1)
	_samples["SMG_SUPPRESSED"] = _make_shot(0.09, 520.0, 0.35, 0.09, 0.0)
	_samples["AR_SUPPRESSED"] = _make_shot(0.16, 480.0, 0.45, 0.16, 0.0)
	_samples["SNIPER_SUPPRESSED"] = _make_shot(0.30, 300.0, 0.5, 0.30, 0.0)
	_samples["PISTOL_SUPPRESSED"] = _make_shot(0.11, 460.0, 0.3, 0.11, 0.0)
	_samples["BOLT_CYCLE"] = _make_bolt_cycle()
	_samples["MAG_OUT"] = _make_click(0.18, 720.0, 0.5)
	_samples["MAG_IN"] = _make_click(0.12, 1250.0, 0.7)
	_samples["BOLT_PULL"] = _make_bolt_cycle()
	_samples["SLIDE"] = _make_click(0.10, 1800.0, 0.55)
	_samples["DRY_FIRE"] = _make_click(0.05, 2400.0, 0.35)
	_samples["EXPLOSION"] = _make_explosion()
	_samples["FLASH_RING"] = _make_ring()
	_samples["HEARTBEAT"] = _make_heartbeat()


func _make_shot(duration: float, body_hz: float, gain: float, decay: float, ring_hz: float) -> AudioStreamWAV:
	var count := int(MIX_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var prev_noise := 0.0
	for i in count:
		var t := float(i) / MIX_RATE
		var env := exp(-t / (decay * 0.35))
		var noise := randf_range(-1.0, 1.0)
		# A touch of high-pass gives the crack its edge.
		var hp := noise - prev_noise * 0.72
		prev_noise = noise
		var body := sin(TAU * body_hz * t * (1.0 - t * 1.6)) * exp(-t / (decay * 0.22))
		var ring := 0.0
		if ring_hz > 0.0:
			ring = sin(TAU * ring_hz * t) * exp(-t / (decay * 0.18)) * 0.25
		var v := (hp * 0.55 + body * 0.9 + ring) * env * gain
		samples[i] = clampf(v, -1.0, 1.0)
	return _to_wav(samples)


func _make_click(duration: float, hz: float, gain: float) -> AudioStreamWAV:
	var count := int(MIX_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / MIX_RATE
		var env := exp(-t / (duration * 0.18))
		var noise := randf_range(-1.0, 1.0) * 0.5
		var tone := sin(TAU * hz * t) * 0.6 + sin(TAU * hz * 2.1 * t) * 0.25
		samples[i] = clampf((tone + noise) * env * gain, -1.0, 1.0)
	return _to_wav(samples)


func _make_bolt_cycle() -> AudioStreamWAV:
	var duration := 0.34
	var count := int(MIX_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / MIX_RATE
		var v := 0.0
		# Metal slide backwards, then the bolt locking forward.
		if t < 0.16:
			var e := exp(-t / 0.05)
			v += sin(TAU * 640.0 * t) * 0.35 * e
			v += randf_range(-0.35, 0.35) * e * 0.5
		if t > 0.17 and t < 0.32:
			var t2 := t - 0.17
			var e2 := exp(-t2 / 0.045)
			v += sin(TAU * 980.0 * t2) * 0.45 * e2
			v += randf_range(-0.45, 0.45) * e2 * 0.6
		samples[i] = clampf(v, -1.0, 1.0)
	return _to_wav(samples)


func _make_explosion() -> AudioStreamWAV:
	var duration := 0.9
	var count := int(MIX_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var prev := 0.0
	for i in count:
		var t := float(i) / MIX_RATE
		var env := exp(-t / 0.28)
		var noise := randf_range(-1.0, 1.0)
		var low := noise - prev
		prev = noise
		var sub := sin(TAU * 48.0 * t) * exp(-t / 0.35)
		samples[i] = clampf((low * 0.35 + noise * 0.35 + sub * 0.9) * env, -1.0, 1.0)
	return _to_wav(samples)


func _make_ring() -> AudioStreamWAV:
	var duration := 2.4
	var count := int(MIX_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / MIX_RATE
		var env := exp(-t / 1.1)
		var tone := sin(TAU * 4000.0 * t) * 0.35 + sin(TAU * 4030.0 * t) * 0.2
		samples[i] = clampf(tone * env, -1.0, 1.0)
	return _to_wav(samples)


func _make_heartbeat() -> AudioStreamWAV:
	var duration := 0.8
	var count := int(MIX_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / MIX_RATE
		var v := 0.0
		if t < 0.14:
			v += sin(TAU * 62.0 * t) * exp(-t / 0.05) * 0.9
		if t > 0.24 and t < 0.42:
			var t2 := t - 0.24
			v += sin(TAU * 55.0 * t2) * exp(-t2 / 0.06) * 0.6
		samples[i] = clampf(v, -1.0, 1.0)
	return _to_wav(samples)


func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = bytes
	return wav


# ------------------------------------------------------------------- play --
func _play(key: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if _poly == null or not _samples.has(key):
		return
	_poly.play_stream(_samples[key], 0.0, volume_db, pitch)


func play_shot(category: String, suppressed: bool) -> void:
	var key := category
	if not _samples.has(key):
		key = "AR"
	if suppressed:
		key = key + "_SUPPRESSED"
		if not _samples.has(key):
			key = "AR_SUPPRESSED"
	var volume := -4.0
	match category:
		"SNIPER":
			volume = -1.0
		"PISTOL":
			volume = -6.0
		"SMG":
			volume = -7.0
	_play(key, volume, randf_range(0.95, 1.05))
	if category == "SNIPER":
		await get_tree().create_timer(0.8).timeout
		_play("BOLT_CYCLE", -8.0, randf_range(0.97, 1.03))


func play_dry_fire() -> void:
	_play("DRY_FIRE", -8.0, randf_range(0.98, 1.04))


func play_reload_stage(style: String, stage: String) -> void:
	match stage:
		"mag_out":
			_play("MAG_OUT", -6.0, randf_range(0.95, 1.05))
		"mag_in":
			_play("MAG_IN", -4.0, randf_range(0.97, 1.03))
		"bolt":
			if style == "PISTOL":
				_play("SLIDE", -5.0, randf_range(0.98, 1.02))
			else:
				_play("BOLT_PULL", -5.0, randf_range(0.95, 1.05))
		"top_mag_out":
			_play("MAG_OUT", -7.0, 1.12)
		"top_mag_in":
			_play("MAG_IN", -5.0, 1.1)
		"pistol_out":
			_play("MAG_OUT", -8.0, 1.18)
		"pistol_in":
			_play("MAG_IN", -5.0, 1.15)
		"slide":
			_play("SLIDE", -5.0, randf_range(0.98, 1.02))
		"bolt_heavy":
			_play("BOLT_PULL", -3.0, 0.85)


func play_explosion() -> void:
	_play("EXPLOSION", 0.0, randf_range(0.95, 1.05))


func play_flash_ring() -> void:
	_play("FLASH_RING", -3.0, 1.0)


func play_heartbeat() -> void:
	_play("HEARTBEAT", -6.0, randf_range(0.98, 1.02))


# ------------------------------------------------------------------ music --
func start_lobby_music() -> void:
	if _music_player != null:
		return
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "LobbyMusic"
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.2
	_music_player.stream = gen
	_music_player.volume_db = -14.0
	add_child(_music_player)
	_music_player.play()
	_music_playback = _music_player.get_stream_playback() as AudioStreamGeneratorPlayback
	_music_enabled = true
	_music_phase = 0.0
	_music_step = 0
	_music_time = 0.0


func stop_lobby_music() -> void:
	_music_enabled = false
	if _music_player != null:
		_music_player.stop()
		_music_player.queue_free()
		_music_player = null
		_music_playback = null


func is_music_playing() -> bool:
	return _music_player != null and _music_player.playing


func _process(delta: float) -> void:
	if not _music_enabled or _music_playback == null:
		return
	var frames := _music_playback.get_frames_available()
	if frames <= 0:
		return
	# A slow tactical pulse: a four-step bass figure with a soft kick.
	var notes := [55.0, 55.0, 73.42, 65.41]
	var step_len := 0.42
	for i in frames:
		_music_time += 1.0 / MIX_RATE
		var step := int(_music_time / step_len) % notes.size()
		if step != _music_step:
			_music_step = step
		var freq: float = notes[step]
		_music_phase += TAU * freq / MIX_RATE
		if _music_phase > TAU:
			_music_phase -= TAU
		var beat_t: float = fmod(_music_time, step_len)
		var kick := sin(TAU * 48.0 * _music_time) * exp(-beat_t / 0.06) * 0.35
		var tone := sin(_music_phase) * 0.12 + sin(_music_phase * 2.0) * 0.04
		var hiss := randf_range(-1.0, 1.0) * exp(-beat_t / 0.02) * 0.05
		var v := clampf(tone + kick + hiss, -1.0, 1.0)
		_music_playback.push_frame(Vector2(v, v))
