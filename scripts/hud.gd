class_name Hud
extends CanvasLayer
## Oyun arayüzü: iş emri adımları, puan, alet seçimi, kamera düğmeleri,
## ilerleme çubuğu, ipucu, uyarılar ve iş kuralları paneli.

signal tool_selected(id: String)
signal camera_step(dir: int)
signal camera_height
signal new_job

const NAVY := Color(0.043, 0.145, 0.27)
const PANEL := Color(0.07, 0.21, 0.37)
const YELLOW := Color(1.0, 0.79, 0.24)
const CYAN := Color(0.24, 0.78, 0.94)
const GREEN := Color(0.35, 0.85, 0.56)
const RED := Color(0.48, 0.11, 0.08)

var root: Control
var steps_box: HBoxContainer
var score_label: Label
var step_label: Label
var value_label: Label
var bar: ProgressBar
var hint_label: Label
var toast_panel: PanelContainer
var toast_label: Label
var badge: PanelContainer
var badge_label: Label
var height_btn: Button
var tool_buttons := {}
var rules_panel: PanelContainer
var rules_text: RichTextLabel
var final_panel: PanelContainer
var final_text: RichTextLabel
var blockers: Array[Control] = []
var _toast_tween: Tween


func _ready() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font_size = 20
	root.theme = th
	add_child(root)

	# Üst çubuk
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 14
	top.offset_right = -14
	top.offset_top = 10
	top.add_theme_constant_override("separation", 8)
	root.add_child(top)
	var title := Label.new()
	title.text = "Köpük Oto Detay"
	title.add_theme_font_size_override("font_size", 24)
	_shadow(title)
	top.add_child(title)
	steps_box = HBoxContainer.new()
	steps_box.add_theme_constant_override("separation", 6)
	steps_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	steps_box.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(steps_box)
	var sp := _pill(PANEL)
	score_label = Label.new()
	sp.add_child(score_label)
	top.add_child(sp)
	var rb := _button("İş kuralları", PANEL)
	rb.pressed.connect(func(): rules_panel.visible = not rules_panel.visible)
	top.add_child(rb)
	blockers.append(top)

	# Alt çubuk
	var bottom := PanelContainer.new()
	bottom.add_theme_stylebox_override("panel", _style(Color(NAVY, 0.88), 0, 14))
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(bottom)
	blockers.append(bottom)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 14)
	bottom.add_child(brow)
	var meter := VBoxContainer.new()
	meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meter.add_theme_constant_override("separation", 4)
	brow.add_child(meter)
	var lrow := HBoxContainer.new()
	meter.add_child(lrow)
	step_label = Label.new()
	step_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lrow.add_child(step_label)
	value_label = Label.new()
	value_label.add_theme_color_override("font_color", YELLOW)
	lrow.add_child(value_label)
	bar = ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 12)
	bar.max_value = 1.0
	bar.add_theme_stylebox_override("background", _style(Color(0.02, 0.09, 0.18), 6, 0))
	bar.add_theme_stylebox_override("fill", _style(CYAN, 6, 0))
	meter.add_child(bar)
	hint_label = Label.new()
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.add_theme_font_size_override("font_size", 17)
	hint_label.add_theme_color_override("font_color", Color(0.72, 0.8, 0.9))
	meter.add_child(hint_label)

	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 6)
	tools.alignment = BoxContainer.ALIGNMENT_END
	brow.add_child(tools)
	var group := ButtonGroup.new()
	for t in [["su", "Basınçlı su"], ["kopuk", "Köpük tabancası"]]:
		var b := _button(t[1], PANEL)
		b.toggle_mode = true
		b.button_group = group
		b.add_theme_stylebox_override("pressed", _style(CYAN, 12, 14))
		b.add_theme_color_override("font_pressed_color", NAVY)
		var id: String = t[0]
		b.pressed.connect(func(): tool_selected.emit(id))
		tools.add_child(b)
		tool_buttons[id] = b
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(10, 0)
	tools.add_child(gap)
	var lb := _button("◀", PANEL)
	lb.pressed.connect(func(): camera_step.emit(-1))
	tools.add_child(lb)
	height_btn = _button("Normal", PANEL)
	height_btn.pressed.connect(func(): camera_height.emit())
	tools.add_child(height_btn)
	var rbt := _button("▶", PANEL)
	rbt.pressed.connect(func(): camera_step.emit(1))
	tools.add_child(rbt)

	# Uyarı (toast) ve köpük süresi rozeti
	toast_panel = _pill(NAVY)
	toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_panel.offset_top = 70
	toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_panel.modulate.a = 0.0
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label = Label.new()
	toast_panel.add_child(toast_label)
	root.add_child(toast_panel)
	badge = _pill(NAVY)
	badge.set_anchors_preset(Control.PRESET_CENTER_TOP)
	badge.offset_top = 122
	badge.grow_horizontal = Control.GROW_DIRECTION_BOTH
	badge.visible = false
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_label = Label.new()
	badge.add_child(badge_label)
	root.add_child(badge)

	# İş kuralları paneli
	rules_panel = _card()
	rules_text = rules_panel.get_child(0).get_child(0)
	var close := _button("Tamam", YELLOW)
	close.add_theme_color_override("font_color", NAVY)
	close.pressed.connect(func(): rules_panel.visible = false)
	rules_panel.get_child(0).add_child(close)
	root.add_child(rules_panel)
	blockers.append(rules_panel)

	final_panel = _card()
	final_text = final_panel.get_child(0).get_child(0)
	var nb := _button("Yeni araç", YELLOW)
	nb.add_theme_color_override("font_color", NAVY)
	nb.pressed.connect(func(): final_panel.visible = false; new_job.emit())
	final_panel.get_child(0).add_child(nb)
	root.add_child(final_panel)
	blockers.append(final_panel)


## Dokunulan nokta arayüzün üstünde mi? (O zaman püskürtme yapılmaz.)
func is_over_ui(p: Vector2) -> bool:
	for c in blockers:
		if c.visible and c.get_global_rect().has_point(p):
			return true
	return false


func select_tool(id: String) -> void:
	if tool_buttons.has(id):
		tool_buttons[id].set_pressed_no_signal(true)


func set_height_name(n: String) -> void:
	height_btn.text = n


func refresh_job() -> void:
	for c in steps_box.get_children():
		c.queue_free()
	var cur := Job.current_step()
	var i := 1
	for s in Job.STEPS:
		var is_done := Job.is_done(s["id"])
		var on: bool = s["id"] == cur
		var pill := _pill(YELLOW if on else (Color(0.12, 0.42, 0.28) if is_done else PANEL))
		var l := Label.new()
		l.text = ("✓ " if is_done else "%d · " % i) + s["name"]
		l.add_theme_font_size_override("font_size", 16)
		if on:
			l.add_theme_color_override("font_color", NAVY)
		pill.add_child(l)
		steps_box.add_child(pill)
		i += 1
	score_label.text = "Puan %d" % Job.score
	var txt := "[b]İş kuralları[/b]\n\n"
	for id in Job.RULE_ORDER:
		var r: Dictionary = Job.RULES[id]
		if Job.hits.has(id):
			txt += "[color=#ff8a7a]• %s — ihlal edildi (−%d)[/color]\n" % [r["t"], r["p"]]
		else:
			txt += "• %s\n" % r["t"]
	txt += "\n[color=#a9c0dd]Yakında: jantlar, kurulama, iç temizlik ve paspas kuralları.[/color]"
	rules_text.text = txt


func set_progress(name: String, value_text: String, v: float) -> void:
	step_label.text = name
	value_label.text = value_text
	bar.value = clampf(v, 0.0, 1.0)


func set_hint(t: String) -> void:
	hint_label.text = t


func show_badge(t: String, col: Color) -> void:
	badge.visible = t != ""
	badge_label.text = t
	badge.add_theme_stylebox_override("panel", _style(col, 16, 12))


func show_toast(t: String, bad: bool) -> void:
	toast_label.text = t
	toast_panel.add_theme_stylebox_override("panel", _style(RED if bad else NAVY, 16, 12))
	if _toast_tween:
		_toast_tween.kill()
	toast_panel.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.4 if bad else 1.8)
	_toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.4)


func show_final() -> void:
	var stars := 3 if Job.score >= 90 else (2 if Job.score >= 70 else 1)
	var txt := "[center][font_size=34][color=#e8a900]%s[/color][/font_size]\n[b]Dış yıkama teslim![/b]\nPuan %d/100 · Süre %s · Kazanç ₺%d[/center]\n\n" % [
		"★".repeat(stars) + "☆".repeat(3 - stars), Job.score, Job.elapsed_text(), 200 + Job.score * 3]
	if Job.mistakes.is_empty():
		txt += "[color=#59d98e]Hiç kural ihlali yok. Kusursuz iş![/color]"
	else:
		for m in Job.mistakes:
			txt += "[color=#ff8a7a]• %s[/color]\n" % m
	final_text.text = txt
	final_panel.visible = true


# --- stil yardımcıları ---

func _style(c: Color, radius: int, pad: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.55
	s.content_margin_bottom = pad * 0.55
	return s


func _pill(c: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(c, 16, 12))
	return p


func _button(t: String, c: Color) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(52, 50)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _style(c, 12, 14))
	b.add_theme_stylebox_override("hover", _style(c.lightened(0.1), 12, 14))
	b.add_theme_stylebox_override("pressed", _style(c.darkened(0.15), 12, 14))
	b.add_theme_font_size_override("font_size", 18)
	return b


func _card() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(Color(NAVY, 0.97), 20, 22))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size = Vector2(560, 0)
	p.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.custom_minimum_size = Vector2(520, 0)
	rt.add_theme_font_size_override("normal_font_size", 18)
	rt.add_theme_font_size_override("bold_font_size", 22)
	v.add_child(rt)
	return p


func _shadow(l: Label) -> void:
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
