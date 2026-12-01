extends Node

const MAX_KESEMPATAN: int = 5
const BAD_ENDING_SCENE: String = "res://scenes/cutscenes/bad_ending.tscn"

var punya_linggis: bool = false
var punya_kunci_resepsionis: bool = false
var punya_kunci_gerbang: bool = false
var punya_kunci_ruangan: bool = false
var punya_foto_rahasia: bool = false

var jumlah_soal: int = 0
var jumlah_sapu: int = 0
var hit_guru_count: int = 0
var sisa_kesempatan: int = MAX_KESEMPATAN

var rolling_door_kantin_terbuka: bool = false


func _ready() -> void:
	Engine.max_fps = 60
	_perbarui_sisa_kesempatan()


func catat_ketangkap_guru() -> int:
	hit_guru_count += 1
	_perbarui_sisa_kesempatan()
	_sinkronkan_hud_aktif()
	return sisa_kesempatan


func set_hit_guru_count(nilai: int) -> void:
	hit_guru_count = maxi(0, nilai)
	_perbarui_sisa_kesempatan()
	_sinkronkan_hud_aktif()


func reset_status_run() -> void:
	hit_guru_count = 0
	sisa_kesempatan = MAX_KESEMPATAN
	jumlah_soal = 0
	jumlah_sapu = 0
	punya_linggis = false
	punya_kunci_resepsionis = false
	punya_kunci_gerbang = false
	punya_kunci_ruangan = false
	punya_foto_rahasia = false
	rolling_door_kantin_terbuka = false
	_sinkronkan_hud_aktif()


func _perbarui_sisa_kesempatan() -> void:
	sisa_kesempatan = maxi(0, MAX_KESEMPATAN - hit_guru_count)


func _sinkronkan_hud_aktif() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for node in tree.get_nodes_in_group("hud"):
		if node != null and is_instance_valid(node):
			if node.has_method("set_lives"):
				node.call("set_lives", sisa_kesempatan)
			if node.has_method("set_paper_count"):
				node.call("set_paper_count", clampi(jumlah_soal, 0, 5))
