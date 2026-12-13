extends Node
## Procedural 100% code-generated audio engine (WAV synthesis in memory, zero external files).
## Provides squishy slime Foley, crystalline chimes, mushroom boings, water splashes,
## and a subtle subterranean cavern ambience drone.

const MIX_RATE := 22050

var _sounds := {}
var _players: Array[AudioStreamPlayer] = []
var _ambience: AudioStreamPlayer
var _next_idx := 0
var _muted := false


func _ready() -> void:
	# Pool of 12 SFX players so overlapping jumps, chimes, and splashes never cut each other off.
	for i in 12:
		var p := AudioStreamPlayer.new()
		# The spring's call also plays over paused story pages.
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		p.bus = "Master"
		add_child(p)
		_players.append(p)

	_generate_all_sounds()
	_start_ambience()


func toggle_mute() -> void:
	_muted = not _muted
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_mute(bus, _muted)


func play(sound_name: String, volume_db := 0.0, pitch := 1.0) -> void:
	if not _sounds.has(sound_name):
		return
	var p := _players[_next_idx]
	_next_idx = (_next_idx + 1) % _players.size()
	p.stream = _sounds[sound_name]
	p.volume_db = volume_db
	p.pitch_scale = clampf(pitch, 0.4, 2.4)
	p.play()


func play_orb_chime(combo_index: int) -> void:
	# Pentatonic scale (C5, D5, E5, G5, A5, C6, D6, E6) for magical ascending chime.
	const RATIOS := [1.0, 1.122, 1.26, 1.498, 1.682, 2.0, 2.245, 2.52]
	var pitch: float = RATIOS[combo_index % RATIOS.size()]
	play("orb", -4.0, pitch)


func _start_ambience() -> void:
	_ambience = AudioStreamPlayer.new()
	_ambience.stream = _make_ambience_wav(4.0)
	_ambience.volume_db = -18.0
	add_child(_ambience)
	_ambience.play()


func _generate_all_sounds() -> void:
	_sounds["well_bell"] = _synth(2.3, func(t: float, dur: float) -> float:
		var a := TAU * 294.0 * t
		var hum := sin(a*0.5) * 0.16 + sin(a)*0.37 + sin(a*1.006)*0.12
		var rim := sin(a*2.71)*0.22 + sin(a*4.14)*0.14 + sin(a*6.24)*0.07
		return (hum*exp(-t*1.65) + rim*exp(-t*5.2))*minf(t*200,1.0)*minf((dur-t)*7,1.0)
	)
	# 1. Squishy slime jump (upward sine chirp + soft bubble pop).
	_sounds["jump"] = _synth(0.16, func(t: float, dur: float) -> float:
		var u := t / dur
		var freq := lerpf(210.0, 560.0, ease(u, 0.5))
		var env := sin(u * PI) * exp(-u * 2.5)
		return (sin(TAU * freq * t) * 0.75 + sin(TAU * freq * 1.98 * t) * 0.25) * env * 0.55
	)

	# 2. Double jump air-roll (higher, bubbly double-chirp).
	_sounds["air_jump"] = _synth(0.19, func(t: float, dur: float) -> float:
		var u := t / dur
		var freq := lerpf(320.0, 820.0, ease(u, 0.45)) + sin(u * 28.0) * 45.0
		var env := pow(1.0 - u, 1.6) * minf(u * 22.0, 1.0)
		return (sin(TAU * freq * t) * 0.7 + sin(TAU * freq * 2.0 * t) * 0.3) * env * 0.5
	)

	# 3. Wet jelly landing splat (low thud + filtered squishy noise).
	_sounds["land"] = _synth(0.15, func(t: float, dur: float) -> float:
		var u := t / dur
		var freq := lerpf(165.0, 58.0, ease(u, 0.4))
		var env := exp(-u * 6.5)
		var thud := sin(TAU * freq * t) * 0.75
		var squish := sin(TAU * (340.0 + sin(t * 90.0) * 120.0) * t) * 0.25 * exp(-u * 10.0)
		return (thud + squish) * env * 0.65
	)

	# 4. Hydro dash whoosh (breathy sweep + bright water shimmer).
	_sounds["dash"] = _synth(0.22, func(t: float, dur: float) -> float:
		var u := t / dur
		var env := sin(minf(u * 4.5, 1.0) * PI * 0.5) * exp(-u * 4.2)
		var sweep := sin(TAU * lerpf(480.0, 140.0, u) * t) * 0.35
		var noise := (randf() * 2.0 - 1.0) * 0.45
		return (sweep + noise) * env * 0.55
	)

	# 5. Wall jump pop.
	_sounds["wall_jump"] = _synth(0.14, func(t: float, dur: float) -> float:
		var u := t / dur
		var freq := lerpf(260.0, 640.0, ease(u, 0.4))
		var env := exp(-u * 5.0) * minf(u * 30.0, 1.0)
		return sin(TAU * freq * t) * env * 0.55
	)

	# 6. Ceiling head bump (rubbery bonk).
	_sounds["bump"] = _synth(0.18, func(t: float, dur: float) -> float:
		var u := t / dur
		var freq := 130.0 + sin(u * 35.0) * 35.0 * (1.0 - u)
		var env := exp(-u * 5.8)
		return (sin(TAU * freq * t) * 0.8 + sin(TAU * freq * 2.4 * t) * 0.2) * env * 0.65
	)

	# 7. Subtle footstep squish.
	_sounds["step"] = _synth(0.06, func(t: float, dur: float) -> float:
		var u := t / dur
		var freq := lerpf(240.0, 120.0, u)
		var env := exp(-u * 8.0) * minf(u * 25.0, 1.0)
		return sin(TAU * freq * t) * env * 0.22
	)

	# 8. Water splash.
	_sounds["splash"] = _synth(0.45, func(t: float, dur: float) -> float:
		var u := t / dur
		var env := exp(-u * 3.8) * minf(u * 18.0, 1.0)
		var n := (randf() * 2.0 - 1.0) * 0.55
		var bubble := sin(TAU * lerpf(220.0, 680.0, fmod(u * 4.0, 1.0)) * t) * 0.35 * exp(-u * 2.0)
		return (n + bubble) * env * 0.6
	)

	# 9. Collectible crystal orb chime (bell-like FM shimmer).
	_sounds["orb"] = _synth(0.55, func(t: float, dur: float) -> float:
		var u := t / dur
		var f := 523.25  # C5 base
		var env := exp(-u * 4.5) * minf(u * 60.0, 1.0)
		var s1 := sin(TAU * f * t)
		var s2 := sin(TAU * f * 2.0 * t) * 0.45 * exp(-u * 2.5)
		var s3 := sin(TAU * f * 3.01 * t) * 0.2 * exp(-u * 4.0)
		return (s1 + s2 + s3) * env * 0.45
	)

	# 10. Bounce mushroom springy boing.
	_sounds["bounce"] = _synth(0.32, func(t: float, dur: float) -> float:
		var u := t / dur
		var wob := sin(t * 58.0) * 65.0 * (1.0 - u)
		var freq := lerpf(150.0, 520.0, ease(u, 0.35)) + wob
		var env := exp(-u * 3.6) * minf(u * 35.0, 1.0)
		return (sin(TAU * freq * t) * 0.8 + sin(TAU * freq * 1.5 * t) * 0.2) * env * 0.62
	)

	# 11. Checkpoint lantern warm resonant bell.
	_sounds["checkpoint"] = _synth(0.85, func(t: float, dur: float) -> float:
		var u := t / dur
		var env := exp(-u * 3.2) * minf(u * 45.0, 1.0)
		var c := sin(TAU * 392.0 * t) * 0.5 + sin(TAU * 587.33 * t) * 0.35 + sin(TAU * 783.99 * t) * 0.2
		return c * env * 0.48
	)

	# 12. Goal sanctuary ethereal chord.
	_sounds["goal"] = _synth(1.8, func(t: float, dur: float) -> float:
		var u := t / dur
		var env := sin(minf(u * 3.5, 1.0) * PI * 0.5) * exp(-u * 1.8)
		var c := (
			sin(TAU * 261.63 * t) * 0.32 +
			sin(TAU * 329.63 * t) * 0.28 +
			sin(TAU * 392.00 * t) * 0.26 +
			sin(TAU * 523.25 * t) * 0.24 +
			sin(TAU * 659.25 * t) * 0.18
		)
		return c * env * 0.52
	)

	# 13. Dash-refresh crystal sparkle.
	_sounds["crystal_refresh"] = _synth(0.32, func(t: float, dur: float) -> float:
		var u := t / dur
		var env := exp(-u * 5.2) * minf(u * 50.0, 1.0)
		var c := sin(TAU * 659.25 * t) * 0.45 + sin(TAU * 987.77 * t) * 0.35 + sin(TAU * 1318.5 * t) * 0.25
		return c * env * 0.5
	)

	# 14. Crumble platform warning crack.
	_sounds["crumble_warn"] = _synth(0.14, func(t: float, dur: float) -> float:
		var u := t / dur
		var env := exp(-u * 9.0)
		var n := (randf() * 2.0 - 1.0) * 0.4 + sin(TAU * lerpf(900.0, 420.0, u) * t) * 0.5
		return n * env * 0.45
	)

	# 15. Crumble platform crystal shatter.
	_sounds["crumble_break"] = _synth(0.38, func(t: float, dur: float) -> float:
		var u := t / dur
		var env := exp(-u * 4.8)
		var n := (randf() * 2.0 - 1.0) * 0.5
		var ting := sin(TAU * 1180.0 * t) * 0.25 * exp(-u * 7.0) + sin(TAU * 760.0 * t) * 0.25 * exp(-u * 5.0)
		return (n + ting) * env * 0.55
	)

	# 16. Hazard hit squishy pop.
	_sounds["hurt"] = _synth(0.28, func(t: float, dur: float) -> float:
		var u := t / dur
		var freq := lerpf(240.0, 55.0, ease(u, 0.35))
		var env := exp(-u * 5.0)
		var n := (randf() * 2.0 - 1.0) * 0.35 * exp(-u * 8.0)
		return (sin(TAU * freq * t) * 0.75 + n) * env * 0.68
	)

	# 17. Gel whip slash whoosh.
	_sounds["slash"] = _synth(0.13, func(t: float, dur: float) -> float:
		var u := t / dur
		var env := sin(minf(u * 4.0, 1.0) * PI * 0.5) * exp(-u * 6.5)
		var sweep := sin(TAU * lerpf(620.0, 190.0, u) * t) * 0.4
		var air := (randf() * 2.0 - 1.0) * 0.45
		return (sweep + air) * env * 0.55
	)

	# 18. Crisp enemy/pogo strike impact.
	_sounds["hit"] = _synth(0.14, func(t: float, dur: float) -> float:
		var u := t / dur
		var env := exp(-u * 8.5)
		var ping := sin(TAU * lerpf(520.0, 220.0, u) * t) * 0.65
		var snap := (randf() * 2.0 - 1.0) * 0.45 * exp(-u * 14.0)
		return (ping + snap) * env * 0.65
	)

	# 19. Essence Focus heal chime.
	_sounds["heal"] = _synth(0.65, func(t: float, dur: float) -> float:
		var u := t / dur
		var env := sin(minf(u * 4.0, 1.0) * PI * 0.5) * exp(-u * 3.0)
		var c := sin(TAU * 440.0 * t) * 0.4 + sin(TAU * 659.25 * t) * 0.35 + sin(TAU * 880.0 * t) * 0.25
		return c * env * 0.5
	)

	# 20. Slingshot rubbery stretch tension.
	_sounds["sling_stretch"] = _synth(0.14, func(t: float, dur: float) -> float:
		var u := t / dur
		var freq := lerpf(150.0, 290.0, u)
		var env := sin(u * PI) * 0.38
		return (sin(TAU * freq * t) * 0.7 + sin(TAU * freq * 1.5 * t) * 0.3) * env
	)

	# 21. Slingshot elastic twang-bloop release.
	_sounds["sling_release"] = _synth(0.24, func(t: float, dur: float) -> float:
		var u := t / dur
		var twang := sin(t * 72.0) * 55.0 * exp(-u * 4.0)
		var freq := lerpf(190.0, 620.0, ease(u, 0.38)) + twang
		var env := exp(-u * 4.2) * minf(u * 36.0, 1.0)
		return (sin(TAU * freq * t) * 0.78 + sin(TAU * freq * 2.02 * t) * 0.22) * env * 0.62
	)

	# 22. Delicate subterranean cavern water-drop plink.
	_sounds["drip"] = _synth(0.09, func(t: float, dur: float) -> float:
		var u := t / dur
		var freq := lerpf(960.0, 1740.0, ease(u, 0.35))
		var env := exp(-u * 7.5) * minf(u * 45.0, 1.0)
		return sin(TAU * freq * t) * env * 0.42
	)


func _synth(duration: float, fn: Callable) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / float(MIX_RATE)
		var sample := clampf(fn.call(t, duration), -1.0, 1.0)
		var s16 := int(sample * 32767.0)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


func _make_ambience_wav(duration: float) -> AudioStreamWAV:
	# Seamless loopable subterranean cavern drone (integer cycles over `duration`).
	var count := int(duration * MIX_RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var lp := 0.0
	for i in count:
		var t := float(i) / float(MIX_RATE)
		var w := TAU * t / duration
		var drone := sin(w * 220.0) * 0.18 + sin(w * 330.0) * 0.10 + sin(w * 110.0) * 0.22
		var slow_mod := 0.72 + 0.28 * sin(w * 1.0)
		var raw := (randf() * 2.0 - 1.0) * 0.25
		lp = lerpf(lp, raw, 0.035)
		var sample := clampf((drone * slow_mod + lp * 0.9) * 0.45, -1.0, 1.0)
		var s16 := int(sample * 32767.0)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	wav.data = data
	return wav
