extends CharacterBody3D

signal player_caught
signal stunned

# --- gerak ---
@export var patrol_speed: float = 1.2
@export var walk_speed: float = 1.5
@export var run_speed: float = 3.0
@export var detect_range: float = 15.0
@export var run_range: float = 6.0
@export var gravity: float = 20.0

# --- patroli ---
@export var patrol_radius: float = 12.0
@export var patrol_wait_min: float = 1.0
@export var patrol_wait_max: float = 3.0

# --- tangkap ---
@export var catch_distance: float = 1.0
@export var catch_delay: float = 0.5
@export var grace_time: float = 3.0
@export var catch_pause: float = 1.0
@export_file("*.tscn") var cutscene_scene: String = ""

# --- kena sapu / bola ---
@export var stun_time: float = 4.0
@export var stun_immunity: float = 1.0

# --- alarm ---
@export var alert_duration: float = 15.0

var agent: NavigationAgent3D
var player: Node3D
var anim: AnimationPlayer
var caught: bool = false
var timer: float = 0.0
var catch_timer: float = 0.0
var stun_left: float = 0.0
var immune_left: float = 0.0
var alert_left: float = 0.0

var home: Vector3
var patrol_target: Vector3
var has_target: bool = false
var patrol_wait: float = 0.0
var patrol_stuck: float = 0.0

var anim_idle := ""
var anim_walk := ""
var anim_run := ""
var anim_stun := ""

func _ready() -> void:
	add_to_group("guru")
	home = global_position

	var found := find_children("*", "NavigationAgent3D", true, false)
	if found.size() > 0:
		agent = found[0]
	else:
		agent = NavigationAgent3D.new()
		add_child(agent)

	player = get_tree().get_first_node_in_group("player")

	var anims := find_children("*", "AnimationPlayer", true, false)
	if anims.size() > 0:
		anim = anims[0]
		print("ANIMASI GURU: ", anim.get_animation_list())
		anim_idle = _find_anim(["idle", "diam"])
		anim_walk = _find_anim(["walk", "jalan"])
		anim_run = _find_anim(["run", "lari"])
		anim_stun = _find_anim(["stun", "hit", "dizzy", "pusing"])
		for n in [anim_idle, anim_walk, anim_run]:
			if n != "":
				anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	else:
		push_warning("Guru nggak punya AnimationPlayer")

	_setup_hit_area()

# area untuk mendeteksi sapu / bola yang mengenai guru
func _setup_hit_area() -> void:
	var area := Area3D.new()
	area.name = "HitArea"
	area.collision_layer = 0
	area.collision_mask = 0xFFFFF
	var cs := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.7
	shape.height = 1.9
	cs.shape = shape
	cs.position.y = 0.95
	area.add_child(cs)
	add_child(area)
	area.body_entered.connect(_on_hit)
	area.area_entered.connect(_on_hit)

func _on_hit(node: Node) -> void:
	if node.is_in_group("sapu"):
		stun()
	elif node.is_in_group("bola"):
		if node is RigidBody3D and node.linear_velocity.length() < 1.0:
			return
		stun()

# bisa dipanggil dari script lain: guru.stun() atau guru.stun(6.0)
func stun(duration: float = -1.0) -> void:
	if caught or stun_left > 0.0 or immune_left > 0.0:
		return
	stun_left = stun_time if duration < 0.0 else duration
	catch_timer = 0.0
	has_target = false
	stunned.emit()
	print("GURU KENA! diam selama ", stun_left, " detik")

# dipanggil tong sampah / alarm: guru ngejar & tahu posisi pemain
func dengar_alarm(_posisi: Vector3 = Vector3.ZERO) -> void:
	alert(alert_duration)

func alert(duration: float = 15.0) -> void:
	if caught:
		return
	alert_left = duration
	has_target = false
	patrol_wait = 0.0
	print("GURU DENGAR ALARM! ngejar selama ", duration, " detik")

func _find_anim(keywords: Array) -> String:
	for n in anim.get_animation_list():
		var low := String(n).to_lower()
		for k in keywords:
			if low.contains(k):
				return n
	return ""

func _play(anim_name: String) -> void:
	if anim == null or anim_name == "":
		return
	if anim.current_animation != anim_name:
		anim.play(anim_name, 0.2)

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	velocity.x = 0
	velocity.z = 0

	if caught:
		move_and_slide()
		return

	timer += delta
	if alert_left > 0.0:
		alert_left -= delta
	if immune_left > 0.0:
		immune_left -= delta

	# --- lagi pingsan: diam di tempat ---
	if stun_left > 0.0:
		stun_left -= delta
		_play(anim_stun if anim_stun != "" else anim_idle)
		if stun_left <= 0.0:
			immune_left = stun_immunity
		move_and_slide()
		return

	if player == null:
		player = get_tree().get_first_node_in_group("player")

	var can_hunt := timer >= grace_time and player != null
	var dist := 9999.0
	if player != null:
		dist = global_position.distance_to(player.global_position)

	# --- tangkap ---
	if can_hunt and dist <= catch_distance:
		catch_timer += delta
		_play(anim_idle)
		if catch_timer >= catch_delay:
			_catch_player()
		move_and_slide()
		return
	else:
		catch_timer = 0.0

	# --- kejar atau patroli ---
	if can_hunt and (dist <= detect_range or alert_left > 0.0):
		has_target = false
		patrol_wait = 0.0
		_chase(dist)
	else:
		_patrol(delta)

	move_and_slide()

func _chase(dist: float) -> void:
	var running := dist <= run_range or alert_left > 0.0
	var spd := run_speed if running else walk_speed
	agent.target_position = player.global_position
	var dir := agent.get_next_path_position() - global_position
	dir.y = 0
	if dir.length() < 0.05:   # navmesh kosong -> kejar lurus
		dir = player.global_position - global_position
		dir.y = 0
	dir = dir.normalized()
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if dir.length() > 0.01:
		look_at(global_position + dir, Vector3.UP)
	_play(anim_run if running else anim_walk)

func _patrol(delta: float) -> void:
	if patrol_wait > 0.0:
		patrol_wait -= delta
		_play(anim_idle)
		return

	if not has_target:
		_pick_patrol_target()

	var to := patrol_target - global_position
	to.y = 0
	patrol_stuck += delta

	if to.length() < 1.0 or patrol_stuck > 10.0:
		has_target = false
		patrol_wait = randf_range(patrol_wait_min, patrol_wait_max)
		return

	agent.target_position = patrol_target
	var dir := agent.get_next_path_position() - global_position
	dir.y = 0
	if dir.length() < 0.05:
		dir = to
	dir = dir.normalized()
	velocity.x = dir.x * patrol_speed
	velocity.z = dir.z * patrol_speed
	if dir.length() > 0.01:
		look_at(global_position + dir, Vector3.UP)
	_play(anim_walk)

func _pick_patrol_target() -> void:
	var p := home + Vector3(
		randf_range(-patrol_radius, patrol_radius), 0.0,
		randf_range(-patrol_radius, patrol_radius))
	var snap_pt := NavigationServer3D.map_get_closest_point(agent.get_navigation_map(), p)
	if snap_pt != Vector3.ZERO:
		p = snap_pt
	patrol_target = p
	has_target = true
	patrol_stuck = 0.0

func _catch_player() -> void:
	caught = true
	player_caught.emit()
	print("PEMAIN TERTANGKAP!")
	if player.has_method("set_physics_process"):
		player.set_physics_process(false)
	if player.has_method("set_process_input"):
		player.set_process_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var to_player := player.global_position - global_position
	to_player.y = 0
	if to_player.length() > 0.01:
		look_at(global_position + to_player, Vector3.UP)

	await get_tree().create_timer(catch_pause).timeout

	if cutscene_scene != "" and ResourceLoader.exists(cutscene_scene):
		get_tree().change_scene_to_file(cutscene_scene)
	else:
		push_warning("Scene cutscene nggak ketemu, restart level")
		get_tree().reload_current_scene()
