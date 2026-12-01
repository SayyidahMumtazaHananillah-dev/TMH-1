extends CharacterBody3D

signal player_caught
signal stunned

# --- gerak ---
@export var patrol_speed: float = 1.6
@export var walk_speed: float = 1.8
@export var run_speed: float = 3.2
@export var detect_range: float = 16.0
@export var run_range: float = 7.0
@export var gravity: float = 20.0

# --- patroli ---
@export var patrol_radius: float = 80.0
@export var patrol_wait_min: float = 0.2
@export var patrol_wait_max: float = 0.75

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

# --- penglihatan (LOS) ---
@export var fov_angle: float = 160.0
@export var hearing_range: float = 5.0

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

# --- LOS (line of sight) ---
var _los_timer: float = 0.0
var _can_see: bool = false
var _last_seen_pos: Vector3 = Vector3.ZERO
var _was_in_chase_state: bool = false
var _los_ray_params: PhysicsRayQueryParameters3D = null
var _eye_offset := Vector3(0.0, 1.5, 0.0)

# --- door interaction ---
var _cached_doors: Array = []
var _doors_cached: bool = false
var _door_check_timer: float = 0.0

# --- patrol order & navigation ---
var _patrol_visit_index: int = 0
var _shuffled_waypoints: Array[Vector3] = []
var _nav_ready: bool = false
var _move_last_pos: Vector3 = Vector3.ZERO
var _move_stuck_timer: float = 0.0
var _unstick_timer: float = 0.0
var _unstick_side: float = 1.0


func _ready() -> void:
	add_to_group("guru")
	home = global_position

	var found := find_children("*", "NavigationAgent3D", true, false)
	if found.size() > 0:
		agent = found[0]
	else:
		agent = NavigationAgent3D.new()
		add_child(agent)

	agent.path_desired_distance = 0.65
	agent.target_desired_distance = 0.9
	agent.path_max_distance = 1.5
	agent.avoidance_enabled = false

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
	_last_pos = global_position
	# Defer heavy init to prevent FPS spike during loading
	call_deferred("_deferred_init")


func _deferred_init() -> void:
	# Wait for navigation map & baked region polygons to finish synchronization
	var nav_map := agent.get_navigation_map()
	var tries := 0
	while tries < 60:
		var regs := NavigationServer3D.map_get_regions(nav_map)
		if regs.size() > 0 and NavigationServer3D.map_get_iteration_id(nav_map) > 0:
			var probe := NavigationServer3D.map_get_closest_point(nav_map, home)
			if probe != Vector3.ZERO:
				break
		NavigationServer3D.map_force_update(nav_map)
		tries += 1
		await get_tree().physics_frame
		nav_map = agent.get_navigation_map()

	_cache_doors()
	_collect_school_waypoints()
	_shuffle_patrol_order()
	_nav_ready = true
	_warmup_meshes()


# =====================================================================
# AUDIO SETUP
# =====================================================================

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


# =====================================================================
# WAYPOINT COLLECTION — covers entire map
# =====================================================================

func _get_level_root() -> Node:
	var p := get_parent()
	if p != null and p != get_tree().root:
		return p
	if get_tree().current_scene != null:
		return get_tree().current_scene
	return p


func _snap_to_nav(nav_map: RID, pos: Vector3) -> Vector3:
	if not nav_map.is_valid() or NavigationServer3D.map_get_iteration_id(nav_map) == 0:
		return pos
	var snap := NavigationServer3D.map_get_closest_point(nav_map, pos)
	if snap == Vector3.ZERO and pos.distance_to(Vector3.ZERO) > 4.0:
		return pos
	return snap


func _is_reachable(nav_map: RID, from_pos: Vector3, to_pos: Vector3) -> bool:
	if not nav_map.is_valid() or NavigationServer3D.map_get_iteration_id(nav_map) == 0:
		return false
	var path := NavigationServer3D.map_get_path(nav_map, from_pos, to_pos, true)
	if path.is_empty():
		return false
	return path[path.size() - 1].distance_to(to_pos) < 1.2


func _collect_school_waypoints() -> void:
	_school_waypoints.clear()
	var scene := _get_level_root()
	if scene == null:
		_school_waypoints.append(home)
		return

	var nav_map := agent.get_navigation_map()
	var has_nav := nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0
	var start_snap := _snap_to_nav(nav_map, home) if has_nav else home

	# 1. Room Marker3Ds inside ItemSpawnPoints (kelas, lab, mm, kantin)
	var spawn_root := scene.get_node_or_null("ItemSpawnPoints")
	if spawn_root != null:
		for c in spawn_root.find_children("*", "Marker3D", true, false):
			if c is Marker3D:
				_try_add_waypoint((c as Marker3D).global_position, nav_map, has_nav, start_snap, 3.0)

	# 2. Any other Marker3D in level
	for c in scene.find_children("*", "Marker3D", true, false):
		if c is Marker3D:
			_try_add_waypoint((c as Marker3D).global_position, nav_map, has_nav, start_snap, 4.0)

	# 3. Unlocked door thresholds so Guru regularly walks into rooms
	for door in _cached_doors:
		if not is_instance_valid(door) or not (door is Node3D):
			continue
		if _is_door_locked_closed(door):
			continue
		_try_add_waypoint((door as Node3D).global_position, nav_map, has_nav, start_snap, 2.5)

	# 4. Full school floor + courtyard grid scan
	if has_nav:
		for gx in range(-10, 17, 4):
			for gz in range(-78, 17, 5):
				var test_pos := Vector3(float(gx), 0.25, float(gz))
				if gz >= -2:
					test_pos.y = -1.2
				_try_add_waypoint(test_pos, nav_map, true, start_snap, 4.5, 3.2)

	if _school_waypoints.is_empty():
		_school_waypoints.append(start_snap if has_nav else home)
	print("GURU: ", _school_waypoints.size(), " patrol waypoints collected")


func _try_add_waypoint(raw_pos: Vector3, nav_map: RID, has_nav: bool, start_snap: Vector3, min_spacing: float, max_snap_dist: float = 3.5) -> void:
	var candidate := raw_pos
	if has_nav:
		var snap := NavigationServer3D.map_get_closest_point(nav_map, raw_pos)
		if snap == Vector3.ZERO and raw_pos.distance_to(Vector3.ZERO) > 4.0:
			return
		# Ignore roof / bookshelf top polygons
		if snap.y < -1.5 or snap.y > 1.8:
			return
		var horiz_dist := Vector2(snap.x - raw_pos.x, snap.z - raw_pos.z).length()
		if horiz_dist > max_snap_dist:
			return
		if not _is_reachable(nav_map, start_snap, snap):
			return
		candidate = snap
	if not _is_near_existing_wp(candidate, min_spacing):
		_school_waypoints.append(candidate)


func _is_near_existing_wp(pos: Vector3, min_dist: float) -> bool:
	for wp in _school_waypoints:
		if wp.distance_to(pos) < min_dist:
			return true
	return false


func _shuffle_patrol_order() -> void:
	if _school_waypoints.is_empty():
		_school_waypoints.append(home)
	_shuffled_waypoints = _school_waypoints.duplicate()
	_shuffled_waypoints.shuffle()
	_patrol_visit_index = 0


# =====================================================================
# MESH WARMUP — spread across frames to avoid spike
# =====================================================================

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
	for i in 4:
		await get_tree().process_frame
	for mi in meshes:
		if is_instance_valid(mi):
			mi.extra_cull_margin = 0.0
			mi.ignore_occlusion_culling = false


# =====================================================================
# LINE OF SIGHT
# =====================================================================

func _can_see_player() -> bool:
	if player == null or not is_instance_valid(player):
		return false

	var from := global_position + _eye_offset
	var to := player.global_position + Vector3(0.0, 1.0, 0.0)
	var flat_dist := Vector2(from.x - to.x, from.z - to.z).length()

	# Player very close → always detected (hearing range, still needs wall check)
	if flat_dist > hearing_range:
		# FOV check (cheap, skip raycast if outside FOV)
		var dir_to_player := (to - from)
		dir_to_player.y = 0.0
		if dir_to_player.length() > 0.01:
			dir_to_player = dir_to_player.normalized()
			var forward := -global_transform.basis.z
			forward.y = 0.0
			if forward.length() > 0.01:
				forward = forward.normalized()
				var angle := rad_to_deg(acos(clampf(forward.dot(dir_to_player), -1.0, 1.0)))
				if angle > fov_angle * 0.5:
					return false

	# Raycast wall check
	return _raycast_clear(from, to)


func _raycast_clear(from: Vector3, to: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	if _los_ray_params == null:
		_los_ray_params = PhysicsRayQueryParameters3D.new()
		_los_ray_params.collide_with_areas = false
		_los_ray_params.collide_with_bodies = true
	_los_ray_params.from = from
	_los_ray_params.to = to
	_los_ray_params.exclude = [get_rid()]
	var hit := space.intersect_ray(_los_ray_params)
	if hit.is_empty():
		return true
	var collider = hit.get("collider")
	if collider == player:
		return true
	if collider is Node and (collider as Node).is_in_group("player"):
		return true
	return false


# =====================================================================
# DOOR INTERACTION — guru can open unlocked doors
# =====================================================================

func _cache_doors() -> void:
	_cached_doors.clear()
	var scene := _get_level_root()
	if scene == null:
		_doors_cached = true
		return
	for child in scene.find_children("*", "Node3D", true, false):
		if not child.has_method("interact") or not "sudah_terbuka" in child:
			continue
		var dname := String(child.name).to_lower()
		if dname.contains("rolling") or dname.contains("gerbang"):
			continue
		_cached_doors.append(child)
	_doors_cached = true


func _is_door_locked_closed(door: Node) -> bool:
	if door == null or not is_instance_valid(door):
		return false
	if "sudah_terbuka" in door and bool(door.get("sudah_terbuka")):
		return false
	if "nomor_pintu" in door:
		var nomor := int(door.get("nomor_pintu"))
		if nomor == 1 or nomor == 2 or nomor == 3:
			return true
	return false


func _try_open_nearby_doors() -> void:
	if not _doors_cached:
		_cache_doors()
	for door in _cached_doors:
		if not is_instance_valid(door) or not (door is Node3D):
			continue
		var d := door as Node3D
		if "sudah_terbuka" in d and bool(d.get("sudah_terbuka")):
			continue
		if global_position.distance_to(d.global_position) > 2.6:
			continue
		if _is_door_locked_closed(d):
			continue
		d.interact()


func _has_blocking_locked_door_ahead(move_dir: Vector3) -> bool:
	for door in _cached_doors:
		if not is_instance_valid(door) or not (door is Node3D):
			continue
		if not _is_door_locked_closed(door):
			continue
		var d := door as Node3D
		var delta := d.global_position - global_position
		delta.y = 0.0
		if delta.length() < 2.2 and delta.dot(move_dir) > 0.15:
			return true
	return false


# =====================================================================
# HIT AREA & STUN
# =====================================================================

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

func stun(duration: float = -1.0) -> void:
	if caught or stun_left > 0.0 or immune_left > 0.0:
		return
	stun_left = stun_time if duration < 0.0 else duration
	_stun_total = maxf(stun_left, 1.0)
	catch_timer = 0.0
	has_target = false
	investigate_left = 0.0
	_was_in_chase_state = false
	_last_seen_pos = Vector3.ZERO
	_update_stun_hud(stun_left)
	_stop_audio()
	stunned.emit()
	print("GURU KENA! diam selama ", stun_left, " detik")

func selidiki_suara(posisi: Vector3, durasi: float = 10.0) -> void:
	if caught or stun_left > 0.0:
		return
	investigate_target = posisi
	investigate_left = durasi
	has_target = false
	patrol_wait = 0.0
	_chase_repath_timer = 0.0
	print("GURU DENGAR SUARA! menuju: ", posisi)

func dengar_alarm(_posisi: Vector3 = Vector3.ZERO) -> void:
	alert(alert_duration)

func alert(duration: float = 15.0) -> void:
	if caught:
		return
	alert_left = duration
	has_target = false
	patrol_wait = 0.0
	print("GURU DENGAR ALARM! ngejar selama ", duration, " detik")


# =====================================================================
# HUD & AUDIO HELPERS
# =====================================================================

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


# =====================================================================
# MAIN PHYSICS LOOP
# =====================================================================

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	velocity.x = 0
	velocity.z = 0

	if caught:
		_stop_audio()
		move_and_slide()
		return

	if not _nav_ready:
		_play(anim_idle)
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

	# --- stunned ---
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

	# --- Update line of sight (throttled) ---
	_los_timer -= delta
	if _los_timer <= 0.0:
		_los_timer = 0.2
		if can_hunt and dist <= eff_detect:
			_can_see = _can_see_player()
		else:
			_can_see = false
		if _can_see and player != null:
			_last_seen_pos = player.global_position

	# --- Try open nearby doors (more frequent when moving fast/chasing) ---
	_door_check_timer -= delta
	if _door_check_timer <= 0.0:
		_door_check_timer = 0.25 if (_can_see or alert_left > 0.0) else 0.45
		_try_open_nearby_doors()

	# --- catch ---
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

	# --- chase / investigate / patrol ---
	# Chase if: LOS + range, OR alert active (alarm/trap knows player pos)
	var should_chase := can_hunt and ((_can_see and dist <= eff_detect) or alert_left > 0.0)

	# Lost sight while chasing → investigate last known position
	if not should_chase and _was_in_chase_state and _last_seen_pos != Vector3.ZERO:
		if investigate_left <= 0.0:
			investigate_target = _last_seen_pos
			investigate_left = 10.0
		_last_seen_pos = Vector3.ZERO

	if should_chase:
		_was_in_chase_state = true
		has_target = false
		patrol_wait = 0.0
		investigate_left = 0.0
		var is_running := dist <= eff_run or alert_left > 0.0
		_chase(delta, is_running, eff_run_spd if is_running else eff_walk_spd)
		_update_audio(true, is_running, true)
	elif investigate_left > 0.0:
		_was_in_chase_state = false
		_investigate(delta, eff_walk_spd * 1.25)
		_update_audio(true, false, false)
	else:
		_was_in_chase_state = false
		_chase_repath_timer = 0.0
		var moving := _patrol(delta, eff_patrol_spd)
		_update_audio(moving, false, false)

	move_and_slide()


# =====================================================================
# MOVEMENT — chase, investigate, patrol
# =====================================================================

func _face_direction(dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.001:
		return
	look_at(global_position + flat.normalized(), Vector3.UP)


func _steer_nav(target_pos: Vector3, spd: float, anim_name: String, repath_interval: float, is_patrol: bool) -> bool:
	var nav_map := agent.get_navigation_map()
	var nav_target := _snap_to_nav(nav_map, target_pos)

	_chase_repath_timer -= get_physics_process_delta_time()
	if _chase_repath_timer <= 0.0 or agent.target_position.distance_squared_to(nav_target) > 0.16:
		_chase_repath_timer = repath_interval
		agent.target_position = nav_target

	var next_pos := agent.get_next_path_position()
	var dir := next_pos - global_position
	dir.y = 0.0
	if dir.length_squared() < 0.0025:
		dir = nav_target - global_position
		dir.y = 0.0
	if dir.length_squared() < 0.0001:
		_play(anim_idle)
		return false

	dir = dir.normalized()

	# Skip locked closed doors if patrolling toward them
	if is_patrol and _has_blocking_locked_door_ahead(dir):
		return false

	# Unstick nudge if temporarily wedged against furniture/doorframe
	var dt := get_physics_process_delta_time()
	if _unstick_timer > 0.0:
		_unstick_timer -= dt
		var side := Vector3(-dir.z, 0.0, dir.x) * _unstick_side
		var nudge := (dir * 0.35 + side * 0.9).normalized()
		velocity.x = nudge.x * spd
		velocity.z = nudge.z * spd
		_face_direction(nudge)
		_play(anim_name)
		return true

	_move_stuck_timer += dt
	if _move_stuck_timer >= 0.9:
		_move_stuck_timer = 0.0
		var moved := Vector2(global_position.x - _move_last_pos.x, global_position.z - _move_last_pos.z).length()
		_move_last_pos = global_position
		if moved < 0.22:
			_try_open_nearby_doors()
			if is_patrol:
				return false
			_unstick_side = -_unstick_side
			_unstick_timer = 0.45
			_chase_repath_timer = 0.0

	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	_face_direction(dir)
	_play(anim_name)
	return true


func _chase(_delta: float, running: bool, spd: float) -> void:
	_steer_nav(player.global_position, spd, anim_run if running else anim_walk, 0.15, false)


func _investigate(_delta: float, spd: float) -> void:
	var to := investigate_target - global_position
	to.y = 0.0
	if to.length() < 1.3:
		investigate_left = 0.0
		patrol_wait = 0.6
		_play(anim_idle)
		return
	_steer_nav(investigate_target, spd, anim_walk, 0.25, false)


func _patrol(delta: float, spd: float) -> bool:
	if patrol_wait > 0.0:
		patrol_wait -= delta
		_play(anim_idle)
		return false

	if not has_target:
		_pick_patrol_target()

	var to := patrol_target - global_position
	to.y = 0.0
	patrol_stuck += delta
	_stuck_check_timer += delta
	if _stuck_check_timer >= 1.6:
		_stuck_check_timer = 0.0
		var moved := Vector2(global_position.x - _last_pos.x, global_position.z - _last_pos.z).length()
		_last_pos = global_position
		if moved < 0.25:
			_try_open_nearby_doors()
			has_target = false
			patrol_wait = 0.05
			return false

	if to.length() < 1.2 or patrol_stuck > 22.0 or (agent.is_navigation_finished() and to.length() < 2.0):
		has_target = false
		patrol_wait = randf_range(patrol_wait_min, patrol_wait_max)
		return false

	var ok := _steer_nav(patrol_target, spd, anim_walk, 0.45, true)
	if not ok:
		has_target = false
		patrol_wait = 0.05
		return false
	return true


func _pick_patrol_target() -> void:
	# Sequential patrol: visit all waypoints in shuffled order -> covers entire school
	if _shuffled_waypoints.is_empty():
		_shuffle_patrol_order()
	if _patrol_visit_index >= _shuffled_waypoints.size():
		_shuffle_patrol_order()

	# Prefer waypoints at least 6m away from current position so Guru leaves spawn/corners
	var attempts := 0
	var p := _shuffled_waypoints[_patrol_visit_index]
	while p.distance_to(global_position) < 6.0 and attempts < _shuffled_waypoints.size():
		_patrol_visit_index = (_patrol_visit_index + 1) % _shuffled_waypoints.size()
		p = _shuffled_waypoints[_patrol_visit_index]
		attempts += 1
	_patrol_visit_index = (_patrol_visit_index + 1) % _shuffled_waypoints.size()

	var nav_map := agent.get_navigation_map()
	var snap_pt := _snap_to_nav(nav_map, p)
	patrol_target = snap_pt
	agent.target_position = snap_pt
	has_target = true
	patrol_stuck = 0.0
	_stuck_check_timer = 0.0
	_move_stuck_timer = 0.0
	_last_pos = global_position
	_move_last_pos = global_position


# =====================================================================
# CATCH PLAYER
# =====================================================================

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
