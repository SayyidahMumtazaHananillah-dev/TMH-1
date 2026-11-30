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
@export var patrol_radius: float = 40.0
@export var patrol_wait_min: float = 0.8
@export var patrol_wait_max: float = 2.0

# --- tangkap ---
@export var catch_distance: float = 1.0
@export var catch_delay: float = 0.5
@export var grace_time: float = 3.0
@export var catch_pause: float = 1.0
@export_file("*.tscn") var cutscene_scene: String = "res://scenes/layar_tangkap.tscn"

# --- kena sapu / bola ---
@export var stun_time: float = 30.0
@export var stun_immunity: float = 1.0

# --- alarm / suara ---
@export var alert_duration: float = 15.0

var agent: NavigationAgent3D
var player: Node3D
var anim: AnimationPlayer
var caught: bool = false
var timer: float = 0.0
var catch_timer: float = 0.0
var stun_left: float = 0.0
var _stun_total: float = 30.0
var immune_left: float = 0.0
var alert_left: float = 0.0
var investigate_left: float = 0.0
var investigate_target: Vector3 = Vector3.ZERO

var home: Vector3
var patrol_target: Vector3
var has_target: bool = false
var patrol_wait: float = 0.0
var patrol_stuck: float = 0.0
var _last_pos: Vector3 = Vector3.ZERO
var _stuck_check_timer: float = 0.0
var _chase_repath_timer: float = 0.0
var _school_waypoints: Array[Vector3] = []

var _footstep_player: AudioStreamPlayer3D
var _alert_sfx_player: AudioStreamPlayer3D
var _chase_music_player: AudioStreamPlayer3D
var _sfx_walk: AudioStream = preload("res://assets/sfx/jalan.mp3")
var _sfx_sprint: AudioStream = preload("res://assets/sfx/sprint.mp3")
var _sfx_spotted: AudioStream = preload("res://assets/sfx/freesound_community-piano-shock-impact-99701.mp3")
var _sfx_chase_loop: AudioStream = preload("res://assets/sfx/freesound_community-horror-chase-music-loop-67634.mp3")
var _was_chasing: bool = false
var _spotted_sfx_cooldown: float = 0.0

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
	_setup_audio()
	_collect_school_waypoints()
	_last_pos = global_position
	_warmup_meshes()


func _setup_audio() -> void:
	_footstep_player = AudioStreamPlayer3D.new()
	_footstep_player.name = "GuruFootstepSFX"
	_footstep_player.max_distance = 22.0
	_footstep_player.unit_size = 3.5
	_footstep_player.volume_db = -2.0
	add_child(_footstep_player)

	_alert_sfx_player = AudioStreamPlayer3D.new()
	_alert_sfx_player.name = "GuruAlertSFX"
	_alert_sfx_player.stream = _sfx_spotted
	_alert_sfx_player.max_distance = 28.0
	_alert_sfx_player.unit_size = 5.0
	_alert_sfx_player.volume_db = -3.0
	add_child(_alert_sfx_player)

	_chase_music_player = AudioStreamPlayer3D.new()
	_chase_music_player.name = "GuruChaseLoop"
	_chase_music_player.stream = _sfx_chase_loop
	_chase_music_player.max_distance = 24.0
	_chase_music_player.unit_size = 4.5
	_chase_music_player.volume_db = -8.0
	add_child(_chase_music_player)


func _collect_school_waypoints() -> void:
	_school_waypoints.clear()
	var scene := get_tree().current_scene
	if scene != null:
		var spawn_root := scene.get_node_or_null("ItemSpawnPoints")
		if spawn_root != null:
			for c in spawn_root.find_children("*", "Marker3D", true, false):
				if c is Marker3D:
					_school_waypoints.append((c as Marker3D).global_position)
	if _school_waypoints.is_empty():
		_school_waypoints.append(home)


func _warmup_meshes() -> void:
	var meshes: Array[MeshInstance3D] = []
	for child in find_children("*", "MeshInstance3D", true, false):
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			mi.extra_cull_margin = 16384.0
			mi.ignore_occlusion_culling = true
			meshes.append(mi)
	if meshes.is_empty():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	for mi in meshes:
		if is_instance_valid(mi):
			mi.extra_cull_margin = 0.0
			mi.ignore_occlusion_culling = false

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
		stun(stun_time)
	elif node.is_in_group("bola"):
		if node is RigidBody3D and node.linear_velocity.length() < 1.0:
			return
		selidiki_suara(node.global_position)

func kena_sapu(durasi: float = 30.0) -> void:
	stun(durasi)

# bisa dipanggil dari script lain: guru.stun() atau guru.stun(30.0)
func stun(duration: float = -1.0) -> void:
	if caught or stun_left > 0.0 or immune_left > 0.0:
		return
	stun_left = stun_time if duration < 0.0 else duration
	_stun_total = maxf(stun_left, 1.0)
	catch_timer = 0.0
	has_target = false
	investigate_left = 0.0
	_update_stun_hud(stun_left)
	_stop_audio()
	stunned.emit()
	print("GURU KENA! diam selama ", stun_left, " detik")

# dipanggil bola pantul: guru mendatangi sumber suara
func selidiki_suara(posisi: Vector3, durasi: float = 10.0) -> void:
	if caught or stun_left > 0.0:
		return
	investigate_target = posisi
	investigate_left = durasi
	has_target = false
	patrol_wait = 0.0
	_chase_repath_timer = 0.0
	print("GURU DENGAR SUARA BOLA! menuju: ", posisi)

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


func _update_stun_hud(sisa: float) -> void:
	for hud_node in get_tree().get_nodes_in_group("hud"):
		if hud_node != null and is_instance_valid(hud_node) and hud_node.has_method("set_guru_stun_timer"):
			hud_node.call("set_guru_stun_timer", sisa, _stun_total)


func _stop_audio() -> void:
	if _footstep_player and _footstep_player.playing:
		_footstep_player.stop()
	if _chase_music_player and _chase_music_player.playing:
		_chase_music_player.stop()


func _update_audio(is_moving: bool, is_running: bool, is_chasing: bool) -> void:
	if _footstep_player != null:
		if is_moving and not caught and stun_left <= 0.0:
			var target_stream := _sfx_sprint if is_running else _sfx_walk
			if _footstep_player.stream != target_stream:
				_footstep_player.stream = target_stream
				_footstep_player.play()
			elif not _footstep_player.playing:
				_footstep_player.play()
		elif _footstep_player.playing:
			_footstep_player.stop()

	if is_chasing and not _was_chasing and _spotted_sfx_cooldown <= 0.0:
		_spotted_sfx_cooldown = 6.0
		if _alert_sfx_player != null:
			_alert_sfx_player.play()

	if _chase_music_player != null:
		if is_chasing and not caught and stun_left <= 0.0:
			if not _chase_music_player.playing:
				_chase_music_player.play()
		elif _chase_music_player.playing:
			_chase_music_player.stop()

	_was_chasing = is_chasing


func _get_kertas_count() -> int:
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and "jumlah_soal" in gm:
		return clampi(int(gm.get("jumlah_soal")), 0, 5)
	return 0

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
		_stop_audio()
		move_and_slide()
		return

	timer += delta
	if alert_left > 0.0:
		alert_left -= delta
	if immune_left > 0.0:
		immune_left -= delta
	if _spotted_sfx_cooldown > 0.0:
		_spotted_sfx_cooldown -= delta
	if investigate_left > 0.0:
		investigate_left -= delta

	# --- lagi pingsan: diam di tempat ---
	if stun_left > 0.0:
		stun_left = maxf(0.0, stun_left - delta)
		_update_stun_hud(stun_left)
		_play(anim_stun if anim_stun != "" else anim_idle)
		_update_audio(false, false, false)
		if stun_left <= 0.0:
			immune_left = stun_immunity
		move_and_slide()
		return

	if player == null:
		player = get_tree().get_first_node_in_group("player")

	var kertas := _get_kertas_count()
	var eff_detect := detect_range + float(kertas) * 2.2
	var eff_run := run_range + float(kertas) * 1.0
	var eff_patrol_spd := patrol_speed + float(kertas) * 0.16
	var eff_walk_spd := walk_speed + float(kertas) * 0.22
	var eff_run_spd := run_speed + float(kertas) * 0.32

	var can_hunt := timer >= grace_time and player != null
	var dist := 9999.0
	if player != null:
		dist = global_position.distance_to(player.global_position)

	# --- tangkap ---
	if can_hunt and dist <= catch_distance:
		catch_timer += delta
		_play(anim_idle)
		_update_audio(false, false, true)
		if catch_timer >= catch_delay:
			_catch_player()
		move_and_slide()
		return
	else:
		catch_timer = 0.0

	# --- kejar, selidiki suara bola, atau patroli keliling sekolah ---
	if can_hunt and (dist <= eff_detect or alert_left > 0.0):
		has_target = false
		patrol_wait = 0.0
		investigate_left = 0.0
		var is_running := dist <= eff_run or alert_left > 0.0
		_chase(delta, is_running, eff_run_spd if is_running else eff_walk_spd)
		_update_audio(true, is_running, true)
	elif investigate_left > 0.0:
		_investigate(delta, eff_walk_spd * 1.25)
		_update_audio(true, false, false)
	else:
		_chase_repath_timer = 0.0
		var moving := _patrol(delta, eff_patrol_spd)
		_update_audio(moving, false, false)

	move_and_slide()

func _chase(delta: float, running: bool, spd: float) -> void:
	_chase_repath_timer -= delta
	if _chase_repath_timer <= 0.0:
		_chase_repath_timer = 0.2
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

func _investigate(delta: float, spd: float) -> void:
	var to := investigate_target - global_position
	to.y = 0
	if to.length() < 1.5:
		investigate_left = 0.0
		patrol_wait = 2.0
		_play(anim_idle)
		return
	_chase_repath_timer -= delta
	if _chase_repath_timer <= 0.0:
		_chase_repath_timer = 0.35
		agent.target_position = investigate_target
	var dir := agent.get_next_path_position() - global_position
	dir.y = 0
	if dir.length() < 0.05:
		dir = to
	dir = dir.normalized()
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if dir.length() > 0.01:
		look_at(global_position + dir, Vector3.UP)
	_play(anim_walk)

func _patrol(delta: float, spd: float) -> bool:
	if patrol_wait > 0.0:
		patrol_wait -= delta
		_play(anim_idle)
		return false

	if not has_target:
		_pick_patrol_target()

	var to := patrol_target - global_position
	to.y = 0
	patrol_stuck += delta
	_stuck_check_timer += delta
	if _stuck_check_timer >= 2.5:
		_stuck_check_timer = 0.0
		if global_position.distance_to(_last_pos) < 0.25:
			has_target = false
			patrol_wait = 0.3
			_last_pos = global_position
			return false
		_last_pos = global_position

	if to.length() < 1.2 or patrol_stuck > 16.0:
		has_target = false
		patrol_wait = randf_range(patrol_wait_min, patrol_wait_max)
		return false

	if agent.target_position.distance_squared_to(patrol_target) > 0.01:
		agent.target_position = patrol_target
	var dir := agent.get_next_path_position() - global_position
	dir.y = 0
	if dir.length() < 0.05:
		dir = to
	dir = dir.normalized()
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if dir.length() > 0.01:
		look_at(global_position + dir, Vector3.UP)
	_play(anim_walk)
	return true

func _pick_patrol_target() -> void:
	var p := home
	if not _school_waypoints.is_empty():
		var kandidat: Array[Vector3] = []
		for wp in _school_waypoints:
			if wp.distance_to(global_position) >= 8.0:
				kandidat.append(wp)
		if not kandidat.is_empty():
			p = kandidat[randi() % kandidat.size()]
		else:
			p = _school_waypoints[randi() % _school_waypoints.size()]
	else:
		p = home + Vector3(
			randf_range(-patrol_radius, patrol_radius), 0.0,
			randf_range(-patrol_radius, patrol_radius))
	var snap_pt := NavigationServer3D.map_get_closest_point(agent.get_navigation_map(), p)
	if snap_pt != Vector3.ZERO:
		p = snap_pt
	patrol_target = p
	has_target = true
	patrol_stuck = 0.0
	_stuck_check_timer = 0.0
	_last_pos = global_position

func _catch_player() -> void:
	if caught:
		return
	caught = true
	player_caught.emit()
	print("PEMAIN TERTANGKAP!")

	var gm := get_node_or_null("/root/GameManager")
	var kena := 1
	if gm != null:
		if gm.has_method("catat_ketangkap_guru"):
			gm.call("catat_ketangkap_guru")
		elif "hit_guru_count" in gm:
			gm.hit_guru_count += 1
		kena = clampi(int(gm.get("hit_guru_count")) if "hit_guru_count" in gm else 1, 0, 5)

	var sisa := maxi(0, 5 - kena)
	for hud_node in get_tree().get_nodes_in_group("hud"):
		if hud_node != null and is_instance_valid(hud_node):
			if hud_node.has_method("set_lives"):
				hud_node.call("set_lives", sisa)
			if hud_node.has_method("sync_from_game_manager"):
				hud_node.call("sync_from_game_manager")
			if hud_node.has_method("set_caught_hud_state"):
				hud_node.call("set_caught_hud_state", true)

	if player != null and is_instance_valid(player):
		var to_player := player.global_position - global_position
		to_player.y = 0
		if to_player.length() > 0.01:
			look_at(global_position + to_player, Vector3.UP)
		_play(anim_idle)
		if player.has_method("tertangkap"):
			player.call("tertangkap", self)
			return

		if "is_caught" in player:
			player.is_caught = true
		if player.has_method("set_physics_process"):
			player.set_physics_process(false)
		if player.has_method("set_process_input"):
			player.set_process_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	await get_tree().create_timer(catch_pause).timeout

	if kena >= 5 and gm != null:
		if gm.has_method("reset_status_run"):
			gm.call("reset_status_run")
		var bad_ending := String(gm.get("BAD_ENDING_SCENE")) if "BAD_ENDING_SCENE" in gm else "res://scenes/cutscenes/bad_ending.tscn"
		if bad_ending != "" and ResourceLoader.exists(bad_ending):
			get_tree().change_scene_to_file(bad_ending)
			return

	if cutscene_scene != "" and ResourceLoader.exists(cutscene_scene):
		get_tree().change_scene_to_file(cutscene_scene)
	else:
		push_warning("Scene cutscene nggak ketemu, restart level")
		get_tree().reload_current_scene()
