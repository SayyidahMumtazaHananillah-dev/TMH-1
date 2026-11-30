extends RigidBody3D

@export var gaya_lempar: float = 7.5
@export var dorongan_naik: float = 0.08
@export var cooldown_suara: float = 0.6
@export var cooldown_ambil: float = 0.4

var _sedang_dipegang: bool = false
var _sudah_dilempar: bool = false
var _cooldown_suara_timer: float = 0.0
var _cooldown_ambil_timer: float = 0.0
var _pemegang: Node3D = null
var _throw_sfx_player: AudioStreamPlayer3D = null
var _bounce_sfx_player: AudioStreamPlayer3D = null

func _ready() -> void:
	if not is_in_group("bola"):
		add_to_group("bola")
	contact_monitor = true
	max_contacts_reported = max(max_contacts_reported, 4)
	continuous_cd = true
	if linear_damp < 0.15:
		linear_damp = 0.25
	if angular_damp < 0.2:
		angular_damp = 0.35
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	_setup_audio()

func _physics_process(delta: float) -> void:
	if _cooldown_suara_timer > 0.0:
		_cooldown_suara_timer -= delta
	if _cooldown_ambil_timer > 0.0:
		_cooldown_ambil_timer -= delta

	if _sedang_dipegang and is_instance_valid(_pemegang):
		var cam: Camera3D = _pemegang.get_node_or_null("Camera3D")
		var acuan: Node3D = cam if cam else _pemegang
		var arah := -acuan.global_transform.basis.z.normalized()
		var jarak := 1.1

		var space := get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(acuan.global_position, acuan.global_position + arah * jarak)
		query.exclude = [self, _pemegang]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			jarak = clampf(acuan.global_position.distance_to(hit.position as Vector3) - 0.22, 0.2, 1.1)

		global_position = acuan.global_position + (arah * jarak) + Vector3(0, -0.05, 0)
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO

func interact() -> void:
	if _sedang_dipegang or _cooldown_ambil_timer > 0.0:
		return

	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		push_warning("Bola: node dalam group 'player' tidak ditemukan!")
		return

	if player.has_method("bisa_ambil_item") and not player.bisa_ambil_item():
		print("⚠️ Kamu cuma bisa megang 1 item! Tahan F (1s) buat simpan atau E buat buang.")
		return

	_pemegang = player
	_sedang_dipegang = true
	_sudah_dilempar = false
	freeze = true
	sleeping = false
	_set_collision_aktif(false)
	print("⚽ Bola diambil! Tekan E lagi untuk melempar.")

func _unhandled_input(event: InputEvent) -> void:
	if not _sedang_dipegang:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		_lempar_bola()

func _lempar_bola() -> void:
	if not _sedang_dipegang:
		return

	_sedang_dipegang = false
	_sudah_dilempar = true
	_cooldown_suara_timer = 0.2
	_cooldown_ambil_timer = cooldown_ambil

	var arah := -global_transform.basis.z.normalized()
	var posisi_spawn := global_position
	var arah_lempar := arah

	if is_instance_valid(_pemegang):
		var cam: Camera3D = _pemegang.get_node_or_null("Camera3D")
		var acuan: Node3D = cam if cam else _pemegang
		arah = -acuan.global_transform.basis.z.normalized()
		arah_lempar = arah

		var jarak_spawn := 1.35
		var space := get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(acuan.global_position, acuan.global_position + arah * jarak_spawn)
		query.exclude = [self, _pemegang]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var normal := hit.normal as Vector3
			posisi_spawn = (hit.position as Vector3) + normal * 0.25 + Vector3(0, 0.05, 0)
			# Arahkan lemparan menjauh/menyamping dari dinding supaya tidak menempel/terjepit
			arah_lempar = (arah + normal * 0.5).normalized()
		else:
			posisi_spawn = acuan.global_position + (arah * jarak_spawn) + Vector3(0, 0.05, 0)

	global_position = posisi_spawn
	_set_collision_aktif(true)
	freeze = false
	sleeping = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO

	var vektor_lempar := (arah_lempar + Vector3(0, dorongan_naik, 0)).normalized() * gaya_lempar
	apply_central_impulse(vektor_lempar)
	if _throw_sfx_player != null:
		_throw_sfx_player.play()
	print("💨 Bola dilempar pelan!")

func _on_body_entered(body: Node) -> void:
	if not _sudah_dilempar or _cooldown_suara_timer > 0.0:
		return
	if body == _pemegang:
		return

	_cooldown_suara_timer = cooldown_suara
	if _bounce_sfx_player != null:
		_bounce_sfx_player.play()
	print("🔊 BUK! Bola memantul di lantai, menarik perhatian guru!")
	var guru := get_tree().get_first_node_in_group("guru")
	if guru:
		if guru.has_method("selidiki_suara"):
			guru.selidiki_suara(global_position)
		elif guru.has_method("dengar_alarm"):
			guru.dengar_alarm(global_position)


func _set_collision_aktif(aktif: bool) -> void:
	for child in find_children("*", "CollisionShape3D", true, false):
		(child as CollisionShape3D).disabled = not aktif


func _setup_audio() -> void:
	_throw_sfx_player = AudioStreamPlayer3D.new()
	_throw_sfx_player.name = "BolaThrowSFX"
	_throw_sfx_player.stream = _buat_sfx_lempar()
	_throw_sfx_player.max_distance = 16.0
	_throw_sfx_player.volume_db = 2.0
	add_child(_throw_sfx_player)

	_bounce_sfx_player = AudioStreamPlayer3D.new()
	_bounce_sfx_player.name = "BolaBounceSFX"
	_bounce_sfx_player.stream = _buat_sfx_pantul()
	_bounce_sfx_player.max_distance = 22.0
	_bounce_sfx_player.volume_db = 3.0
	add_child(_bounce_sfx_player)


func _buat_sfx_lempar() -> AudioStreamWAV:
	var mix_rate := 22050
	var duration := 0.22
	var sample_count := int(mix_rate * duration)
	var data := PackedByteArray()
	data.resize(sample_count * 2)

	var lp := 0.0
	for i in sample_count:
		var t := float(i) / float(mix_rate)
		var env := sin(PI * clampf(t / duration, 0.0, 1.0))
		var noise := randf_range(-1.0, 1.0)
		var cutoff := lerpf(0.08, 0.35, sin(PI * clampf(t / duration, 0.0, 1.0)))
		lp = lerpf(lp, noise, cutoff)
		var whoosh := lp * env * 0.85
		data.encode_s16(i * 2, int(clampf(whoosh, -0.95, 0.95) * 32767.0))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav


func _buat_sfx_pantul() -> AudioStreamWAV:
	var mix_rate := 22050
	var duration := 0.16
	var sample_count := int(mix_rate * duration)
	var data := PackedByteArray()
	data.resize(sample_count * 2)

	var phase := 0.0
	for i in sample_count:
		var t := float(i) / float(mix_rate)
		var freq := lerpf(165.0, 62.0, clampf(t / duration, 0.0, 1.0))
		phase += TAU * freq / float(mix_rate)
		var env := exp(-22.0 * t)
		var thud := sin(phase) * env * 0.9
		data.encode_s16(i * 2, int(clampf(thud, -0.95, 0.95) * 32767.0))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav
