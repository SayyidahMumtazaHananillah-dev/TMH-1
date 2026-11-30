extends CanvasLayer
# =====================================================================
#  PAUSE MENU - gaya buku catatan (sama seperti main menu)
#  Pasang sebagai child scene gameplay. Tekan ESC untuk pause / resume.
#  Node root scene: CanvasLayer (script ini). Tidak perlu child lain.
# =====================================================================

# Isi lewat Inspector (opsional). Kalau kosong, suara klik tidak diputar.
@export var click_stream: AudioStream = preload("res://scenes/main-menu/asset/sound_effect/click.wav")
@export var open_stream: AudioStream = preload("res://scenes/main-menu/asset/sound_effect/page_turn.wav")

# Scene tujuan saat EXIT: loading dulu, setelah itu main menu.
# Isi lewat Inspector, atau ubah default di sini sesuai path proyekmu.
@export_file("*.tscn") var loading_scene: String = "res://scenes/main-menu/loading.tscn"
@export_file("*.tscn") var main_menu_scene: String = "res://scenes/main-menu/main_menu.tscn"

# ---------- path (samakan dengan main menu) ----------
const UI_FONT := "res://scenes/main-menu/asset/font/chinese_rocks/chinese rocks rg.otf"
const BOOK := "res://scenes/main-menu/asset/book/"
const SAVE_PATH := "user://settings.cfg"

# ---------- warna ----------
const C_INK := Color("2f4272")
const C_RED := Color("b3202a")
const C_CREAM := Color("e6dcc6")
const C_PAPER_WHITE := Color("f6f1e4")

# ---------- ukuran (satuan desain 1152x648) ----------
const COVER_SIZE := Vector2(450, 560)
const OPEN_SIZE := Vector2(980, 560)
const MENU_X := 98.0
const ROW_TOP := 136.0
const ROW_H := 40.0

const DEFAULTS := {"master": 100.0, "music": 100.0, "sfx": 100.0, "bright": 100.0}

var _font: Font
var _root: Control
var _dim: ColorRect
var _menu_book: Control
var _open_book: Control
var _settings_box: Control
var _back_btn: Button
var _sliders := {}
var _vals := {}
var _win_label: Label
var _fullscreen := false
var _in_settings := false
var _is_paused := false
var _book_tw: Tween
var _fade_tw: Tween
var _bright: ColorRect
var _prev_mouse_mode := Input.MOUSE_MODE_VISIBLE
var _menu_pos := Vector2.ZERO
var _open_pos := Vector2.ZERO
var _click_player: AudioStreamPlayer
var _open_player: AudioStreamPlayer


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS   # tetap jalan saat game pause
	_font = _load_font(UI_FONT)

	_click_player = _make_player(click_stream)
	_open_player = _make_player(open_stream)

	_build_brightness()   # layer sendiri, selalu aktif walau tidak pause
	_build_root()
	_build_menu_book()
	_build_open_book()
	_load_settings()

	_root.resized.connect(_layout)
	_root.visible = false
	call_deferred("_layout")


func _make_player(stream: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	if AudioServer.get_bus_index("SFX") >= 0:
		p.bus = "SFX"
	add_child(p)
	return p


# =====================================================================
#  helper
# =====================================================================
func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path) as Font
	return ThemeDB.fallback_font

func _tex(file: String) -> Texture2D:
	var p := BOOK + file
	if ResourceLoader.exists(p):
		return load(p) as Texture2D
	push_warning("Aset buku tidak ditemukan: " + p)
	return null

func _art(file: String, pos: Vector2, sz: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = _tex(file)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = pos
	t.size = sz
	return t

func _label(text: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _sbox(file: String, pad_left: int) -> StyleBox:
	var t := _tex(file)
	if t == null:
		return StyleBoxEmpty.new()
	var sb := StyleBoxTexture.new()
	sb.texture = t
	sb.texture_margin_left = 24
	sb.texture_margin_right = 24
	sb.content_margin_left = pad_left
	sb.content_margin_right = 10
	return sb

func _click() -> void:
	if _click_player and _click_player.stream:
		_click_player.play()

func _play_book_open() -> void:
	if _open_player and _open_player.stream:
		_open_player.play()

func _style_button(b: Button, normal: StyleBox, hover: StyleBox, px: int, col: Color, col_hover: Color) -> void:
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", px)
	for n in ["font_color", "font_focus_color"]:
		b.add_theme_color_override(n, col)
	for n in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(n, col_hover)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("hover_pressed", hover)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


# =====================================================================
#  root + dim
# =====================================================================
func _build_root() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.7)       # background redup
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP   # blok klik ke gameplay
	_root.add_child(_dim)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# =====================================================================
#  BUKU TERTUTUP (judul PAUSED + tombol)
# =====================================================================
func _build_menu_book() -> void:
	_menu_book = Control.new()
	_menu_book.size = COVER_SIZE
	_menu_book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_menu_book)
	_menu_book.add_child(_art("book_cover_bersih.png", Vector2.ZERO, COVER_SIZE))

	var title := _label("PAUSED", 64, C_PAPER_WHITE)
	title.position = Vector2(MENU_X - 1.0, 95)
	title.size = Vector2(280, 90)
	_menu_book.add_child(title)

	var items: Array = [
		["RESUME", _resume],
		["SETTING", _on_settings],
		["EXIT", _on_exit],
	]
	var y := 232.0
	for it in items:
		var b := _menu_button(String(it[0]), it[1] as Callable)
		b.position = Vector2(MENU_X, y)
		_menu_book.add_child(b)
		y += 54.0

func _menu_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.size = Vector2(226, 46)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var col := Color("e0646c") if text == "EXIT" else C_CREAM
	_style_button(b, _sbox("book_strip_dark.png", 24), _sbox("book_strip_red.png", 24), 22, col, Color.WHITE)
	b.pressed.connect(func(): _click(); cb.call())
	b.mouse_entered.connect(_nudge.bind(b, true))
	b.mouse_exited.connect(_nudge.bind(b, false))
	return b

func _nudge(b: Control, on: bool) -> void:
	if on:
		_click()
	create_tween().tween_property(b, "position:x", MENU_X + (10.0 if on else 0.0), 0.12)


# =====================================================================
#  BUKU TERBUKA (Settings)
# =====================================================================
func _build_open_book() -> void:
	_open_book = Control.new()
	_open_book.size = OPEN_SIZE
	_open_book.pivot_offset = OPEN_SIZE * 0.5
	_open_book.visible = false
	_open_book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_open_book)
	_open_book.add_child(_art("book_open_bersih.png", Vector2.ZERO, OPEN_SIZE))

	# judul halaman (selotip)
	_open_book.add_child(_art("book_tape.png", Vector2(66, 60), Vector2(230, 52)))
	var page_title := _label("SETTINGS", 28, C_PAPER_WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	page_title.position = Vector2(66, 60)
	page_title.size = Vector2(230, 52)
	_open_book.add_child(page_title)

	_settings_box = Control.new()
	_settings_box.size = OPEN_SIZE
	_settings_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_open_book.add_child(_settings_box)
	_build_settings(_settings_box)

	# tombol BACK
	_back_btn = Button.new()
	_back_btn.text = "BACK"
	_back_btn.position = Vector2(6, 462)
	_back_btn.size = Vector2(150, 46)
	_back_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var tag := _sbox("book_back_tag.png", 42)
	var tag_hover := _sbox("book_back_tag.png", 42)
	if tag is StyleBoxTexture:
		(tag as StyleBoxTexture).texture_margin_left = 40
		(tag as StyleBoxTexture).texture_margin_right = 4
		(tag_hover as StyleBoxTexture).texture_margin_left = 40
		(tag_hover as StyleBoxTexture).texture_margin_right = 4
		(tag_hover as StyleBoxTexture).modulate_color = Color(1.5, 0.45, 0.45)
	_style_button(_back_btn, tag, tag_hover, 22, Color.WHITE, Color.WHITE)
	_back_btn.pressed.connect(func(): _click(); _close_settings())
	_back_btn.mouse_entered.connect(_click)
	_open_book.add_child(_back_btn)


# ---------- SETTINGS ----------
func _build_settings(root: Control) -> void:
	var defs: Array = [
		["master", "MASTER VOLUME"],
		["music", "MUSIC VOLUME"],
		["sfx", "SFX VOLUME"],
		["bright", "BRIGHTNESS"],
		["window", "WINDOW MODE"],
	]
	var i := 0
	for d in defs:
		var key := String(d[0])
		var row := Control.new()
		row.position = Vector2(84, ROW_TOP + ROW_H * i)
		row.size = Vector2(782, ROW_H)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		root.add_child(row)

		var lb := _label(String(d[1]), 20, C_INK)
		lb.position = Vector2(18, 0)
		lb.size = Vector2(340, ROW_H)
		row.add_child(lb)

		if key == "window":
			_build_window_selector(row)
		else:
			_build_slider(row, key)
		i += 1

	var reset := Button.new()
	reset.text = "RESET TO DEFAULTS"
	reset.flat = true
	reset.position = Vector2(540, ROW_TOP + ROW_H * 6.0)
	reset.size = Vector2(300, ROW_H)
	_style_button(reset, StyleBoxEmpty.new(), StyleBoxEmpty.new(), 20, C_INK, C_RED)
	reset.pressed.connect(func(): _click(); _reset_defaults())
	root.add_child(reset)

func _build_slider(row: Control, key: String) -> void:
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 100.0
	s.step = 1.0
	s.value = 100.0
	s.position = Vector2(430, 1)
	s.size = Vector2(220, 38)
	s.focus_mode = Control.FOCUS_NONE
	s.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var track := StyleBoxFlat.new()
	track.bg_color = Color(C_INK, 0.85)
	track.set_corner_radius_all(2)
	track.content_margin_top = 1.5
	track.content_margin_bottom = 1.5
	for n in ["slider", "grabber_area", "grabber_area_highlight"]:
		s.add_theme_stylebox_override(n, track)
	var tick := _tex("book_tick.png")
	if tick:
		for n in ["grabber", "grabber_highlight", "grabber_disabled"]:
			s.add_theme_icon_override(n, tick)
	s.value_changed.connect(_on_slider.bind(key))
	row.add_child(s)
	_sliders[key] = s

	var v := _label("100", 22, C_INK)
	v.position = Vector2(664, 0)
	v.size = Vector2(80, ROW_H)
	row.add_child(v)
	_vals[key] = v

func _build_window_selector(row: Control) -> void:
	row.add_child(_arrow(Vector2(430, 3), true))
	row.add_child(_arrow(Vector2(626, 3), false))
	_win_label = _label("WINDOWED", 20, C_INK, HORIZONTAL_ALIGNMENT_CENTER)
	_win_label.position = Vector2(458, 0)
	_win_label.size = Vector2(164, ROW_H)
	row.add_child(_win_label)

func _arrow(pos: Vector2, flip: bool) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = _tex("book_arrow.png")
	b.flip_h = flip
	b.position = pos
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): _click(); _set_fullscreen(not _fullscreen))
	b.mouse_entered.connect(func(): b.self_modulate = Color(1.6, 0.4, 0.4))
	b.mouse_exited.connect(func(): b.self_modulate = Color.WHITE)
	return b

func _on_slider(v: float, key: String) -> void:
	(_vals[key] as Label).text = str(int(v))
	_apply(key, v)

func _apply(key: String, v: float) -> void:
	match key:
		"master":
			_set_bus("Master", v)
		"music":
			_set_bus("Music", v)
		"sfx":
			_set_bus("SFX", v)
		"bright":
			_bright.color.a = (1.0 - v / 100.0) * 0.7

func _set_bus(bus_name: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus_name)
	if i < 0:
		return
	AudioServer.set_bus_mute(i, v <= 0.0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001) / 100.0))

func _set_fullscreen(on: bool) -> void:
	_fullscreen = on
	if on:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	_win_label.text = "FULLSCREEN" if on else "WINDOWED"

func _reset_defaults() -> void:
	for key in DEFAULTS.keys():
		var s: HSlider = _sliders[key]
		s.value = float(DEFAULTS[key])      # memicu value_changed
	_set_fullscreen(false)


# =====================================================================
#  layout + animasi buku
# =====================================================================
func _calc() -> void:
	var sz := _root.size
	_menu_pos = Vector2(-24.0, (sz.y - COVER_SIZE.y) * 0.5)
	_open_pos = (sz - OPEN_SIZE) * 0.5

func _layout() -> void:
	_calc()
	if not _in_settings:
		_menu_book.position = _menu_pos
	else:
		_menu_book.position = Vector2(-COVER_SIZE.x - 40.0, _menu_pos.y)
		_open_book.position = _open_pos

func _on_settings() -> void:
	if _in_settings:
		return
	_in_settings = true
	_calc()
	_play_book_open()
	if _book_tw:
		_book_tw.kill()
	_open_book.visible = true
	_open_book.position = Vector2(_open_pos.x, _root.size.y + 30.0)
	_open_book.rotation_degrees = 4.0
	_open_book.modulate.a = 0.0
	_book_tw = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_book_tw.tween_property(_open_book, "position", _open_pos, 0.6)
	_book_tw.tween_property(_open_book, "rotation_degrees", 0.0, 0.6)
	_book_tw.tween_property(_open_book, "modulate:a", 1.0, 0.35)
	_book_tw.tween_property(_menu_book, "position:x", -COVER_SIZE.x - 40.0, 0.5)

func _close_settings() -> void:
	if not _in_settings:
		return
	_in_settings = false
	_save_settings()
	_calc()
	if _book_tw:
		_book_tw.kill()
	_book_tw = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_book_tw.tween_property(_open_book, "position:y", _root.size.y + 30.0, 0.5)
	_book_tw.tween_property(_open_book, "rotation_degrees", 3.0, 0.5)
	_book_tw.tween_property(_open_book, "modulate:a", 0.0, 0.4)
	_book_tw.tween_property(_menu_book, "position:x", _menu_pos.x, 0.5)
	_book_tw.finished.connect(func():
		if not _in_settings:
			_open_book.visible = false)


# =====================================================================
#  pause / resume / exit
# =====================================================================
func _pause() -> void:
	if _is_paused:
		return
	_is_paused = true
	_prev_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true      # game berhenti

	_calc()
	_in_settings = false
	_open_book.visible = false
	_root.visible = true
	_play_book_open()

	if _fade_tw:
		_fade_tw.kill()
	_dim.modulate.a = 0.0
	_menu_book.position = Vector2(-COVER_SIZE.x - 40.0, _menu_pos.y)
	_fade_tw = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fade_tw.tween_property(_dim, "modulate:a", 1.0, 0.25)
	_fade_tw.tween_property(_menu_book, "position:x", _menu_pos.x, 0.45)

func _resume() -> void:
	if not _is_paused:
		return
	_is_paused = false
	if _in_settings:
		_in_settings = false
	_save_settings()
	if _book_tw:
		_book_tw.kill()
	if _fade_tw:
		_fade_tw.kill()
	_root.visible = false
	get_tree().paused = false
	Input.mouse_mode = _prev_mouse_mode

func _on_exit() -> void:
	_save_settings()
	# Lepas pause dulu, kalau tidak scene berikutnya ikut ke-pause.
	_is_paused = false
	_in_settings = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if main_menu_scene == "":
		push_warning("PauseMenu: isi 'Main Menu Scene' di Inspector.")
		return

	if loading_scene != "":
		# loading.gd membaca tujuan dari meta ini (kalau tidak diisi, dia default ke gameplay)
		get_tree().root.set_meta("loading_target", main_menu_scene)
		get_tree().change_scene_to_file(loading_scene)
	else:
		get_tree().change_scene_to_file(main_menu_scene)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if not _is_paused:
			_pause()
		elif _in_settings:
			_close_settings()
		else:
			_resume()


# =====================================================================
#  brightness + simpan/muat pengaturan
# =====================================================================
func _build_brightness() -> void:
	# CanvasLayer sendiri supaya brightness tetap berlaku di gameplay
	# walau menu pause tertutup.
	var bl := CanvasLayer.new()
	bl.layer = 128
	bl.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(bl)
	_bright = ColorRect.new()
	_bright.color = Color(0, 0, 0, 0)
	_bright.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl.add_child(_bright)
	_bright.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	var ok := cfg.load(SAVE_PATH) == OK
	for key in DEFAULTS.keys():
		var v := float(DEFAULTS[key])
		if ok:
			v = float(cfg.get_value("settings", key, v))
		(_sliders[key] as HSlider).set_value_no_signal(v)
		(_vals[key] as Label).text = str(int(v))
		_apply(key, v)
	_fullscreen = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	_win_label.text = "FULLSCREEN" if _fullscreen else "WINDOWED"
	if ok and cfg.has_section_key("settings", "fullscreen"):
		_set_fullscreen(bool(cfg.get_value("settings", "fullscreen")))

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	for key in DEFAULTS.keys():
		cfg.set_value("settings", key, (_sliders[key] as HSlider).value)
	cfg.set_value("settings", "fullscreen", _fullscreen)
	cfg.save(SAVE_PATH)
