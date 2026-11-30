class_name LayarTangkap
extends Control

# =====================================================================
# LAYAR SETELAH KETANGKAP: 5 hati, 1 hati redup tiap ketangkap.
# Hati habis -> tulisan beda & progres diulang dari awal.
# Butuh Godot 4.1+ (pakai static var, jadi TIDAK perlu autoload baru).
# =====================================================================

const MAKS_NYAWA := 5
const SCENE_LAYAR := "res://scenes/layar_tangkap.tscn"   # ubah kalau file .tscn dipindah folder
const LOADING_SCENE := "res://scenes/main-menu/loading.tscn"
const LOADING_META_KEY := "loading_target"
const FONT_UTAMA := "res://scenes/main-menu/asset/font/chinese_rocks/chinese rocks rg.otf"
const SFX_SHOCK := "res://assets/sfx/freesound_community-piano-shock-impact-99701.mp3"

static var jumlah_tertangkap := 0
static var scene_kembali := "res://scenes/main-map/main.tscn"   # scene gameplay yang dimuat lagi saat "Lanjut"
static var scene_awal := ""      # kosong = pakai Main Scene dari Project Settings


# Dipanggil dari player.gd setelah ketangkap
static func pindah_ke_layar(tree: SceneTree) -> void:
	var gm := tree.root.get_node_or_null("GameManager")
	if gm != null and "hit_guru_count" in gm:
		var hit := int(gm.get("hit_guru_count"))
		if hit <= 0:
			if gm.has_method("catat_ketangkap_guru"):
				gm.call("catat_ketangkap_guru")
			else:
				gm.hit_guru_count = 1
			hit = int(gm.get("hit_guru_count"))
		jumlah_tertangkap = clampi(hit, 0, MAKS_NYAWA)
	else:
		jumlah_tertangkap = clampi(jumlah_tertangkap + 1, 0, MAKS_NYAWA)

	if tree.current_scene and not tree.current_scene.scene_file_path.is_empty():
		scene_kembali = tree.current_scene.scene_file_path
	tree.change_scene_to_file(SCENE_LAYAR)


static func reset_progress() -> void:
	jumlah_tertangkap = 0
	var tree := Engine.get_main_loop() as SceneTree
	var gm := tree.root.get_node_or_null("GameManager") if tree != null else null
	if gm != null:
		if gm.has_method("reset_status_run"):
			gm.call("reset_status_run")
		elif "hit_guru_count" in gm:
			gm.hit_guru_count = 0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var gm := get_node_or_null("/root/GameManager")
	if gm != null and "hit_guru_count" in gm:
		jumlah_tertangkap = clampi(int(gm.get("hit_guru_count")), 0, MAKS_NYAWA)

	var habis := jumlah_tertangkap >= MAKS_NYAWA
	var sisa := maxi(0, MAKS_NYAWA - jumlah_tertangkap)
	var font_res: Font = load(FONT_UTAMA) if ResourceLoader.exists(FONT_UTAMA) else null

	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.015, 0.02)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var red_overlay := ColorRect.new()
	red_overlay.color = Color(0.45, 0.02, 0.04, 0.25 if not habis else 0.42)
	red_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	red_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(red_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.modulate.a = 0.0
	add_child(center)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	center.add_child(box)

	# judul
	var judul := _buat_label("NYAWA HABIS" if habis else "KAMU TERTANGKAP!", 52, font_res)
	judul.add_theme_color_override("font_color", Color(0.92, 0.14, 0.16) if habis else Color(0.96, 0.9, 0.88))
	box.add_child(judul)

	# 5 hati (dari kanan yang redup duluan)
	var baris := HBoxContainer.new()
	baris.alignment = BoxContainer.ALIGNMENT_CENTER
	baris.add_theme_constant_override("separation", 16)
	box.add_child(baris)
	var lost_heart: Heart = null
	for i in MAKS_NYAWA:
		var is_alive := i < sisa
		var just_lost := (i == sisa) and jumlah_tertangkap > 0
		var heart := Heart.new(is_alive or just_lost)
		baris.add_child(heart)
		if just_lost:
			lost_heart = heart

	# teks sisa kesempatan
	var status_lbl := _buat_label("Sisa Kesempatan: %d / %d" % [sisa, MAKS_NYAWA], 30, font_res)
	status_lbl.add_theme_color_override("font_color", Color(0.95, 0.82, 0.82))
	box.add_child(status_lbl)

	# pesan
	var pesan_teks := "Semua kesempatanmu sudah habis. Kamu tidak bisa kabur lagi..." if habis \
		else "Pak Guru memergokimu! Jangan sampai tertangkap lagi."
	var pesan := _buat_label(pesan_teks, 22, font_res)
	pesan.custom_minimum_size.x = 640
	pesan.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pesan.modulate = Color(1, 1, 1, 0.78)
	box.add_child(pesan)

	# tombol
	var tombol := Button.new()
	tombol.text = "Mulai dari Awal" if habis else "Lanjut"
	tombol.custom_minimum_size = Vector2(260, 56)
	tombol.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if font_res != null:
		tombol.add_theme_font_override("font", font_res)
	tombol.add_theme_font_size_override("font_size", 26)
	tombol.pressed.connect(func() -> void:
		tombol.disabled = true
		_on_tombol_pressed()
	)
	box.add_child(tombol)
	tombol.grab_focus()

	var fade := create_tween()
	fade.tween_property(center, "modulate:a", 1.0, 0.25)
	if lost_heart != null:
		fade.tween_interval(0.1)
		fade.tween_callback(func() -> void:
			lost_heart.padamkan()
			_getar_layar(center, 14.0, 0.35)
			_putar_sfx_shock()
		)

	var red_tw := create_tween().set_loops()
	red_tw.tween_property(red_overlay, "color:a", 0.48 if not habis else 0.62, 0.7)
	red_tw.tween_property(red_overlay, "color:a", 0.22 if not habis else 0.38, 0.7)


func _getar_layar(target: Control, kekuatan: float, durasi: float) -> void:
	var tw := create_tween()
	var langkah := 8
	var jeda := durasi / float(langkah)
	for i in langkah:
		var faktor := 1.0 - (float(i) / float(langkah))
		var offset := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * kekuatan * faktor
		tw.tween_property(target, "position", offset, jeda)
	tw.tween_property(target, "position", Vector2.ZERO, 0.04)


func _putar_sfx_shock() -> void:
	if not ResourceLoader.exists(SFX_SHOCK):
		return
	var p := AudioStreamPlayer.new()
	p.stream = load(SFX_SHOCK)
	p.volume_db = 2.0
	p.pitch_scale = 0.72
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func _buat_label(teks: String, ukuran: int, font_res: Font = null) -> Label:
	var l := Label.new()
	l.text = teks
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font_res != null:
		l.add_theme_font_override("font", font_res)
	l.add_theme_font_size_override("font_size", ukuran)
	return l


func _on_tombol_pressed() -> void:
	var tujuan: String
	if jumlah_tertangkap >= MAKS_NYAWA:
		reset_progress()
		tujuan = scene_awal
		if tujuan == "":
			tujuan = str(ProjectSettings.get_setting("application/run/main_scene"))
	else:
		tujuan = scene_kembali

	var tree := get_tree()
	if ResourceLoader.exists(LOADING_SCENE):
		tree.set_meta(LOADING_META_KEY, tujuan)
		tree.change_scene_to_file(LOADING_SCENE)
	else:
		tree.change_scene_to_file(tujuan)


# Hati digambar pakai kode (tanpa gambar/asset)
class Heart extends Control:
	var menyala := true

	func _init(nyala: bool) -> void:
		menyala = nyala
		custom_minimum_size = Vector2(72, 66)
		pivot_offset = custom_minimum_size * 0.5

	func padamkan() -> void:
		var tw := create_tween()
		tw.tween_property(self, "scale", Vector2(1.22, 1.22), 0.12)
		tw.tween_callback(func() -> void:
			menyala = false
			queue_redraw()
		)
		tw.tween_property(self, "scale", Vector2.ONE, 0.2)

	func _draw() -> void:
		var warna := Color(0.9, 0.1, 0.18) if menyala else Color(0.28, 0.08, 0.1)
		var titik := PackedVector2Array()
		var langkah := 48
		for i in langkah:
			var t := TAU * float(i) / float(langkah)
			var x := 16.0 * pow(sin(t), 3)
			var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
			titik.append(Vector2(x, y - 2.5))
		var skala := minf(size.x / 34.0, size.y / 31.0)
		for i in titik.size():
			titik[i] = size * 0.5 + titik[i] * skala
		draw_colored_polygon(titik, warna)
