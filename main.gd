extends Node3D
## Gorilla-style mobile prototype.
## Left stick = left hand, right stick = right hand. Drag the middle of the screen to look.
## Hands swing on an arm of fixed length: stick up/down = swing forward/back, left/right = splay.
## When a hand touches a surface it sticks there, so swinging it moves YOUR BODY instead.
## All models are placeholder primitives.

const VJoy = preload("res://joystick.gd")

const ARM_LEN := 0.9
const SHOULDER_X := 0.28
const SHOULDER_Y := 0.1
const HAND_R := 0.13
const GRAVITY := 9.8
const MAX_SPEED := 12.0
const LOOK_SENS := 0.004
const BOT_SPEED := 5.5
const TAG_DIST := 1.3

var player: CharacterBody3D
var cam: Camera3D
var joy_l
var joy_r
var hands: Array = []
var arms: Array = []
var anchors: Array = [null, null]
var prev_local: Array = [Vector3.ZERO, Vector3.ZERO]
var hand_shape := SphereShape3D.new()
var vel := Vector3.ZERO
var yaw := 0.0
var last_yaw := 0.0
var pitch := 0.0
var look_idx := -1
var alive_time := 0.0
var best_time := 0.0
var freeze_timer := 0.0
var tagged_timer := 0.0
var bot: CharacterBody3D
var hud: Label
var msg: Label


func _ready() -> void:
	hand_shape.radius = HAND_R
	_build_env()
	_build_world()
	_build_player()
	_build_bot()
	_build_ui()
	_respawn()


# ---------------------------------------------------------------- building

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m


func _add_box(pos: Vector3, size: Vector3, color: Color, rot_deg := Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(color)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(mi)
	body.add_child(cs)
	body.position = pos
	body.rotation_degrees = rot_deg
	add_child(body)


func _build_env() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.75, 0.95)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.75)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)


func _build_world() -> void:
	# ground
	_add_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80), Color(0.3, 0.6, 0.3))
	# boundary walls
	var wc := Color(0.5, 0.5, 0.55)
	_add_box(Vector3(0, 3, 40.5), Vector3(82, 6, 1), wc)
	_add_box(Vector3(0, 3, -40.5), Vector3(82, 6, 1), wc)
	_add_box(Vector3(40.5, 3, 0), Vector3(1, 6, 82), wc)
	_add_box(Vector3(-40.5, 3, 0), Vector3(1, 6, 82), wc)

	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# placeholder "trees"
	for i in 24:
		var p := Vector3(rng.randf_range(-35.0, 35.0), 0.0, rng.randf_range(-35.0, 35.0))
		if Vector2(p.x, p.z).length() < 6.0:
			continue
		var h := rng.randf_range(4.0, 9.0)
		_add_box(p + Vector3(0, h * 0.5, 0), Vector3(0.8, h, 0.8), Color(0.45, 0.3, 0.15))
		_add_box(p + Vector3(0, h + 0.8, 0), Vector3(3.5, 1.6, 3.5), Color(0.15, 0.45, 0.15))
	# placeholder boulders / platforms
	for i in 14:
		var q := Vector3(rng.randf_range(-35.0, 35.0), rng.randf_range(0.5, 3.0), rng.randf_range(-35.0, 35.0))
		if Vector2(q.x, q.z).length() < 6.0:
			continue
		_add_box(q, Vector3(rng.randf_range(2.0, 4.0), 0.5, rng.randf_range(2.0, 4.0)), Color(0.55, 0.55, 0.6))
	# a couple of ramps near spawn
	_add_box(Vector3(8, 1.0, 0), Vector3(8, 0.5, 5), Color(0.6, 0.45, 0.3), Vector3(0, 0, 15))
	_add_box(Vector3(-8, 1.0, 0), Vector3(8, 0.5, 5), Color(0.6, 0.45, 0.3), Vector3(0, 0, -15))


func _build_player() -> void:
	player = CharacterBody3D.new()
	player.collision_layer = 2
	player.collision_mask = 1
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.3
	cs.shape = sh
	player.add_child(cs)
	add_child(player)

	# placeholder torso
	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.6, 0.5, 0.35)
	torso.mesh = tm
	torso.material_override = _mat(Color(0.25, 0.2, 0.2))
	torso.position = Vector3(0, 0.05, 0)
	player.add_child(torso)

	cam = Camera3D.new()
	cam.position = Vector3(0, 0.5, 0)
	cam.fov = 80.0
	cam.near = 0.05
	player.add_child(cam)

	for i in 2:
		var h := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = HAND_R
		sm.height = HAND_R * 2.0
		h.mesh = sm
		h.material_override = _mat(Color(0.9, 0.7, 0.2))
		h.top_level = true
		player.add_child(h)
		hands.append(h)

		var a := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.1, 0.1, 1.0)
		a.mesh = bm
		a.material_override = _mat(Color(0.25, 0.2, 0.2))
		a.top_level = true
		player.add_child(a)
		arms.append(a)


func _build_bot() -> void:
	bot = CharacterBody3D.new()
	bot.collision_layer = 4
	bot.collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	cs.shape = cap
	bot.add_child(cs)
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.4
	cm.height = 1.8
	mi.mesh = cm
	mi.material_override = _mat(Color(0.9, 0.15, 0.15))
	bot.add_child(mi)
	add_child(bot)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	joy_l = VJoy.new()
	joy_l.label = "L HAND"
	joy_r = VJoy.new()
	joy_r.label = "R HAND"
	layer.add_child(joy_l)
	layer.add_child(joy_r)

	hud = Label.new()
	hud.position = Vector2(20, 10)
	hud.add_theme_font_size_override("font_size", 26)
	layer.add_child(hud)

	msg = Label.new()
	msg.position = Vector2(380, 280)
	msg.add_theme_font_size_override("font_size", 44)
	layer.add_child(msg)


# ---------------------------------------------------------------- game flow

func _respawn() -> void:
	player.global_position = Vector3(0, 1.6, 0)
	vel = Vector3.ZERO
	anchors = [null, null]
	prev_local = [_hand_local(0), _hand_local(1)]
	yaw = 0.0
	last_yaw = 0.0
	pitch = 0.0
	bot.global_position = Vector3(18, 1.0, 18)
	bot.velocity = Vector3.ZERO
	alive_time = 0.0
	freeze_timer = 3.0
	tagged_timer = 0.0
	msg.text = ""


func _unhandled_input(e: InputEvent) -> void:
	# Anything the joysticks didn't claim is a look-drag.
	if e is InputEventScreenTouch:
		if e.pressed and look_idx == -1:
			look_idx = e.index
		elif not e.pressed and e.index == look_idx:
			look_idx = -1
	elif e is InputEventScreenDrag and e.index == look_idx:
		yaw -= e.relative.x * LOOK_SENS
		pitch = clampf(pitch - e.relative.y * LOOK_SENS, -1.2, 1.2)


func _process(_dt: float) -> void:
	var s := get_viewport().get_visible_rect().size
	joy_l.zone = Rect2(0, s.y * 0.25, s.x * 0.38, s.y * 0.75)
	joy_l.home = Vector2(s.x * 0.14, s.y * 0.72)
	joy_r.zone = Rect2(s.x * 0.62, s.y * 0.25, s.x * 0.38, s.y * 0.75)
	joy_r.home = Vector2(s.x * 0.86, s.y * 0.72)
	if joy_l.touch_index == -1:
		joy_l.queue_redraw()
	if joy_r.touch_index == -1:
		joy_r.queue_redraw()
	var txt := "Time %.1f   Best %.1f" % [alive_time, best_time]
	if freeze_timer > 0.0:
		txt += "\nRed gorilla starts in %.0f..." % ceilf(freeze_timer)
	if alive_time < 10.0:
		txt += "\nSwing hands down + back on the ground to push off. Drag middle of screen to look."
	hud.text = txt


# ---------------------------------------------------------------- arms

# Hand position relative to the body, in the body's yaw frame.
func _hand_local(i: int) -> Vector3:
	var s: Vector2 = joy_l.value if i == 0 else joy_r.value
	var side := -1.0 if i == 0 else 1.0
	var th := s.y * deg_to_rad(80.0)   # swing forward / back
	var ph := s.x * deg_to_rad(70.0)   # splay left / right
	var d := Vector3(sin(ph), -cos(ph) * cos(th), -cos(ph) * sin(th))
	return Vector3(side * SHOULDER_X, SHOULDER_Y, 0.0) + d * ARM_LEN


func _shoulder_world(i: int) -> Vector3:
	var side := -1.0 if i == 0 else 1.0
	return player.global_position + Basis(Vector3.UP, yaw) * Vector3(side * SHOULDER_X, SHOULDER_Y, 0.0)


func _hand_world(i: int) -> Vector3:
	return player.global_position + Basis(Vector3.UP, yaw) * _hand_local(i)


# Sweep a sphere from shoulder to desired hand position. Returns 1.0 if free,
# less than 1.0 if the hand hit something (fraction of the way there).
func _cast(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> float:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = hand_shape
	q.transform = Transform3D(Basis.IDENTITY, from)
	q.motion = to - from
	q.collision_mask = 1
	var r := space.cast_motion(q)
	if r.size() < 2:
		return 1.0
	return r[0]


func _orient_arm(a: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var v := to - from
	var length := v.length()
	if length < 0.01:
		return
	var z := v / length
	var helper := Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT
	var x := helper.cross(z).normalized()
	var y := z.cross(x)
	a.global_transform = Transform3D(Basis(x, y, z * length), (from + to) * 0.5)


func _update_visuals(space: PhysicsDirectSpaceState3D) -> void:
	for i in 2:
		var sh := _shoulder_world(i)
		var want := _hand_world(i)
		var frac := _cast(space, sh, want)
		var hp := sh.lerp(want, frac)
		hands[i].global_position = hp
		_orient_arm(arms[i], sh, hp)


# ---------------------------------------------------------------- physics

func _physics_process(dt: float) -> void:
	if tagged_timer > 0.0:
		tagged_timer -= dt
		if tagged_timer <= 0.0:
			_respawn()
		return

	alive_time += dt

	# Turning: rotate stuck hand anchors with the body so looking around doesn't drag you.
	var dyaw := yaw - last_yaw
	last_yaw = yaw
	if dyaw != 0.0:
		for i in 2:
			if anchors[i] != null:
				var rel: Vector3 = anchors[i] - player.global_position
				anchors[i] = player.global_position + rel.rotated(Vector3.UP, dyaw)
	player.rotation.y = yaw
	cam.rotation.x = pitch

	var space := get_world_3d().direct_space_state
	var total := Vector3.ZERO
	var arm_motion := Vector3.ZERO
	var count := 0

	for i in 2:
		var cur := _hand_local(i)
		var sh := _shoulder_world(i)
		var want := _hand_world(i)
		var frac := _cast(space, sh, want)
		if frac < 0.999:
			if anchors[i] == null:
				var dir := (want - sh).normalized()
				anchors[i] = sh.lerp(want, frac) + dir * 0.05
			var pull: Vector3 = anchors[i] - want
			if pull.length() > 1.5:
				anchors[i] = null
			else:
				total += pull
				arm_motion += prev_local[i] - cur
				count += 1
		else:
			anchors[i] = null
		prev_local[i] = cur

	if count > 0:
		# Body gets moved so the stuck hand stays put in the world.
		player.move_and_collide(total / float(count))
		vel = ((Basis(Vector3.UP, yaw) * (arm_motion / float(count))) / dt).limit_length(MAX_SPEED)
	else:
		vel.y -= GRAVITY * dt
		vel = vel.limit_length(MAX_SPEED * 1.5)
		var col := player.move_and_collide(vel * dt)
		if col:
			vel = vel.slide(col.get_normal())
			if col.get_normal().y > 0.7:
				vel.x *= 0.9
				vel.z *= 0.9

	_update_visuals(space)
	_update_bot(dt)


func _update_bot(dt: float) -> void:
	if freeze_timer > 0.0:
		freeze_timer -= dt
		bot.velocity.x = 0.0
		bot.velocity.z = 0.0
	else:
		var to_p := player.global_position - bot.global_position
		var flat := Vector3(to_p.x, 0.0, to_p.z)
		var dir := flat.normalized() if flat.length() > 0.01 else Vector3.ZERO
		bot.velocity.x = dir.x * BOT_SPEED
		bot.velocity.z = dir.z * BOT_SPEED
	if bot.is_on_floor():
		bot.velocity.y = 0.0
	else:
		bot.velocity.y -= GRAVITY * dt
	bot.move_and_slide()

	if freeze_timer <= 0.0 and player.global_position.distance_to(bot.global_position) < TAG_DIST:
		best_time = maxf(best_time, alive_time)
		msg.text = "TAGGED!  %.1fs" % alive_time
		tagged_timer = 2.5
