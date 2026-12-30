extends Node
## Procedural retro-tactile SFX synthesizer for Emerald Lanes.
## Generates lightweight 16-bit PCM AudioStreamWAV clips once at startup so the
## project needs zero external audio files and stays completely silent/no-op
## under --headless CI runs.

const SAMPLE_RATE := 22050
const POOL_SIZE := 8

var enabled := true
var _streams: Dictionary = {}
var _players: Array = []
var _cursor := 0
var _last_t: Dictionary = {}


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		enabled = false
		return
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_build_clips()


func play(id: String, vol_db: float = -8.0, pitch: float = 1.0, min_gap: float = 0.045) -> void:
	if not enabled or _players.is_empty() or not _streams.has(id):
		return
	var now: float = float(Time.get_ticks_msec()) * 0.001
	if now - float(_last_t.get(id, -9.0)) < min_gap:
		return
	_last_t[id] = now
	var p: AudioStreamPlayer = _players[_cursor]
	_cursor = (_cursor + 1) % _players.size()
	p.stream = _streams[id]
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()


func _build_clips() -> void:
	_streams["hit_melee"] = _make_sweep(0.085, 220.0, 68.0, 0.55, 0.42)
	_streams["hit_ranged"] = _make_sweep(0.075, 680.0, 240.0, 0.42, 0.20)
	_streams["skill"] = _make_sweep(0.16, 260.0, 620.0, 0.48, 0.14)
	_streams["ult"] = _make_chord([110.0, 220.0, 330.0, 440.0], 0.38, 0.55, 0.18)
	_streams["kill"] = _make_arp([440.0, 554.37, 659.25], 0.08, 0.52)
	_streams["multi_kill"] = _make_arp([523.25, 659.25, 783.99, 1046.5], 0.075, 0.58)
	_streams["tower_hit"] = _make_sweep(0.11, 145.0, 52.0, 0.55, 0.38)
	_streams["tower_fall"] = _make_sweep(0.45, 130.0, 34.0, 0.65, 0.55)
	_streams["buy"] = _make_arp([880.0, 1318.5], 0.065, 0.48)
	_streams["level_up"] = _make_arp([392.0, 493.88, 587.33, 783.99], 0.07, 0.50)
	_streams["boss_slain"] = _make_chord([196.0, 293.66, 392.0, 587.33], 0.52, 0.60, 0.12)
	_streams["victory"] = _make_arp([392.0, 493.88, 587.33, 783.99], 0.12, 0.55)
	_streams["defeat"] = _make_arp([349.23, 311.13, 261.63, 196.0], 0.14, 0.52)


static func _pack_wav(samples: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = samples
	return wav


static func _make_sweep(dur: float, f0: float, f1: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(dur * float(SAMPLE_RATE)))
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var phase: float = 0.0
	var seed_v: int = 1234567
	for i in range(n):
		var t: float = float(i) / float(n)
		var env: float = (1.0 - t) * (1.0 - t)
		if i < 64:
			env *= float(i) / 64.0
		var freq: float = lerpf(f0, f1, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var tone: float = sin(phase) * 0.75 + sin(phase * 2.0) * 0.25
		seed_v = int((seed_v * 1103515245 + 12345) & 0x7fffffff)
		var nz: float = (float(seed_v % 2000) / 1000.0) - 1.0
		var s: float = clampf((tone * (1.0 - noise_mix) + nz * noise_mix) * amp * env, -1.0, 1.0)
		buf.encode_s16(i * 2, int(s * 32760.0))
	return _pack_wav(buf)


static func _make_arp(notes: Array, step_dur: float, amp: float) -> AudioStreamWAV:
	var step_n: int = maxi(1, int(step_dur * float(SAMPLE_RATE)))
	var tail_n: int = int(0.14 * float(SAMPLE_RATE))
	var total: int = step_n * notes.size() + tail_n
	var buf := PackedByteArray()
	buf.resize(total * 2)
	for i in range(total):
		var val: float = 0.0
		for k in range(notes.size()):
			var start: int = k * step_n
			if i < start:
				continue
			var age: int = i - start
			var dur_k: int = step_n + tail_n
			if age >= dur_k:
				continue
			var t: float = float(age) / float(dur_k)
			var env: float = (1.0 - t) * (1.0 - t)
			if age < 48:
				env *= float(age) / 48.0
			var f: float = float(notes[k])
			var ph: float = TAU * f * float(age) / float(SAMPLE_RATE)
			val += (sin(ph) * 0.75 + sin(ph * 2.0) * 0.25) * env * 0.65
		var s: float = clampf(val * amp, -1.0, 1.0)
		buf.encode_s16(i * 2, int(s * 32760.0))
	return _pack_wav(buf)


static func _make_chord(freqs: Array, dur: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var n: int = maxi(1, int(dur * float(SAMPLE_RATE)))
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var seed_v: int = 9876543
	var inv_c: float = 1.0 / maxf(1.0, float(freqs.size()))
	for i in range(n):
		var t: float = float(i) / float(n)
		var env: float = pow(1.0 - t, 1.6)
		if i < 96:
			env *= float(i) / 96.0
		var sum: float = 0.0
		for f in freqs:
			var ph: float = TAU * float(f) * float(i) / float(SAMPLE_RATE)
			sum += sin(ph) * 0.8 + sin(ph * 2.0) * 0.2
		sum *= inv_c
		seed_v = int((seed_v * 1103515245 + 12345) & 0x7fffffff)
		var nz: float = (float(seed_v % 2000) / 1000.0) - 1.0
		var s: float = clampf((sum * (1.0 - noise_mix) + nz * noise_mix) * amp * env, -1.0, 1.0)
		buf.encode_s16(i * 2, int(s * 32760.0))
	return _pack_wav(buf)
