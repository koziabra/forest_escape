extends Node
# Весь звук синтезируется: ветер, шорох снега, скрежет кантов, удары, сигналы.

const RATE := 22050
var wind: AudioStreamPlayer
var glide: AudioStreamPlayer
var carve: AudioStreamPlayer
var fx := {}


func _wav(data: PackedFloat32Array, looped: bool) -> AudioStreamWAV:
	var b := PackedByteArray()
	b.resize(data.size() * 2)
	for i in data.size():
		b.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = b
	if looped:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = data.size()
	return w


func _noise(sec: float, lo: float, hi: float, gain: float, flutter := 0.0) -> AudioStreamWAV:
	# Шум в полосе lo..hi (0..1 — коэффициенты однополюсных фильтров), стык сглажен
	var n := int(sec * RATE)
	var ov := RATE / 4
	var raw := PackedFloat32Array()
	raw.resize(n + ov)
	var a := 0.0
	var b := 0.0
	var a2 := 0.0
	for i in n + ov:
		a += (randf_range(-1, 1) - a) * hi
		a2 += (a - a2) * hi
		b += (a2 - b) * lo
		var f := 1.0
		if flutter > 0.0:
			f = 1.0 - flutter + flutter * absf(sin(i * 0.0041) * sin(i * 0.00173 + 1.0))
		raw[i] = (a2 - b) * gain * f
	var out := raw.slice(0, n)
	for i in ov:
		var t := float(i) / ov
		out[i] = raw[i] * sqrt(t) + raw[n + i] * sqrt(1.0 - t)
	return _wav(out, true)


func _hit(sec: float, fr: float, noise: float, decay: float, gain: float) -> AudioStreamWAV:
	var d := PackedFloat32Array()
	d.resize(int(sec * RATE))
	var lp := 0.0
	var ph := 0.0
	for i in d.size():
		var t := float(i) / RATE
		lp += (randf_range(-1, 1) - lp) * 0.25
		ph += TAU * fr * (1.0 + 0.8 * exp(-t * 30.0)) / RATE
		d[i] = (sin(ph) * (1.0 - noise) + lp * noise * 2.0) * exp(-t * decay) * gain
	return _wav(d, false)


func _tone(freqs: Array, step: float, gain: float) -> AudioStreamWAV:
	var d := PackedFloat32Array()
	d.resize(int((step * freqs.size() + 0.35) * RATE))
	for k in freqs.size():
		var st := int(k * step * RATE)
		for i in range(st, d.size()):
			var t := float(i - st) / RATE
			d[i] += (sin(TAU * freqs[k] * t) + 0.35 * sin(TAU * freqs[k] * 2.0 * t)) * exp(-t * 9.0) * gain * minf(t * 400.0, 1.0)
	return _wav(d, false)


func _player(s: AudioStream, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	add_child(p)
	return p


func build() -> void:
	wind = _player(_noise(4.0, 0.012, 0.10, 3.2, 0.25), -60)
	glide = _player(_noise(2.5, 0.10, 0.45, 0.9, 0.35), -60)
	carve = _player(_noise(2.0, 0.22, 0.80, 0.8, 0.5), -60)
	for p in [wind, glide, carve]:
		p.play()
	fx["land"] = _player(_hit(0.45, 58.0, 0.6, 11.0, 0.9), -4)
	fx["crash"] = _player(_hit(0.9, 42.0, 0.85, 5.0, 1.0), 0)
	fx["gate"] = _player(_tone([880.0, 1318.5], 0.07, 0.25), -10)
	fx["miss"] = _player(_tone([220.0, 185.0], 0.12, 0.3), -8)
	fx["beep"] = _player(_tone([660.0], 0.1, 0.35), -8)
	fx["go"] = _player(_tone([1320.0], 0.1, 0.4), -6)
	fx["win"] = _player(_tone([523.25, 659.25, 784.0, 1046.5], 0.13, 0.25), -6)


func play(k: String, vol := 1.0) -> void:
	var p: AudioStreamPlayer = fx[k]
	p.volume_db = linear_to_db(clampf(vol, 0.02, 1.2)) - 5.0
	p.play()


func update(sk: Node3D, dt: float, on: bool) -> void:
	var v: float = sk.speed() if on else 0.0
	var k := 1.0 - exp(-dt * 9.0)
	var w := pow(clampf(v / 32.0, 0.0, 1.1), 1.5) * 0.9 + 0.045
	var ground: bool = on and not sk.airborne and not sk.crashed
	var g := clampf(v / 22.0, 0.0, 1.0) * 0.30 if ground else 0.0
	var c := clampf(sk.spray / 70.0, 0.0, 1.0) * 0.75 if ground and v > 1.0 else 0.0
	_vol(wind, w, k)
	_vol(glide, g, k)
	_vol(carve, c, k * 1.0)
	wind.pitch_scale = 0.75 + clampf(v / 40.0, 0.0, 1.0) * 0.75
	glide.pitch_scale = 0.7 + clampf(v / 30.0, 0.0, 1.0) * 0.6
	carve.pitch_scale = 0.75 + clampf(v / 35.0, 0.0, 1.0) * 0.4 + (0.35 if sk.snow_kind == "Лёд" else 0.0)


func _vol(p: AudioStreamPlayer, target: float, k: float) -> void:
	p.volume_db = linear_to_db(maxf(lerpf(db_to_linear(p.volume_db), target, k), 0.0005))
