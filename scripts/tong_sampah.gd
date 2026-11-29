extends Node3D

var sudah_diaduk: bool = false

# Fungsi utama yang dipanggil oleh RayCast player
func interact() -> void:
	# Cari node HUD di dalam scene
	var hud = get_tree().root.find_child("HUD", true, false)
	var game_hud = get_tree().get_first_node_in_group("hud")

	if sudah_diaduk:
		print("🗑️ Tong sampah ini sudah kosong!")
		if game_hud and game_hud.has_method("show_right_notice"):
			game_hud.call("show_right_notice", "Tidak ada barang yang tersisa di sini.")
		elif hud and hud.has_method("tampilkan_notif"):
			hud.tampilkan_notif("Tidak ada barang yang tersisa di sini.")
		return

	sudah_diaduk = true
	var gacha = randi_range(1, 3)

	match gacha:
		1:
			GameManager.jumlah_soal += 1
			var pesan = "Kamu mendapat Kertas Soal! (%d/5)" % GameManager.jumlah_soal
			print(pesan)
			if game_hud and game_hud.has_method("show_paper_notice"):
				game_hud.call("show_paper_notice", pesan)
			elif hud and hud.has_method("tampilkan_notif"):
				hud.tampilkan_notif(pesan)
		2:
			if not GameManager.punya_linggis:
				GameManager.punya_linggis = true
				var pesan = "Kamu mendapat Crowbar!"
				print(pesan)
				if game_hud and game_hud.has_method("show_paper_notice"):
					game_hud.call("show_paper_notice", pesan)
				elif hud and hud.has_method("tampilkan_notif"):
					hud.tampilkan_notif(pesan)
			else:
				GameManager.jumlah_soal += 1
				var pesan = "Kamu mendapat Kertas Soal! (%d/5)" % GameManager.jumlah_soal
				print(pesan)
				if game_hud and game_hud.has_method("show_paper_notice"):
					game_hud.call("show_paper_notice", pesan)
				elif hud and hud.has_method("tampilkan_notif"):
					hud.tampilkan_notif(pesan)
		3:
			var pesan = "Awas! Jebakan Alarm berbunyi!"
			print(pesan)
			if game_hud and game_hud.has_method("show_paper_notice"):
				game_hud.call("show_paper_notice", pesan)
			elif hud and hud.has_method("tampilkan_notif"):
				hud.tampilkan_notif(pesan)
			_bunyikan_alarm()

func _bunyikan_alarm() -> void:
	var guru = get_tree().get_first_node_in_group("guru")
	if guru and guru.has_method("dengar_alarm"):
		guru.dengar_alarm(global_position)	
