class_name Fx
extends RefCounted
## Мелкие эффекты: клубы дыма, искры, осколки, синтез звуков.

static var _puff: QuadMesh
static var _fade: Gradient


static func puff_mesh() -> QuadMesh:
	if _puff == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		var m := StandardMaterial3D.new()
		m.albedo_texture = t
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true   # иначе невылетевшие частицы видны чёрным диском
		m.vertex_color_use_as_albedo = true
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_puff = QuadMesh.new()
		_puff.material = m
	return _puff


static func fade() -> Gradient:
	if _fade == null:
		_fade = Gradient.new()
		_fade.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
		_fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	return _fade


static func grow() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, 0.35))
	c.add_point(Vector2(1, 1))
	return c


static func burst(parent: Node3D, pos: Vector3, vel: Vector3, color: Color, count: int, size: float, glow: bool) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = count
	p.lifetime = 0.9 if not glow else 0.45
	p.local_coords = false
	p.direction = vel.normalized() + Vector3.UP * 0.6 if vel.length() > 0.5 else Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.0 + vel.length() * 0.5
	p.gravity = Vector3(0, -9.8, 0)
	var m := BoxMesh.new()
	m.size = Vector3(size, size * 0.25, size) if not glow else Vector3(size * 0.4, size * 0.4, size * 3.0)
	var mt := StandardMaterial3D.new()
	mt.albedo_color = color
	if glow:
		mt.emission_enabled = true
		mt.emission = color
		mt.emission_energy_multiplier = 4.0
		p.particle_flag_align_y = false
	m.material = mt
	p.mesh = m
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)


static func wav(sec: float, loop: bool, f: Callable) -> AudioStreamWAV:
	const RATE := 22050
	var n := int(sec * RATE)
	var d := PackedByteArray()
	d.resize(n * 2)
	for i in n:
		d.encode_s16(i * 2, int(clampf(f.call(float(i) / RATE), -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = d
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = n
	return w


## Мотор: период 0,08 с содержит 4 «вспышки» цилиндров (50 Гц при pitch 1).
static func engine_sound() -> AudioStreamWAV:
	return wav(0.32, true, func(t: float) -> float:
		var v := 0.0
		for h: Array in [[12.5, 0.10], [25.0, 0.22], [50.0, 0.42], [75.0, 0.12], [100.0, 0.25], [150.0, 0.13], [200.0, 0.10], [300.0, 0.05]]:
			v += sin(TAU * h[0] * t + h[0] * 0.37) * h[1]
		return tanh(v * 1.6) * 0.55)


static func noise_loop(sec: float, k: float, tone: float) -> AudioStreamWAV:
	var st := [0.0]
	var fade_n := 0.05
	return wav(sec, true, func(t: float) -> float:
		st[0] = lerpf(st[0], randf_range(-1, 1), k)
		var env := minf(1.0, minf(t, sec - t) / fade_n)
		return (st[0] * 0.7 + (sin(TAU * tone * t + st[0] * 2.0) * 0.35 if tone > 0.0 else 0.0)) * (0.35 + 0.65 * env))


static func crash_sound(heavy: bool) -> AudioStreamWAV:
	var st := [0.0, 0.0]
	return wav(0.9 if heavy else 0.35, false, func(t: float) -> float:
		st[0] = lerpf(st[0], randf_range(-1, 1), 0.10 if heavy else 0.35)
		var v: float = st[0] * exp(-t * (5.0 if heavy else 12.0)) * 2.6
		v += sin(TAU * (62.0 if heavy else 170.0) * t) * exp(-t * 14.0) * 0.8
		for f: float in [410.0, 633.0, 987.0, 1490.0]:
			v += sin(TAU * f * t) * exp(-t * (9.0 + f * 0.01)) * 0.09
		if randf() < 0.006 * exp(-t * 3.0):
			st[1] = randf_range(-1, 1)
		st[1] *= 0.93
		return v + st[1] * 0.6)


static func glass_sound() -> AudioStreamWAV:
	return wav(0.7, false, func(t: float) -> float:
		var v := randf_range(-1, 1) * exp(-t * 26.0) * 0.6
		for i in 9:
			var t0 := i * 0.045
			if t > t0:
				v += sin(TAU * (2300.0 + (i * 977) % 3400) * (t - t0)) * exp(-(t - t0) * 32.0) * 0.16
		return v)
