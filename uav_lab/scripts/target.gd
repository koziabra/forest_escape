extends RigidBody3D
## Любой предмет полигона, на который действует взрыв

var kind := "block"
var title := ""
var hp := 100.0
var armor := 0.0       # мм эквивалента
var dp_kill := 60.0    # кПа, при которых цель разрушается
var area := 1.0        # м², на которую давит волна
var chain := 0.0       # кг, если сама взрывается
var world: Node3D
var burn_at := Vector3.ZERO
var turret: Node3D
var group_id := -1
var down := false

func hit(dp: float, impulse: Vector3, frag: float, pen: float, off: Vector3) -> void:
	if kind == "block":
		if dp > 9.0 or impulse.length() > mass * 0.8 or frag > 25.0 or pen > 0:
			world.release(self, 1.0 + minf(dp / 60.0, 3.0))
			apply_impulse(impulse, off * 0.2)
		return
	if freeze and impulse.length() > mass * 0.15: freeze = false
	apply_impulse(impulse, off * 0.3 + Vector3(0, -0.15, 0))
	var dmg := 100.0 * pow(dp / dp_kill, 1.4) + maxf(frag - armor, 0.0) + (400.0 if pen > armor else pen * 0.2)
	if dmg < 1.0 or down: return
	hp -= dmg
	if hp <= 0.0:
		down = true
		world.target_down(self)
	elif dmg > 8.0 and title != "":
		world.log_hit("%s: повреждение %d%%" % [title, 100 - int(hp)])

func _integrate_forces(st: PhysicsDirectBodyState3D) -> void:
	if kind == "barrel" and not down and st.get_contact_count() > 0 and st.linear_velocity.length() > 25:
		hp = 0
