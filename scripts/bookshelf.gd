extends Node3D

@export_range(0.0, 1.0) var peluang_buku_jatuh: float = 0.18

# Path scene kunci resepsionis. Berlaku untuk SEMUA rak buku sekaligus.
# Ganti kalau path-nya beda: klik kanan file kunci_resepsionis.tscn di FileSystem -> Copy Path
const PATH_KUNCI_RESEPSIONIS := "res://scenes/kunci_resepsionis.tscn"

# Opsional: kalau diisi di Inspector, ini dipakai lebih dulu daripada path di atas
@export var kunci_scene: PackedScene

var antrean_isi: Array[String] = []
var sudah_diperiksa: bool = false

func interact() -> void:
	# Cek kejadian buku jatuh dengan peluang kecil
	if randf() < peluang_buku_jatuh:
		print("📚 BRUK! Tumpukan buku jatuh berisik, guru dengar suaranya!")
		_panggil_guru()

	if not antrean_isi.is_empty():
		var item: String = antrean_isi.pop_front()
		match item:
			"kunci_resepsionis":
				GameManager.punya_kunci_resepsionis = true
				_munculkan_kunci()
				print("🗝️ Kamu menemukan KUNCI RESEPSIONIS di sela rak buku!")
			"kertas_soal":
				GameManager.jumlah_soal += 1
				print("📄 Dapat KERTAS SOAL dari rak buku! (" + str(GameManager.jumlah_soal) + "/5)")
		return

	if sudah_diperiksa:
		print("📚 Rak buku ini sudah diperiksa, tidak ada apa-apa lagi.")
	else:
		sudah_diperiksa = true
		print("📚 Cuma deretan buku pelajaran lama.")

func _panggil_guru() -> void:
	var guru = get_tree().get_first_node_in_group("guru")
	if guru and guru.has_method("dengar_alarm"):
		guru.dengar_alarm(global_position)

# memunculkan bentuk kunci resepsionis lalu langsung dipegang pemain
func _munculkan_kunci() -> void:
	var kunci: Node3D = null
	var scene_kunci: PackedScene = kunci_scene

	if scene_kunci == null and ResourceLoader.exists(PATH_KUNCI_RESEPSIONIS):
		scene_kunci = load(PATH_KUNCI_RESEPSIONIS) as PackedScene

	if scene_kunci != null:
		kunci = scene_kunci.instantiate() as Node3D
		get_tree().current_scene.add_child(kunci)
		kunci.global_position = global_position + Vector3(0.0, 1.0, 0.0)
	else:
		# cadangan terakhir: cari node kunci yang sudah ada di scene
		kunci = get_tree().current_scene.find_child("*unci*esepsionis*", true, false) as Node3D

	if kunci == null:
		print("❌ [Rak buku] Scene kunci resepsionis TIDAK KETEMU. Cek PATH_KUNCI_RESEPSIONIS: ", PATH_KUNCI_RESEPSIONIS)
		return

	kunci.visible = true
	print("🗝️ [Rak buku] Kunci dimunculkan: ", kunci.name, " | scale: ", kunci.scale)

	# interact() milik kunci_resepsionis.gd yang memasukkannya ke tangan pemain
	if kunci.has_method("interact"):
		kunci.interact()
	else:
		print("❌ [Rak buku] Node kunci tidak punya fungsi interact(), root scene-nya belum pakai kunci_resepsionis.gd")
