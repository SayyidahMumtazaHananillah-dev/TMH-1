extends CharacterBody3D

@export var offset_tangan: Vector3 = Vector3(0.35, -0.32, -0.75) # kanan bawah kamera
@export var rotasi_tangan_deg: Vector3 = Vector3(-15.0, 20.0, -10.0)
@export var gaya_lempar_item: float = 8.0
@export var dorongan_naik_lempar: float = 0.15
@export var durasi_store_kertas: float = 1.0
@export var durasi_matikan_alarm: float = 1.5
@export var speed: float = 4.0
@export var jump_velocity: float = 4.5
@export var mouse_sensitivity: float = 0.003
@export var ray_length: float = 4.0
@export var sprint_speed: float = 5.5
@export var bob_freq_walk: float = 9.0    # kecepatan ayunan saat jalan
@export var bob_freq_sprint: float = 13.0 # kecepatan ayunan saat lari
@export var bob_amp_walk: float = 0.04    # besar ayunan saat jalan
@export var bob_amp_sprint: float = 0.07  # besar ayunan saat lari
@export var max_stamina: float = 100.0
@export var stamina_drain: float = 25.0   # berkurang per detik saat lari
@export var stamina_regen: float = 15.0   # bertambah per detik saat tidak lari
@export var regen_delay: float = 1.0      # jeda sebelum stamina mulai pulih
@export var stamina_bar_width: float = 420.0  # panjang bar stamina
@export var stamina_bar_height: float = 6.0   # tebal bar stamina

@export var game_hud: GameHUD
@export_file("*.tscn") var bad_ending_scene_path: String = "res://scenes/cutscenes/bad_ending.tscn"

@export var sfx_jalan: AudioStream = preload("res://assets/sfx/jalan.mp3")
@export var sfx_sprint: AudioStream = preload("res://assets/sfx/sprint.mp3")

@export var sfx_rolling: AudioStream = preload("res://assets/sfx/rolling_door.mp3")

@export var sfx_pintu_buka: AudioStream = preload("res://assets/sfx/door_open.mp3")
@export var sfx_pintu_tutup: AudioStream = preload("res://assets/sfx/door_closed.mp3")

var langkah_player: AudioStreamPlayer
var pintu_player: AudioStreamPlayer
var rolling_player: AudioStreamPlayer

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

var stamina: float = 0.0
var stamina_habis: bool = false
var regen_timer: float = 0.0
var stamina_root: Control
var stamina_fill: Panel
var stamina_fill_style: StyleBoxFlat

var bob_time: float = 0.0
var camera_base_pos: Vector3 = Vector3.ZERO

# --- SISTEM 1 ITEM DI TANGAN / STORE KERTAS / LEMPAR PHYSICS ---
var item_dipegang: Node3D = null
var _tipe_item_dipegang: String = "" # "kertas", "crowbar", "sapu", "bola", "alarm", "kunci_ruangan", "kunci_resepsionis", "kunci_gerbang"
var _sedang_tahan_store: bool = false
var _timer_store: float = 0.0
var _sedang_tahan_alarm: bool = false
var _timer_alarm: float = 0.0
var _cooldown_aksi_item: float = 0.0
var _preview_kertas_ui: Control = null
var _label_preview_kertas: Label = null

var _hud: GameHUD = null
var _target_f_jenis: String = "" # "" | "paper" | "alarm"

@export var jarak_highlight_item: float = 4.5
var _highlight_material: ShaderMaterial = null
var _highlight_timer: float = 0.0
var _highlighted_meshes: Array[MeshInstance3D] = []
var _item_mesh_cache: Dictionary = {}
var _interact_sphere_shape: SphereShape3D = null

# --- STATUS TERTANGKAP ---
@export var look_at_guru_speed: float = 8.0       # makin besar = makin cepat menoleh ke guru
@export var guru_head_height: float = 1.5         # tinggi titik yang dilihat (kepala guru)
@export var delay_layar_tangkap: float = 2.5   # detik sebelum pindah ke layar hati
@export var jumpscare_fov: float = 34.0
@export var jumpscare_shake_strength: float = 0.09
@export var jumpscare_roll_deg: float = 11.0
var is_caught: bool = false
var guru_penangkap: Node3D = null

var _camera_base_fov: float = 63.4
var _jumpscare_timer: float = 0.0
var _jumpscare_trauma: float = 0.0
var _jumpscare_layer: CanvasLayer = null
var _jumpscare_vignette: ColorRect = null
var _jumpscare_flash: ColorRect = null
var _jumpscare_blackout: ColorRect = null
var _jumpscare_shader_mat: ShaderMaterial = null
var _jumpscare_sfx_impact: AudioStreamPlayer = null
var _jumpscare_sfx_shriek: AudioStreamPlayer = null
var _jumpscare_sfx_sub: AudioStreamPlayer = null
static var _cached_shriek_wav: AudioStreamWAV = null
var _senter_hp_was_visible: bool = false
var _senter_tengah_was_visible: bool = false
var _senter_hp_orig_color: Color = Color.WHITE
var _senter_hp_orig_energy: float = 3.0
var _senter_hp_orig_shadow: bool = true

# ===== CUTSCENE =====
var is_cutscene: bool = false

@onready var camera: Camera3D = $Camera3D
@onready var ray_cast: RayCast3D = $Camera3D/RayCast3D
@onready var senter_hp: SpotLight3D = $Camera3D/senterHp
@onready var senter_tengah: SpotLight3D = $Camera3D/senterTengah
@onready var prompt_label: Label = get_tree().root.find_child("PromptLabel", true, false)


func _ready() -> void:
	Engine.max_fps = 60
	print("ANIM PLAYER: ", find_child("AnimationPlayer", true, false))
	speed = 4.0
	sprint_speed = 6.0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if senter_hp:
		senter_hp.visible = false
	if senter_tengah:
		senter_tengah.visible = false
	if ray_cast:
		ray_cast.position = Vector3.ZERO
		ray_cast.enabled = true
		ray_cast.exclude_parent = true
		ray_cast.add_exception(self)
		ray_cast.hit_from_inside = true
		ray_cast.collide_with_areas = true
		ray_cast.collide_with_bodies = true
		ray_cast.target_position = Vector3(0, 0, -ray_length)
	_interact_sphere_shape = SphereShape3D.new()
	_interact_sphere_shape.radius = 0.35
	stamina = max_stamina
	_buat_audio_langkah()
	if camera:
		camera_base_pos = camera.position
		_camera_base_fov = camera.fov
	_buat_stamina_bar()
	_buat_preview_kertas_ui()
	_setup_hud()
	_buat_highlight_material()
	_setup_jumpscare_fx()
	var siswa_node := find_child("siswa", true, false)
	if siswa_node != null:
		for child in siswa_node.find_children("*", "MeshInstance3D", true, false):
			if child is MeshInstance3D:
				(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _setup_hud() -> void:
	_hud = game_hud
	if _hud == null:
		var hud_node := get_tree().get_first_node_in_group("hud")
		if hud_node is GameHUD:
			_hud = hud_node as GameHUD
	if _hud == null and get_tree().current_scene != null:
		_hud = get_tree().current_scene.find_child("GameHUD", true, false) as GameHUD

	if _hud != null:
		if not _hud.is_in_group("hud"):
			_hud.add_to_group("hud")
		_hud.max_lives = 5
		_hud.max_papers = 5
		_hud.hold_duration = durasi_store_kertas
		if _hud.has_method("sync_from_game_manager"):
			_hud.call("sync_from_game_manager")
		else:
			var sudah_kena := clampi(int(GameManager.get("hit_guru_count")) if "hit_guru_count" in GameManager else 0, 0, 5)
			_hud.set_lives(5 - sudah_kena)
			var jumlah_kertas := clampi(int(GameManager.get("jumlah_soal")) if "jumlah_soal" in GameManager else 0, 0, 5)
			_hud.set_paper_count(jumlah_kertas)
		if not _hud.hold_f_completed.is_connected(_on_hud_hold_f_completed):
			_hud.hold_f_completed.connect(_on_hud_hold_f_completed)


func _buat_highlight_material() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
uniform vec4 rim_color : source_color = vec4(1.0, 0.92, 0.65, 0.32);
uniform float rim_power : hint_range(1.0, 8.0) = 2.6;
void fragment() {
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rim_power);
	ALBEDO = rim_color.rgb;
	ALPHA = fresnel * rim_color.a;
}
"""
	_highlight_material = ShaderMaterial.new()
	_highlight_material.shader = sh


func _update_item_highlight(delta: float) -> void:
	if _highlight_material == null:
		return
	_highlight_timer -= delta
	if _highlight_timer > 0.0:
		return
	_highlight_timer = 0.3

	for mi in _highlighted_meshes:
		if is_instance_valid(mi) and mi.material_overlay == _highlight_material:
			mi.material_overlay = null
	_highlighted_meshes.clear()

	var scene := get_tree().current_scene
	if scene == null:
		return

	var kandidat: Array[Node3D] = []
	var wadah_item := scene.get_node_or_null("item")
	if wadah_item != null:
		for c in wadah_item.get_children():
			if c is Node3D:
				kandidat.append(c as Node3D)

	for grp in ["kertas", "bola", "sapu"]:
		for n in get_tree().get_nodes_in_group(grp):
			if n is Node3D and not kandidat.has(n):
				kandidat.append(n as Node3D)

	for c in scene.get_children():
		if c is Node3D and c.has_method("interact") and not kandidat.has(c):
			var n_low := String(c.name).to_lower()
			if n_low.contains("kertas") or n_low.contains("crowbar") or n_low.contains("sapu") or n_low.contains("bola") or n_low.contains("kunci") or n_low.contains("foto"):
				kandidat.append(c as Node3D)

	var max_dist_sq := jarak_highlight_item * jarak_highlight_item
	for item in kandidat:
		if not is_instance_valid(item) or item == item_dipegang or not item.visible:
			continue
		if global_position.distance_squared_to(item.global_position) <= max_dist_sq:
			var item_id := item.get_instance_id()
			var meshes: Array
			if _item_mesh_cache.has(item_id):
				meshes = _item_mesh_cache[item_id]
			else:
				meshes = []
				for sub in item.find_children("*", "MeshInstance3D", true, false):
					if sub is MeshInstance3D:
						meshes.append(sub)
				_item_mesh_cache[item_id] = meshes
			for sub in meshes:
				if is_instance_valid(sub):
					var mi := sub as MeshInstance3D
					if mi.material_overlay == null:
						mi.material_overlay = _highlight_material
						_highlighted_meshes.append(mi)


func _unhandled_input(event: InputEvent) -> void:
	if is_cutscene:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not is_caught:
		rotate_y(-event.relative.x * mouse_sensitivity)
		if camera:
			camera.rotate_x(-event.relative.y * mouse_sensitivity)
			camera.rotation.x = clamp(camera.rotation.x, deg_to_rad(-80.0), deg_to_rad(80.0))
			camera.rotation.y = 0.0
			camera.rotation.z = 0.0

	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if event is InputEventKey and event.pressed and not event.echo and not is_caught:
		if event.keycode == KEY_E:
			if item_dipegang != null:
				if _sedang_menghadap_target_item():
					_coba_interaksi()
				elif _cooldown_aksi_item <= 0.0:
					_lempar_item_dipegang()
			else:
				_coba_interaksi()


func _is_node_interactable(obj: Object) -> bool:
	var n := obj as Node
	while n != null:
		if n.has_method("interact") or n.name == "rolling":
			return true
		n = n.get_parent()
	return false


func _get_interact_collider() -> Object:
	if ray_cast and ray_cast.is_colliding():
		var direct_hit := ray_cast.get_collider()
		if direct_hit != null and _is_node_interactable(direct_hit):
			return direct_hit

	if camera == null or _interact_sphere_shape == null:
		return null

	var space := get_world_3d().direct_space_state
	var arah := -camera.global_transform.basis.z.normalized()
	var excludes: Array[RID] = [get_rid()]
	if item_dipegang is CollisionObject3D:
		excludes.append((item_dipegang as CollisionObject3D).get_rid())

	var best_obj: Object = null
	var best_score := 9999.0

	for dist in [0.7, 1.35]:
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = _interact_sphere_shape
		query.transform = Transform3D(Basis.IDENTITY, camera.global_position + arah * dist)
		query.exclude = excludes
		query.collide_with_areas = true
		query.collide_with_bodies = true
		var hits := space.intersect_shape(query, 8)
		for h in hits:
			var col: Object = h.get("collider")
			if col == null or col == item_dipegang or not _is_node_interactable(col):
				continue
			if col is Node3D:
				var d := camera.global_position.distance_to((col as Node3D).global_position)
				if d < best_score:
					best_score = d
					best_obj = col
		if best_obj != null:
			break

	return best_obj


func _sedang_menghadap_target_item() -> bool:
	var hit_object: Object = _get_interact_collider()
	if hit_object == null:
		return false

	var target: Node = hit_object as Node
	while target:
		if target.has_method("interact"):
			if _tipe_item_dipegang == "kunci_ruangan":
				if "punya_kunci_ruangan" in GameManager:
					GameManager.punya_kunci_ruangan = true
				return true
			if _tipe_item_dipegang == "kunci_resepsionis":
				if "punya_kunci_resepsionis" in GameManager:
					GameManager.punya_kunci_resepsionis = true
				return true
			if _tipe_item_dipegang == "kunci_gerbang":
				if "punya_kunci_gerbang" in GameManager:
					GameManager.punya_kunci_gerbang = true
				return true
			if _tipe_item_dipegang == "crowbar":
				if "punya_linggis" in GameManager:
					GameManager.punya_linggis = true
				return true
			return false
		target = target.get_parent()

	if _tipe_item_dipegang == "crowbar" and hit_object != null:
		var node_hit := hit_object as Node
		if node_hit and (node_hit.name == "rolling" or (node_hit.get_parent() and node_hit.get_parent().name == "rolling")):
			if "punya_linggis" in GameManager:
				GameManager.punya_linggis = true
			return true

	return false


func _coba_interaksi() -> void:
	var hit_object := _get_interact_collider()
	if hit_object != null:
		var target = hit_object
		var found = false

		while target:
			if target.has_method("interact"):
				var terbuka_sebelum = target.get("sudah_terbuka")
				print("DEBUG INTERACT -> node: ", target.name, " | script: ", target.get_script().resource_path if target.get_script() else "(tanpa script)", " | punya_kunci_gerbang: ", GameManager.punya_kunci_gerbang)
				target.interact()
				_mainkan_suara_pintu(target, terbuka_sebelum)
				found = true
				break
			target = target.get_parent()

		if not found:
			if hit_object.name == "rolling" or (hit_object.get_parent() and hit_object.get_parent().name == "rolling"):
				var pintu_node = hit_object if hit_object.name == "rolling" else hit_object.get_parent()
				if not GameManager.punya_linggis:
					print("🔒 Rolling door terkunci! Butuh crowbar.")
					return
				if pintu_node.get_meta("sudah_terbuka", false):
					return
				pintu_node.set_meta("sudah_terbuka", true)
				if rolling_player and not rolling_player.playing:
					rolling_player.play()
				var tween = create_tween()
				tween.tween_property(pintu_node, "position:y", pintu_node.position.y + 4.0, 1.0)


func _physics_process(delta: float) -> void:
	if is_cutscene:
		return
	if is_caught:
		_proses_tertangkap(delta)
		return

	if item_dipegang != null:
		_proses_aksi_item_dipegang(delta)
	else:
		_sedang_tahan_store = false
		_timer_store = 0.0
		_sedang_tahan_alarm = false
		_timer_alarm = 0.0

	if Input.is_action_just_pressed("senter") and senter_hp:
		var status_baru := not senter_hp.visible
		senter_hp.visible = status_baru
		if senter_tengah:
			senter_tengah.visible = status_baru

	if not is_on_floor():
		velocity.y -= gravity * delta

	if Input.is_action_just_pressed("ui_accept") and is_on_floor():
		velocity.y = jump_velocity

	var input_dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	var current_speed := speed
	var sedang_lari := _update_stamina(delta, direction != Vector3.ZERO)
	if sedang_lari:
		current_speed = sprint_speed

	if direction:
		velocity.x = direction.x * current_speed
		velocity.z = direction.z * current_speed
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)

	_cek_target_interaksi()
	_sinkronkan_hud_prompts()
	_update_item_highlight(delta)
	move_and_slide()
	_update_langkah(sedang_lari)
	_update_bob(delta, sedang_lari)


func _cek_target_interaksi() -> void:
	_target_f_jenis = ""
	var hit_object = _get_interact_collider()
	if hit_object == null:
		if prompt_label:
			prompt_label.visible = false
		return

	var target = hit_object
	var bisa_interaksi = false

	while target:
		if target is Node and _deteksi_jenis_f(target as Node) != "":
			_target_f_jenis = _deteksi_jenis_f(target as Node)
		if target.has_method("interact") or target.name == "rolling":
			bisa_interaksi = true
			break
		target = target.get_parent()

	if prompt_label:
		prompt_label.visible = bisa_interaksi


func _deteksi_jenis_f(node: Node) -> String:
	var n_name := String(node.name).to_lower()
	if n_name.contains("alarm"):
		return "alarm"
	if n_name.contains("kertas") or n_name.contains("soal"):
		return "paper"
	var scr: Script = node.get_script()
	if scr != null:
		var path_lower := scr.resource_path.to_lower()
		if path_lower.contains("alarm"):
			return "alarm"
		if path_lower.contains("kertas"):
			return "paper"
	return ""


func _sinkronkan_hud_prompts() -> void:
	if _hud == null:
		return

	if item_dipegang != null:
		if _tipe_item_dipegang == "kertas":
			_hud.set_prompt_f("paper", "menyimpan kertas")
			_hud.set_prompt_e("membuang barang")
		elif _tipe_item_dipegang == "alarm":
			_hud.set_prompt_f("alarm", "mematikan alarm")
			_hud.set_prompt_e("melempar barang")
		else:
			_hud.set_prompt_f("")
			_hud.set_prompt_e("melempar barang")
	else:
		_hud.set_prompt_e("")
		if _target_f_jenis == "paper":
			_hud.set_prompt_f("paper", "mengambil / menyimpan kertas")
		elif _target_f_jenis == "alarm":
			_hud.set_prompt_f("alarm", "mematikan alarm")
		else:
			_hud.set_prompt_f("")


func _on_hud_hold_f_completed(action_type: String) -> void:
	if action_type == "paper" and item_dipegang != null and _tipe_item_dipegang == "kertas":
		_simpan_kertas_dipegang()
	elif action_type == "alarm":
		_matikan_alarm_aktif()


func _matikan_alarm_aktif() -> void:
	_sedang_tahan_alarm = false
	_timer_alarm = 0.0
	if item_dipegang != null and _tipe_item_dipegang == "alarm":
		var ap := item_dipegang.find_child("AudioStreamPlayer3D", true, false) as AudioStreamPlayer3D
		if ap and ap.playing:
			ap.stop()
		print("🔕 Alarm berhasil dimatikan lewat [F]!")
		if _hud != null:
			_hud.show_paper_notice("Alarm dimatikan")


func bisa_ambil_item() -> bool:
	return item_dipegang == null


func pegang_item(node_item: Node3D, tipe: String) -> bool:
	if item_dipegang != null or node_item == null:
		return false

	item_dipegang = node_item
	_tipe_item_dipegang = tipe
	if ray_cast and node_item is CollisionObject3D:
		ray_cast.add_exception(node_item as CollisionObject3D)
	_sedang_tahan_store = false
	_timer_store = 0.0
	_sedang_tahan_alarm = false
	_timer_alarm = 0.0
	_cooldown_aksi_item = 0.2

	if tipe == "kertas":
		node_item.visible = false
		_tampilkan_kertas_di_layar(true)
		if _hud != null:
			_hud.hold_duration = durasi_store_kertas
			_hud.show_paper_notice("Kertas dikumpulkan")
		print("📄 Memegang kertas | Tahan F (%.1fs) untuk simpan, tekan E untuk buang/lempar." % durasi_store_kertas)
	else:
		_tampilkan_kertas_di_layar(false)
		if node_item.get_parent() != null:
			node_item.get_parent().remove_child(node_item)
		if camera:
			camera.add_child(node_item)
		node_item.position = offset_tangan
		if "rotasi_dipegang_deg" in node_item:
			node_item.rotation_degrees = node_item.get("rotasi_dipegang_deg")
		else:
			node_item.rotation_degrees = rotasi_tangan_deg
		node_item.visible = true
		if tipe == "alarm":
			if _hud != null:
				_hud.hold_duration = durasi_matikan_alarm
			print("🚨 TRAP ALARM menyala! Tahan F (%.1fs) untuk mematikan, tekan E untuk lempar." % durasi_matikan_alarm)
		else:
			print("✋ Memegang '%s' | Tekan E untuk lempar." % tipe)

	_sinkronkan_hud_prompts()
	return true


func _proses_aksi_item_dipegang(delta: float) -> void:
	if _cooldown_aksi_item > 0.0:
		_cooldown_aksi_item -= delta

	if _tipe_item_dipegang == "kertas":
		if Input.is_key_pressed(KEY_F):
			if not _sedang_tahan_store and _hud != null:
				_hud.hold_duration = durasi_store_kertas
				_hud.begin_hold_f("paper")
			_sedang_tahan_store = true
			_timer_store += delta
			var sisa := maxf(0.0, durasi_store_kertas - _timer_store)
			if _label_preview_kertas and _label_preview_kertas.visible:
				_label_preview_kertas.text = "[Tahan F: %.1fs] Simpan  |  [E] Buang" % sisa
			if _timer_store >= durasi_store_kertas:
				_simpan_kertas_dipegang()
		else:
			if _sedang_tahan_store:
				_sedang_tahan_store = false
				_timer_store = 0.0
				if _label_preview_kertas and _label_preview_kertas.visible:
					_label_preview_kertas.text = "[Tahan F: %.1fs] Simpan  |  [E] Buang" % durasi_store_kertas
		return

	if _tipe_item_dipegang == "alarm":
		if Input.is_key_pressed(KEY_F):
			if not _sedang_tahan_alarm and _hud != null:
				_hud.hold_duration = durasi_matikan_alarm
				_hud.begin_hold_f("alarm")
			_sedang_tahan_alarm = true
			_timer_alarm += delta
			if _timer_alarm >= durasi_matikan_alarm:
				_matikan_alarm_aktif()
		else:
			_sedang_tahan_alarm = false
			_timer_alarm = 0.0
		return

	_sedang_tahan_store = false
	_timer_store = 0.0
	_sedang_tahan_alarm = false
	_timer_alarm = 0.0


func _simpan_kertas_dipegang() -> void:
	if item_dipegang == null or _tipe_item_dipegang != "kertas":
		return

	var item := item_dipegang
	item_dipegang = null
	_tipe_item_dipegang = ""
	_sedang_tahan_store = false
	_timer_store = 0.0
	_tampilkan_kertas_di_layar(false)

	if "jumlah_soal" in GameManager:
		GameManager.jumlah_soal = clampi(int(GameManager.jumlah_soal) + 1, 0, 5)
		print("✅ Kertas disimpan! Total soal: ", GameManager.jumlah_soal)
	else:
		print("✅ Kertas disimpan!")

	if _hud != null:
		_hud.play_store_paper_animation()
		_hud.show_paper_notice("Kertas tersimpan")

	if is_instance_valid(item):
		item.queue_free()

	_sinkronkan_hud_prompts()


func _lempar_item_dipegang() -> void:
	if item_dipegang == null:
		return

	var item := item_dipegang
	var tipe := _tipe_item_dipegang
	if ray_cast and item is CollisionObject3D:
		ray_cast.remove_exception(item as CollisionObject3D)
	item_dipegang = null
	_tipe_item_dipegang = ""
	_sedang_tahan_store = false
	_timer_store = 0.0
	_sedang_tahan_alarm = false
	_timer_alarm = 0.0
	_cooldown_aksi_item = 0.25
	_tampilkan_kertas_di_layar(false)

	var parent_dunia: Node = get_tree().current_scene
	if item.get_parent() != null:
		item.get_parent().remove_child(item)
	if parent_dunia and is_instance_valid(item):
		parent_dunia.add_child(item)

	var acuan: Node3D = camera if camera else self
	var arah := -acuan.global_transform.basis.z.normalized()
	var impuls := (arah + Vector3(0, dorongan_naik_lempar, 0)).normalized() * gaya_lempar_item

	if is_instance_valid(item):
		var posisi_awal_cek := global_position + Vector3(0.0, 1.2, 0.0)
		var posisi_tujuan := acuan.global_position + arah * 1.15 + Vector3(0.0, -0.05, 0.0)
		var posisi_spawn := posisi_tujuan

		var space := get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(posisi_awal_cek, posisi_tujuan)
		query.exclude = [self, item]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			posisi_spawn = (hit.position as Vector3) + (hit.normal as Vector3) * 0.2

		item.global_position = posisi_spawn
		item.rotation = Vector3.ZERO
		item.visible = true

		if item.has_method("terima_lemparan"):
			item.terima_lemparan(impuls, self)
		elif item is RigidBody3D:
			var rb := item as RigidBody3D
			rb.freeze = false
			rb.sleeping = false
			rb.linear_velocity = Vector3.ZERO
			rb.angular_velocity = Vector3.ZERO
			rb.apply_central_impulse(impuls)

	print("💨 '%s' dilempar!" % tipe)
	_sinkronkan_hud_prompts()


func _buat_preview_kertas_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)

	_preview_kertas_ui = Control.new()
	_preview_kertas_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_kertas_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_preview_kertas_ui.visible = false
	layer.add_child(_preview_kertas_ui)

	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -220.0
	panel.offset_right = 220.0
	panel.offset_top = -150.0
	panel.offset_bottom = 150.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.95, 0.92, 0.84, 0.96)
	style.border_color = Color(0.25, 0.18, 0.12, 1.0)
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", style)
	_preview_kertas_ui.add_child(panel)

	_label_preview_kertas = Label.new()
	_label_preview_kertas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_preview_kertas.anchor_left = 0.5
	_label_preview_kertas.anchor_right = 0.5
	_label_preview_kertas.anchor_top = 0.5
	_label_preview_kertas.anchor_bottom = 0.5
	_label_preview_kertas.offset_left = -240.0
	_label_preview_kertas.offset_right = 240.0
	_label_preview_kertas.offset_top = 160.0
	_label_preview_kertas.offset_bottom = 205.0
	_label_preview_kertas.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label_preview_kertas.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label_preview_kertas.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95, 1.0))
	_label_preview_kertas.text = "[Tahan F: %.1fs] Simpan  |  [E] Buang" % durasi_store_kertas
	_preview_kertas_ui.add_child(_label_preview_kertas)


func _tampilkan_kertas_di_layar(tampil: bool) -> void:
	if _preview_kertas_ui:
		_preview_kertas_ui.visible = tampil
	if _label_preview_kertas and tampil:
		_label_preview_kertas.text = "[Tahan F: %.1fs] Simpan  |  [E] Buang" % durasi_store_kertas


func _buat_stamina_bar() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	stamina_root = Control.new()
	stamina_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamina_root.anchor_left = 0.5
	stamina_root.anchor_right = 0.5
	stamina_root.anchor_top = 1.0
	stamina_root.anchor_bottom = 1.0
	stamina_root.offset_left = -stamina_bar_width * 0.5
	stamina_root.offset_right = stamina_bar_width * 0.5
	stamina_root.offset_bottom = -36.0
	stamina_root.offset_top = -36.0 - stamina_bar_height
	stamina_root.modulate.a = 0.0
	layer.add_child(stamina_root)

	var radius := int(stamina_bar_height * 0.5)

	var bg := Panel.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = Color(0, 0, 0, 0.5)
	bg_style.set_corner_radius_all(radius)
	bg.add_theme_stylebox_override("panel", bg_style)
	stamina_root.add_child(bg)

	stamina_fill = Panel.new()
	stamina_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamina_fill_style = StyleBoxFlat.new()
	stamina_fill_style.bg_color = Color(0.95, 0.95, 0.95)
	stamina_fill_style.set_corner_radius_all(radius)
	stamina_fill.add_theme_stylebox_override("panel", stamina_fill_style)
	stamina_root.add_child(stamina_fill)

	_update_stamina_ui(0.0, false)


func _update_stamina_ui(delta: float, sedang_lari: bool) -> void:
	if not stamina_root or not stamina_fill:
		return

	var ratio := clampf(stamina / max_stamina, 0.0, 1.0)
	var w := stamina_bar_width * ratio
	stamina_fill.visible = w >= 1.0
	stamina_fill.size = Vector2(w, stamina_bar_height)
	stamina_fill.position = Vector2((stamina_bar_width - w) * 0.5, 0.0)

	if stamina_habis:
		stamina_fill_style.bg_color = Color(0.9, 0.2, 0.2)
	elif ratio < 0.3:
		stamina_fill_style.bg_color = Color(1.0, 0.65, 0.2)
	else:
		stamina_fill_style.bg_color = Color(0.95, 0.95, 0.95)

	var tampil := ratio < 0.999 or sedang_lari
	var target_alpha := 1.0 if tampil else 0.0
	var kecepatan_fade := 8.0 if tampil else 1.5
	stamina_root.modulate.a = move_toward(stamina_root.modulate.a, target_alpha, kecepatan_fade * delta)


func _update_stamina(delta: float, bergerak: bool) -> bool:
	var ingin_lari := Input.is_key_pressed(KEY_SHIFT) and bergerak and not stamina_habis
	var sedang_lari := false

	if ingin_lari and stamina > 0.0:
		sedang_lari = true
		stamina -= stamina_drain * delta
		regen_timer = regen_delay
		if stamina <= 0.0:
			stamina = 0.0
			stamina_habis = true
	else:
		if regen_timer > 0.0:
			regen_timer -= delta
		else:
			stamina = min(stamina + stamina_regen * delta, max_stamina)
		if stamina_habis and stamina >= max_stamina * 0.2:
			stamina_habis = false

	_update_stamina_ui(delta, sedang_lari)
	return sedang_lari


func _update_bob(delta: float, sedang_lari: bool) -> void:
	if not camera:
		return

	var kecepatan_datar := Vector2(velocity.x, velocity.z).length()
	var bergerak := is_on_floor() and kecepatan_datar > 0.1

	if bergerak:
		var freq := bob_freq_sprint if sedang_lari else bob_freq_walk
		var amp := bob_amp_sprint if sedang_lari else bob_amp_walk
		bob_time += delta * freq
		camera.position.y = camera_base_pos.y + sin(bob_time) * amp
		camera.position.x = camera_base_pos.x + cos(bob_time * 0.5) * amp * 0.5
	else:
		bob_time = 0.0
		camera.position = camera.position.lerp(camera_base_pos, 10.0 * delta)


func _buat_audio_langkah() -> void:
	if sfx_jalan is AudioStreamMP3:
		sfx_jalan.loop = true
	if sfx_sprint is AudioStreamMP3:
		sfx_sprint.loop = true
	langkah_player = AudioStreamPlayer.new()
	add_child(langkah_player)
	rolling_player = AudioStreamPlayer.new()
	rolling_player.stream = sfx_rolling
	add_child(rolling_player)
	pintu_player = AudioStreamPlayer.new()
	add_child(pintu_player)


func _update_langkah(sedang_lari: bool) -> void:
	var kecepatan_datar := Vector2(velocity.x, velocity.z).length()
	var bergerak := is_on_floor() and kecepatan_datar > 0.1

	if not bergerak:
		if langkah_player.playing:
			langkah_player.stop()
		return

	var stream_target: AudioStream = sfx_sprint if sedang_lari else sfx_jalan
	if langkah_player.stream != stream_target or not langkah_player.playing:
		langkah_player.stream = stream_target
		langkah_player.play()


func _mainkan_suara_pintu(target: Object, terbuka_sebelum) -> void:
	if terbuka_sebelum == null:
		print("Interaksi dengan ", target, " (tidak punya sudah_terbuka, tanpa suara pintu)")
		return
	var terbuka_sesudah = target.get("sudah_terbuka")
	if terbuka_sebelum and terbuka_sesudah:
		return
	if terbuka_sesudah:
		pintu_player.stream = sfx_pintu_buka
		print("Suara pintu: buka")
	elif terbuka_sebelum:
		pintu_player.stream = sfx_pintu_tutup
		print("Suara pintu: tutup")
	else:
		pintu_player.stream = sfx_pintu_tutup
		print("Suara pintu: terkunci")
	pintu_player.play()


func tertangkap(guru: Node3D) -> void:
	if is_caught:
		return
	is_caught = true
	guru_penangkap = guru
	velocity = Vector3.ZERO
	stamina_habis = false
	if langkah_player and langkah_player.playing:
		langkah_player.stop()

	var kena := clampi(int(GameManager.hit_guru_count) if "hit_guru_count" in GameManager else 1, 0, 5)
	var sisa := maxi(0, 5 - kena)

	if _hud != null:
		_hud.set_lives(sisa)
		if _hud.has_method("sync_from_game_manager"):
			_hud.call("sync_from_game_manager")
		if _hud.has_method("set_caught_hud_state"):
			_hud.call("set_caught_hud_state", true)

	if stamina_root and stamina_root.get_parent():
		stamina_root.get_parent().visible = false
	if prompt_label:
		prompt_label.visible = false

	print("Player ketangkap oleh: ", guru.name, " | Sisa kesempatan: ", sisa)
	_mulai_jumpscare()
	_ke_layar_tangkap()


func _ke_layar_tangkap() -> void:
	await get_tree().create_timer(delay_layar_tangkap).timeout
	var total_gagal := int(GameManager.get("hit_guru_count")) if "hit_guru_count" in GameManager else 0
	if total_gagal >= 5 and not bad_ending_scene_path.is_empty() and ResourceLoader.exists(bad_ending_scene_path):
		if GameManager.has_method("reset_status_run"):
			GameManager.reset_status_run()
		elif "hit_guru_count" in GameManager:
			GameManager.hit_guru_count = 0
		get_tree().change_scene_to_file(bad_ending_scene_path)
		return
	LayarTangkap.pindah_ke_layar(get_tree())


func bebas() -> void:
	is_caught = false
	guru_penangkap = null
	_hentikan_jumpscare()
	_set_hud_visible(true)


func _set_hud_visible(tampil: bool) -> void:
	if stamina_root and stamina_root.get_parent():
		stamina_root.get_parent().visible = tampil
	if _hud != null:
		_hud.visible = true
		if tampil and _hud.has_method("sync_from_game_manager"):
			_hud.call("sync_from_game_manager")
		if _hud.has_method("set_caught_hud_state"):
			_hud.call("set_caught_hud_state", not tampil)
	if prompt_label and not tampil:
		prompt_label.visible = false
	for n in get_tree().get_nodes_in_group("hud"):
		if n == _hud:
			continue
		if "visible" in n:
			n.visible = tampil


func _proses_tertangkap(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0
	move_and_slide()

	if langkah_player and langkah_player.playing:
		langkah_player.stop()
	if prompt_label:
		prompt_label.visible = false

	_jumpscare_timer += delta
	_jumpscare_trauma = maxf(0.0, _jumpscare_trauma - delta * 0.52)
	var shake_mag := _jumpscare_trauma * _jumpscare_trauma

	if _jumpscare_shader_mat != null:
		_jumpscare_shader_mat.set_shader_parameter("intensity", clampf(_jumpscare_trauma + 0.25, 0.0, 1.2))

	if senter_hp != null:
		senter_hp.visible = true
		if _jumpscare_timer < 0.9:
			var strobe_on := fmod(_jumpscare_timer * 8.0, 2.0) < 1.35
			senter_hp.light_energy = 7.5 if strobe_on else 1.2
			senter_hp.light_color = Color(1.0, 0.25, 0.2) if fmod(_jumpscare_timer * 6.0, 2.0) < 1.0 else Color(0.95, 0.95, 1.0)
		else:
			senter_hp.light_energy = 4.5
			senter_hp.light_color = Color(1.0, 0.35, 0.3)

	if camera != null:
		var lunge_offset := Vector3(0.0, 0.0, -0.16 * minf(_jumpscare_timer * 6.0, 1.0))
		var pos_jitter := Vector3(
			randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0),
			randf_range(-0.5, 0.5)
		) * (jumpscare_shake_strength * shake_mag)
		camera.position = camera_base_pos + lunge_offset + pos_jitter

	if guru_penangkap == null or not is_instance_valid(guru_penangkap) or camera == null:
		return

	var titik_lihat := guru_penangkap.global_position + Vector3(0, guru_head_height, 0)
	var arah := titik_lihat - camera.global_position
	var jarak_datar := Vector2(arah.x, arah.z).length()
	if jarak_datar < 0.001:
		return

	var whip_speed := look_at_guru_speed * 3.0
	var t := clampf(whip_speed * delta, 0.0, 1.0)
	var yaw_target := atan2(-arah.x, -arah.z)
	rotation.y = lerp_angle(rotation.y, yaw_target, t)

	var pitch_target := clampf(atan2(arah.y, jarak_datar), deg_to_rad(-80.0), deg_to_rad(80.0))
	var pitch_jitter := randf_range(-0.04, 0.04) * shake_mag
	camera.rotation.x = lerpf(camera.rotation.x, pitch_target, t) + pitch_jitter
	camera.rotation.y = randf_range(-0.035, 0.035) * shake_mag
	camera.rotation.z = deg_to_rad(randf_range(-jumpscare_roll_deg, jumpscare_roll_deg) * shake_mag)


func _setup_jumpscare_fx() -> void:
	_jumpscare_layer = CanvasLayer.new()
	_jumpscare_layer.name = "JumpscareFXLayer"
	_jumpscare_layer.layer = 50
	_jumpscare_layer.visible = false
	add_child(_jumpscare_layer)

	var root_ctrl := Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_jumpscare_layer.add_child(root_ctrl)

	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float intensity : hint_range(0.0, 1.5) = 0.8;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	vec2 uv = UV;
	vec2 centered = uv - vec2(0.5);
	float dist = length(centered) * 1.414;
	float vig = smoothstep(0.28, 1.05, dist);
	float pulse = 0.85 + 0.15 * sin(TIME * 26.0);
	float noise = hash(vec2(floor(uv.x * 260.0), floor(uv.y * 160.0)) + TIME * 31.0);
	float scan = step(0.92, hash(vec2(floor(uv.y * 90.0), floor(TIME * 40.0))));
	float alpha = clamp(vig * (0.45 + 0.42 * intensity) * pulse + noise * 0.16 * intensity + scan * 0.18 * intensity, 0.0, 0.92);
	vec3 col = mix(vec3(0.45, 0.0, 0.02), vec3(0.04, 0.0, 0.0), vig * 0.65);
	col += vec3(0.8, 0.05, 0.05) * scan * 0.35;
	COLOR = vec4(col, alpha);
}
"""
	_jumpscare_shader_mat = ShaderMaterial.new()
	_jumpscare_shader_mat.shader = sh

	_jumpscare_vignette = ColorRect.new()
	_jumpscare_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_jumpscare_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_jumpscare_vignette.material = _jumpscare_shader_mat
	root_ctrl.add_child(_jumpscare_vignette)

	_jumpscare_flash = ColorRect.new()
	_jumpscare_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_jumpscare_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_jumpscare_flash.color = Color(1.0, 1.0, 1.0, 0.0)
	root_ctrl.add_child(_jumpscare_flash)

	_jumpscare_blackout = ColorRect.new()
	_jumpscare_blackout.set_anchors_preset(Control.PRESET_FULL_RECT)
	_jumpscare_blackout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_jumpscare_blackout.color = Color(0.0, 0.0, 0.0, 0.0)
	root_ctrl.add_child(_jumpscare_blackout)

	_jumpscare_sfx_impact = AudioStreamPlayer.new()
	_jumpscare_sfx_impact.name = "JumpscareImpactSFX"
	_jumpscare_sfx_impact.stream = preload("res://assets/sfx/freesound_community-piano-shock-impact-99701.mp3")
	_jumpscare_sfx_impact.volume_db = 8.0
	add_child(_jumpscare_sfx_impact)

	_jumpscare_sfx_sub = AudioStreamPlayer.new()
	_jumpscare_sfx_sub.name = "JumpscareSubSFX"
	_jumpscare_sfx_sub.stream = preload("res://assets/sfx/universfield-appearance-017-131801.mp3")
	_jumpscare_sfx_sub.volume_db = 6.0
	_jumpscare_sfx_sub.pitch_scale = 0.8
	add_child(_jumpscare_sfx_sub)

	_jumpscare_sfx_shriek = AudioStreamPlayer.new()
	_jumpscare_sfx_shriek.name = "JumpscareShriekSFX"
	# Defer heavy audio generation to avoid FPS spike during loading
	call_deferred("_generate_shriek_deferred")
	_jumpscare_sfx_shriek.volume_db = 5.0
	add_child(_jumpscare_sfx_shriek)


func _generate_shriek_deferred() -> void:
	if _jumpscare_sfx_shriek != null:
		_jumpscare_sfx_shriek.stream = _buat_sfx_jumpscare_shriek()


func _buat_sfx_jumpscare_shriek() -> AudioStreamWAV:
	if _cached_shriek_wav != null:
		return _cached_shriek_wav

	var mix_rate := 16000
	var duration := 1.1
	var sample_count := int(mix_rate * duration)
	var data := PackedByteArray()
	data.resize(sample_count * 2)

	var phase1 := 0.0
	var phase2 := 0.0
	var phase3 := 0.0
	var sub_phase := 0.0

	for i in sample_count:
		var t := float(i) / float(mix_rate)
		var env := 1.0
		if t < 0.015:
			env = t / 0.015
		else:
			env = exp(-2.1 * (t - 0.015))

		# Sub-bass slam sweep (120 Hz -> 36 Hz)
		var sub_freq := lerpf(120.0, 36.0, clampf(t / 0.25, 0.0, 1.0))
		sub_phase += TAU * sub_freq / float(mix_rate)
		var sub := sin(sub_phase) * exp(-5.0 * t) * 0.95

		# Dissonant horror shriek with harsh FM wobble
		var vib := sin(TAU * 28.0 * t) * 45.0
		phase1 += TAU * (740.0 + vib) / float(mix_rate)
		phase2 += TAU * (788.0 - vib * 0.7) / float(mix_rate)
		phase3 += TAU * (1495.0 + vib * 1.4) / float(mix_rate)

		var screech := sin(phase1) * 0.45 + sin(phase2) * 0.45 + sin(phase3) * 0.35
		# Hard clip distortion for raw horror sting
		screech = clampf(screech * 2.4, -0.85, 0.85)
		var grit := randf_range(-1.0, 1.0) * 0.38 * exp(-1.6 * t)

		var mixed := clampf((sub + screech * 0.65 + grit) * env, -0.98, 0.98)
		var pcm := int(mixed * 32767.0)
		data.encode_s16(i * 2, pcm)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	_cached_shriek_wav = wav
	return wav


func warmup_for_gameplay() -> void:
	if _jumpscare_sfx_shriek != null and _jumpscare_sfx_shriek.stream == null:
		_jumpscare_sfx_shriek.stream = _buat_sfx_jumpscare_shriek()

	var hp_vis := false
	var hp_energy := 3.0
	if senter_hp != null:
		hp_vis = senter_hp.visible
		hp_energy = senter_hp.light_energy
		senter_hp.light_energy = 0.001
		senter_hp.visible = true

	var tengah_vis := false
	var tengah_energy := 3.0
	if senter_tengah != null:
		tengah_vis = senter_tengah.visible
		tengah_energy = senter_tengah.light_energy
		senter_tengah.light_energy = 0.001
		senter_tengah.visible = true

	var vig_alpha := 1.0
	if _jumpscare_layer != null:
		if _jumpscare_vignette != null:
			vig_alpha = _jumpscare_vignette.modulate.a
			_jumpscare_vignette.modulate.a = 0.004
		if _jumpscare_flash != null:
			_jumpscare_flash.color.a = 0.0
		if _jumpscare_blackout != null:
			_jumpscare_blackout.color.a = 0.0
		if _jumpscare_shader_mat != null:
			_jumpscare_shader_mat.set_shader_parameter("intensity", 0.05)
		_jumpscare_layer.visible = true

	await get_tree().process_frame
	await get_tree().process_frame

	if _jumpscare_layer != null:
		_jumpscare_layer.visible = false
		if _jumpscare_vignette != null:
			_jumpscare_vignette.modulate.a = vig_alpha
	if senter_hp != null and is_instance_valid(senter_hp):
		senter_hp.visible = hp_vis
		senter_hp.light_energy = hp_energy
	if senter_tengah != null and is_instance_valid(senter_tengah):
		senter_tengah.visible = tengah_vis


func _mulai_jumpscare() -> void:
	_jumpscare_timer = 0.0
	_jumpscare_trauma = 1.0

	if _jumpscare_layer != null:
		_jumpscare_layer.visible = true
	if _jumpscare_blackout != null:
		_jumpscare_blackout.color = Color(0.0, 0.0, 0.0, 0.0)
	if _jumpscare_flash != null:
		_jumpscare_flash.color = Color(1.0, 1.0, 1.0, 0.95)
		var flash_tw := create_tween()
		flash_tw.tween_property(_jumpscare_flash, "color", Color(0.95, 0.05, 0.05, 0.7), 0.06)
		flash_tw.tween_property(_jumpscare_flash, "color", Color(1.0, 1.0, 1.0, 0.5), 0.04)
		flash_tw.tween_property(_jumpscare_flash, "color", Color(0.75, 0.0, 0.0, 0.0), 0.28)

	if _jumpscare_blackout != null and delay_layar_tangkap > 0.25:
		var black_tw := create_tween()
		black_tw.tween_interval(maxf(0.1, delay_layar_tangkap - 0.14))
		black_tw.tween_property(_jumpscare_blackout, "color", Color(0.0, 0.0, 0.0, 1.0), 0.12)

	if senter_hp != null:
		_senter_hp_was_visible = senter_hp.visible
		_senter_hp_orig_color = senter_hp.light_color
		_senter_hp_orig_energy = senter_hp.light_energy
		_senter_hp_orig_shadow = senter_hp.shadow_enabled
		senter_hp.shadow_enabled = false
		senter_hp.visible = true
	if senter_tengah != null:
		_senter_tengah_was_visible = senter_tengah.visible
		senter_tengah.visible = true

	if camera != null:
		var fov_tw := create_tween()
		fov_tw.tween_property(camera, "fov", jumpscare_fov, 0.11).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	if _jumpscare_sfx_impact != null:
		_jumpscare_sfx_impact.play()
	if _jumpscare_sfx_sub != null:
		_jumpscare_sfx_sub.play()
	if _jumpscare_sfx_shriek != null:
		_jumpscare_sfx_shriek.play()


func _hentikan_jumpscare() -> void:
	_jumpscare_trauma = 0.0
	_jumpscare_timer = 0.0
	if _jumpscare_layer != null:
		_jumpscare_layer.visible = false
	if camera != null:
		camera.fov = _camera_base_fov
		camera.position = camera_base_pos
		camera.rotation.z = 0.0
	if senter_hp != null:
		senter_hp.shadow_enabled = _senter_hp_orig_shadow
		senter_hp.visible = _senter_hp_was_visible
		senter_hp.light_color = _senter_hp_orig_color
		senter_hp.light_energy = _senter_hp_orig_energy
	if senter_tengah != null:
		senter_tengah.visible = _senter_tengah_was_visible
	for p in [_jumpscare_sfx_impact, _jumpscare_sfx_sub, _jumpscare_sfx_shriek]:
		if p != null and p.playing:
			p.stop()


# =====================================================================
# ANIMASI JALAN / LARI MODEL SISWA
# =====================================================================
@export var anim_walk_base_speed: float = 2.2
@export var anim_run_base_speed: float = 3.7
@export var anim_speed_scale_max: float = 1.8

var _anim_player: AnimationPlayer = null
var _anim_idle: StringName = &""
var _anim_walk: StringName = &""
var _anim_run: StringName = &""
var _anim_current: StringName = &""
var _anim_ready: bool = false


func _process(_delta: float) -> void:
	if is_cutscene:
		return
	if not _anim_ready:
		_setup_animation()
		return

	if not is_on_floor():
		return

	var kecepatan := Vector2(velocity.x, velocity.z).length()
	var batas_lari := (speed + sprint_speed) * 0.5

	if kecepatan < 0.1:
		_play_anim(_anim_idle, 1.0)
	elif kecepatan >= batas_lari:
		_play_anim(_anim_run, clampf(kecepatan / anim_run_base_speed, 0.8, anim_speed_scale_max))
	else:
		_play_anim(_anim_walk, clampf(kecepatan / anim_walk_base_speed, 0.8, anim_speed_scale_max))


func _setup_animation() -> void:
	_anim_player = find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim_player == null:
		return
	_anim_idle = _find_anim("idle")
	_anim_walk = _find_anim("walk")
	_anim_run = _find_anim("run")
	for a in [_anim_idle, _anim_walk, _anim_run]:
		if a != &"":
			_anim_player.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	_anim_ready = true


func _find_anim(keyword: String) -> StringName:
	for a in _anim_player.get_animation_list():
		if String(a).contains(keyword):
			return a
	push_warning("Animasi '%s' tidak ditemukan di AnimationPlayer" % keyword)
	return &""


func _play_anim(anim_name: StringName, speed_scale: float) -> void:
	if anim_name == &"":
		return
	if _anim_current != anim_name:
		_anim_current = anim_name
		_anim_player.play(anim_name, 0.2)
	_anim_player.speed_scale = speed_scale


func mulai_cutscene() -> void:
	is_cutscene = true
	velocity = Vector3.ZERO
	if langkah_player and langkah_player.playing:
		langkah_player.stop()
	_set_hud_visible(false)


func selesai_cutscene() -> void:
	is_cutscene = false
	_set_hud_visible(true)
	camera.make_current()
