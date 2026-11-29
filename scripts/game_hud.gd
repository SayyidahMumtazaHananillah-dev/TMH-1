extends CanvasLayer
class_name GameHUD

@export var max_lives: int = 5
@export var max_papers: int = 5
@export var paper_icon: Texture2D
@export var hold_duration: float = 1.0
@export var fly_duration: float = 0.32
@export var notice_duration: float = 2.0

@onready var _hud_root: Control = get_node_or_null("HUDRoot") as Control
@onready var _top_left_panel: Control = get_node_or_null("HUDRoot/TopLeftPanel") as Control
@onready var _health_row: HBoxContainer = get_node_or_null("HUDRoot/TopLeftPanel/HealthRow") as HBoxContainer
@onready var _slots_row: HBoxContainer = get_node_or_null("HUDRoot/TopLeftPanel/PaperSlotsRow") as HBoxContainer
@onready var _notice_label: Label = get_node_or_null("HUDRoot/TopLeftPanel/PickupNoticeLabel") as Label

@onready var _prompt_stack: VBoxContainer = get_node_or_null("HUDRoot/LeftPromptStack") as VBoxContainer
@onready var _prompt_f: Label = get_node_or_null("HUDRoot/LeftPromptStack/PromptFLabel") as Label
@onready var _prompt_e: Label = get_node_or_null("HUDRoot/LeftPromptStack/PromptELabel") as Label

@onready var _hold_bar: Range = get_node_or_null("HUDRoot/HoldProgressBar") as Range
@onready var _flying_paper: TextureRect = get_node_or_null("HUDRoot/FlyingPaperSprite") as TextureRect

var _life_bars: Array[CanvasItem] = []
var _slot_icons: Array[TextureRect] = []
var _slot_containers: Array[Control] = []

var _current_lives: int = 5
var _collected_papers: int = 0

var _is_holding_f: bool = false
var _hold_timer: float = 0.0
var _hold_action_type: String = "" # "paper" atau "alarm"
var _is_animating_paper: bool = false

var _notice_tween: Tween
var _right_notice_tween: Tween
var _fly_tween: Tween
var _slot_pop_tween: Tween

var _right_notice_label: Label
var _stun_panel: PanelContainer
var _stun_label: Label
var _stun_bar: ProgressBar

signal hold_f_completed(action_type: String)
signal paper_stored(total_papers: int)


func _ready() -> void:
	if not is_in_group("hud"):
		add_to_group("hud")

	if _hud_root != null:
		_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hud_root.visible = true

	_cache_life_nodes()
	_cache_slot_nodes()

	_current_lives = max_lives
	_collected_papers = 0
	sync_from_game_manager()

	if _notice_label != null:
		_notice_label.text = ""
		_notice_label.modulate.a = 0.0
		_notice_label.visible = false

	if _prompt_f != null:
		_prompt_f.text = ""
		_prompt_f.visible = false

	if _prompt_e != null:
		_prompt_e.text = ""
		_prompt_e.visible = false

	_update_prompt_stack_visibility()

	if _hold_bar != null:
		_hold_bar.min_value = 0.0
		_hold_bar.max_value = 1.0
		_hold_bar.value = 0.0
		_hold_bar.visible = false

	if _flying_paper != null:
		_flying_paper.visible = false
		_flying_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if paper_icon != null:
			_flying_paper.texture = paper_icon

	_setup_extra_hud_widgets()


func _setup_extra_hud_widgets() -> void:
	if _hud_root == null:
		return

	# Label notif kanan atas (untuk tong sampah kosong / info kanan)
	_right_notice_label = Label.new()
	_right_notice_label.name = "RightNoticeLabel"
	_right_notice_label.anchor_left = 1.0
	_right_notice_label.anchor_right = 1.0
	_right_notice_label.anchor_top = 0.0
	_right_notice_label.anchor_bottom = 0.0
	_right_notice_label.offset_left = -420.0
	_right_notice_label.offset_right = -24.0
	_right_notice_label.offset_top = 24.0
	_right_notice_label.offset_bottom = 64.0
	_right_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_right_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right_notice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_notice_label.add_theme_font_size_override("font_size", 18)
	_right_notice_label.add_theme_color_override("font_color", Color(0.95, 0.78, 0.72, 1.0))
	_right_notice_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_right_notice_label.add_theme_constant_override("outline_size", 4)
	_right_notice_label.visible = false
	_hud_root.add_child(_right_notice_label)

	# Penanda Guru Terpingsan di atas tengah
	_stun_panel = PanelContainer.new()
	_stun_panel.name = "GuruStunPanel"
	_stun_panel.anchor_left = 0.5
	_stun_panel.anchor_right = 0.5
	_stun_panel.anchor_top = 0.0
	_stun_panel.anchor_bottom = 0.0
	_stun_panel.offset_left = -150.0
	_stun_panel.offset_right = 150.0
	_stun_panel.offset_top = 18.0
	_stun_panel.offset_bottom = 72.0
	_stun_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.08, 0.09, 0.13, 0.82)
	panel_sb.border_width_left = 2
	panel_sb.border_width_top = 2
	panel_sb.border_width_right = 2
	panel_sb.border_width_bottom = 2
	panel_sb.border_color = Color(0.95, 0.75, 0.25, 0.9)
	panel_sb.corner_radius_top_left = 6
	panel_sb.corner_radius_top_right = 6
	panel_sb.corner_radius_bottom_left = 6
	panel_sb.corner_radius_bottom_right = 6
	panel_sb.content_margin_left = 12
	panel_sb.content_margin_right = 12
	panel_sb.content_margin_top = 6
	panel_sb.content_margin_bottom = 6
	_stun_panel.add_theme_stylebox_override("panel", panel_sb)
	_stun_panel.visible = false
	_hud_root.add_child(_stun_panel)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 4)
	_stun_panel.add_child(vbox)

	_stun_label = Label.new()
	_stun_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stun_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stun_label.add_theme_font_size_override("font_size", 16)
	_stun_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.4, 1.0))
	_stun_label.text = "GURU PINGSAN: 30s"
	vbox.add_child(_stun_label)

	_stun_bar = ProgressBar.new()
	_stun_bar.custom_minimum_size = Vector2(0, 8)
	_stun_bar.min_value = 0.0
	_stun_bar.max_value = 1.0
	_stun_bar.value = 1.0
	_stun_bar.show_percentage = false
	_stun_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = Color(0.95, 0.72, 0.2, 1.0)
	fill_sb.corner_radius_top_left = 3
	fill_sb.corner_radius_top_right = 3
	fill_sb.corner_radius_bottom_left = 3
	fill_sb.corner_radius_bottom_right = 3
	_stun_bar.add_theme_stylebox_override("fill", fill_sb)
	vbox.add_child(_stun_bar)


func _process(delta: float) -> void:
	if not _is_holding_f or _is_animating_paper:
		return

	if Input.is_key_pressed(KEY_F):
		_hold_timer += delta
		var ratio := clampf(_hold_timer / maxf(hold_duration, 0.05), 0.0, 1.0)
		if _hold_bar != null:
			_hold_bar.visible = true
			_hold_bar.value = ratio

		if _hold_timer >= hold_duration:
			var done_type := _hold_action_type
			_cancel_hold_f()
			hold_f_completed.emit(done_type)
	else:
		_cancel_hold_f()


func _exit_tree() -> void:
	_kill(_notice_tween)
	_kill(_right_notice_tween)
	_kill(_fly_tween)
	_kill(_slot_pop_tween)


func sync_from_game_manager() -> void:
	var gm_node := get_node_or_null("/root/GameManager")
	var src: Object = gm_node if gm_node != null else GameManager
	if src != null:
		var kena := clampi(int(src.get("hit_guru_count")) if "hit_guru_count" in src else 0, 0, max_lives)
		set_lives(max_lives - kena)
		var kertas := clampi(int(src.get("jumlah_soal")) if "jumlah_soal" in src else 0, 0, max_papers)
		set_paper_count(kertas)
	else:
		_refresh_lives_ui()
		_refresh_slots_ui()


func set_caught_hud_state(caught: bool) -> void:
	visible = true
	if _hud_root != null:
		_hud_root.visible = true
	if _top_left_panel != null:
		_top_left_panel.visible = true
	if _health_row != null:
		_health_row.visible = true
	if _slots_row != null:
		_slots_row.visible = true

	if caught:
		_cancel_hold_f()
		clear_prompts()
		if _prompt_stack != null:
			_prompt_stack.visible = false
		if _hold_bar != null:
			_hold_bar.visible = false
		sync_from_game_manager()


func set_lives(value: int) -> void:
	_current_lives = clampi(value, 0, max_lives)
	_refresh_lives_ui()


func lose_life(amount: int = 1) -> int:
	set_lives(_current_lives - maxi(amount, 1))
	return _current_lives


func _cache_life_nodes() -> void:
	_life_bars.clear()
	if _health_row == null:
		return
	for child in _health_row.get_children():
		if child is CanvasItem:
			_life_bars.append(child as CanvasItem)


func _refresh_lives_ui() -> void:
	for i in range(_life_bars.size()):
		var bar := _life_bars[i]
		if bar == null or not is_instance_valid(bar):
			continue
		var alive := i < _current_lives
		if bar is Range:
			(bar as Range).value = (bar as Range).max_value if alive else (bar as Range).min_value
			bar.modulate = Color(1.0, 1.0, 1.0, 1.0) if alive else Color(0.35, 0.1, 0.1, 0.45)
		else:
			bar.visible = alive
			bar.modulate = Color(1.0, 1.0, 1.0, 1.0) if alive else Color(0.25, 0.25, 0.28, 0.0)


func _cache_slot_nodes() -> void:
	_slot_icons.clear()
	_slot_containers.clear()
	if _slots_row == null:
		return
	for child in _slots_row.get_children():
		if child is Control:
			_slot_containers.append(child as Control)
			var icon := child.find_child("IconRect", true, false) as TextureRect
			if icon == null:
				for sub in child.get_children():
					if sub is TextureRect:
						icon = sub as TextureRect
						break
			if icon != null:
				icon.visible = false
				if paper_icon != null and icon.texture == null:
					icon.texture = paper_icon
				_slot_icons.append(icon)


func set_paper_count(count: int) -> void:
	_collected_papers = clampi(count, 0, mini(max_papers, _slot_icons.size()))
	_refresh_slots_ui()


func _refresh_slots_ui() -> void:
	for i in range(_slot_icons.size()):
		var icon := _slot_icons[i]
		if icon == null or not is_instance_valid(icon):
			continue
		if paper_icon != null:
			icon.texture = paper_icon
		icon.visible = i < _collected_papers
		icon.scale = Vector2.ONE
		icon.modulate = Color(1.0, 1.0, 1.0, 1.0)


func begin_hold_f(action_type: String) -> void:
	if action_type != "paper" and action_type != "alarm":
		return
	if action_type == "paper" and _collected_papers >= mini(max_papers, _slot_icons.size()):
		show_paper_notice("Slot kertas sudah penuh!")
		return
	_is_holding_f = true
	_hold_timer = 0.0
	_hold_action_type = action_type
	if _hold_bar != null:
		_hold_bar.value = 0.0
		_hold_bar.visible = true


func _cancel_hold_f() -> void:
	_is_holding_f = false
	_hold_timer = 0.0
	_hold_action_type = ""
	if _hold_bar != null:
		_hold_bar.value = 0.0
		_hold_bar.visible = false


func play_store_paper_animation() -> void:
	if _is_animating_paper:
		return
	var target_index := _collected_papers
	var limit := mini(max_papers, _slot_icons.size())
	if target_index >= limit:
		show_paper_notice("Slot kertas sudah penuh!")
		return

	_is_animating_paper = true
	var target_icon := _slot_icons[target_index]
	var target_slot := _slot_containers[target_index]

	if _flying_paper == null or target_icon == null or _hud_root == null:
		_collected_papers += 1
		_refresh_slots_ui()
		_is_animating_paper = false
		show_paper_notice("Kertas tersimpan")
		paper_stored.emit(_collected_papers)
		return

	if paper_icon != null:
		_flying_paper.texture = paper_icon

	var viewport_size := _hud_root.get_viewport_rect().size
	var start_pos := Vector2(viewport_size.x * 0.5 - _flying_paper.size.x * 0.5, viewport_size.y * 0.55)
	var dest_pos := target_slot.global_position + (target_slot.size - _flying_paper.size * 0.45) * 0.5

	_flying_paper.position = start_pos
	_flying_paper.scale = Vector2(0.95, 0.95)
	_flying_paper.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_flying_paper.visible = true

	_kill(_fly_tween)
	_fly_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_fly_tween.tween_property(_flying_paper, "global_position", dest_pos, fly_duration)
	_fly_tween.tween_property(_flying_paper, "scale", Vector2(0.45, 0.45), fly_duration)
	_fly_tween.tween_property(_flying_paper, "modulate:a", 0.35, fly_duration)

	await _fly_tween.finished

	_flying_paper.visible = false
	var gm_node := get_node_or_null("/root/GameManager")
	if gm_node != null and "jumlah_soal" in gm_node:
		_collected_papers = clampi(int(gm_node.get("jumlah_soal")), 0, mini(max_papers, _slot_icons.size()))
	else:
		_collected_papers += 1
	_refresh_slots_ui()

	target_icon.pivot_offset = target_icon.size * 0.5
	target_icon.scale = Vector2(0.55, 0.55)
	_kill(_slot_pop_tween)
	_slot_pop_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_slot_pop_tween.tween_property(target_icon, "scale", Vector2.ONE, 0.22)

	_is_animating_paper = false
	show_paper_notice("Kertas tersimpan")
	paper_stored.emit(_collected_papers)


func show_paper_notice(message: String = "Kertas dikumpulkan") -> void:
	if _notice_label == null:
		return
	_kill(_notice_tween)
	_notice_label.text = message
	_notice_label.visible = true
	_notice_label.modulate.a = 1.0

	_notice_tween = create_tween()
	_notice_tween.tween_interval(notice_duration)
	_notice_tween.tween_property(_notice_label, "modulate:a", 0.0, 0.35)
	_notice_tween.finished.connect(func() -> void:
		if _notice_label != null:
			_notice_label.visible = false
	)


func show_right_notice(message: String, color: Color = Color(0.95, 0.78, 0.72, 1.0)) -> void:
	if _right_notice_label == null:
		return
	_kill(_right_notice_tween)
	_right_notice_label.text = message
	_right_notice_label.add_theme_color_override("font_color", color)
	_right_notice_label.visible = true
	_right_notice_label.modulate.a = 1.0

	_right_notice_tween = create_tween()
	_right_notice_tween.tween_interval(notice_duration)
	_right_notice_tween.tween_property(_right_notice_label, "modulate:a", 0.0, 0.35)
	_right_notice_tween.finished.connect(func() -> void:
		if _right_notice_label != null:
			_right_notice_label.visible = false
	)


func set_guru_stun_timer(remaining: float, total: float = 30.0) -> void:
	if _stun_panel == null:
		return
	if remaining > 0.0:
		_stun_panel.visible = true
		if _stun_label != null:
			_stun_label.text = "GURU PINGSAN: %ds" % ceili(remaining)
		if _stun_bar != null:
			_stun_bar.value = clampf(remaining / maxf(total, 0.1), 0.0, 1.0)
	else:
		_stun_panel.visible = false


func set_prompt_f(action_type: String, custom_label: String = "") -> void:
	if _prompt_f == null:
		return
	match action_type:
		"paper":
			_prompt_f.text = "[F] untuk %s" % (custom_label if custom_label != "" else "menyimpan kertas")
			_prompt_f.visible = true
		"alarm":
			_prompt_f.text = "[F] untuk %s" % (custom_label if custom_label != "" else "mematikan alarm")
			_prompt_f.visible = true
		_:
			_prompt_f.text = ""
			_prompt_f.visible = false
	_update_prompt_stack_visibility()


func set_prompt_e(action_text: String = "") -> void:
	if _prompt_e == null:
		return
	if action_text.strip_edges().is_empty():
		_prompt_e.text = ""
		_prompt_e.visible = false
	else:
		_prompt_e.text = "[E] untuk %s" % action_text
		_prompt_e.visible = true
	_update_prompt_stack_visibility()


func clear_prompts() -> void:
	set_prompt_f("")
	set_prompt_e("")


func _update_prompt_stack_visibility() -> void:
	if _prompt_stack == null:
		return
	_prompt_stack.visible = (_prompt_f != null and _prompt_f.visible) or (_prompt_e != null and _prompt_e.visible)


func _kill(t: Tween) -> void:
	if t != null and t.is_valid():
		t.kill()
