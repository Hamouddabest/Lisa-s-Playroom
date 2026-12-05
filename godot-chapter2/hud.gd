extends CanvasLayer
## Port of ContentView.swift: vignette, flash, main menu, gameplay HUD, ending overlays.
## Touch controls (thumbstick / hold buttons) are replaced by a control-hint strip;
## menus are fully navigable with a gamepad (focus) or mouse.

const GM = preload("res://game_model.gd")

signal new_game_pressed
signal resume_pressed
signal menu_pressed
signal jump_to_act_pressed(act: int)
signal retry_pressed

const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform float strength : hint_range(0.0, 1.0) = 0.16;
uniform vec2 view_size = vec2(1280.0, 720.0);
void fragment() {
    vec2 p = (UV - vec2(0.5)) * view_size;
    float d = length(p);
    float t = smoothstep(150.0, 500.0, d);
    COLOR = vec4(0.0, 0.0, 0.0, strength * t);
}
"""

var game
var vignette_rect: ColorRect
var vignette_mat: ShaderMaterial
var flash_rect: ColorRect

var menu_root: Control
var resume_btn: Button
var new_btn: Button
var chapters_btn: Button
var act_scroll: ScrollContainer
var act_list: VBoxContainer
var show_act_selector := false

var hud_root: Control
var radio_dot: ColorRect
var radio_title: Label
var radio_text: Label
var radio_panel: PanelContainer
var objective_label: Label
var objective_panel: PanelContainer
var eye_bar: ProgressBar
var stamina_bar: ProgressBar
var eye_icon: Label
var prompt_label: Label
var prompt_panel: PanelContainer
var hint_label: Label

var end_root: Control
var end_title: Label
var end_sub: Label
var end_retry: Button
var end_menu: Button

var _last_state := ""


func setup(g) -> void:
    game = g


func _ready() -> void:
    layer = 10
    _build_vignette_and_flash()
    _build_menu()
    _build_hud()
    _build_ending()


# --- helpers -------------------------------------------------------------------
func _full(c: Control) -> void:
    c.set_anchors_preset(Control.PRESET_FULL_RECT)
    c.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _style(bg: Color, radius := 10, border := Color(0, 0, 0, 0), bw := 0) -> StyleBoxFlat:
    var s := StyleBoxFlat.new()
    s.bg_color = bg
    s.set_corner_radius_all(radius)
    s.border_color = border
    s.set_border_width_all(bw)
    s.content_margin_left = 10
    s.content_margin_right = 10
    s.content_margin_top = 6
    s.content_margin_bottom = 6
    return s


func _label(text: String, size: int, color: Color, bold := true) -> Label:
    var l := Label.new()
    l.text = text
    l.add_theme_font_size_override("font_size", size)
    l.add_theme_color_override("font_color", color)
    var f := SystemFont.new()
    f.font_names = PackedStringArray(["Menlo", "Consolas", "DejaVu Sans Mono", "monospace"])
    f.font_weight = 800 if bold else 400
    l.add_theme_font_override("font", f)
    return l


func _panel(bg: Color, radius := 10, border := Color(0, 0, 0, 0), bw := 0) -> PanelContainer:
    var p := PanelContainer.new()
    p.add_theme_stylebox_override("panel", _style(bg, radius, border, bw))
    p.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return p


func _button(text: String, width: float, height: float, size: int, fg: Color, bg: Color, border := Color(0, 0, 0, 0), bw := 0) -> Button:
    var b := Button.new()
    b.text = text
    b.custom_minimum_size = Vector2(width, height)
    b.add_theme_font_size_override("font_size", size)
    for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
        b.add_theme_color_override(c, fg)
    var f := SystemFont.new()
    f.font_names = PackedStringArray(["Menlo", "Consolas", "DejaVu Sans Mono", "monospace"])
    f.font_weight = 800
    b.add_theme_font_override("font", f)
    b.add_theme_stylebox_override("normal", _style(bg, 12, border, bw))
    b.add_theme_stylebox_override("hover", _style(bg.lightened(0.12), 12, border, bw))
    b.add_theme_stylebox_override("pressed", _style(bg.darkened(0.12), 12, border, bw))
    b.add_theme_stylebox_override("focus", _style(bg.lightened(0.2), 12, Color.WHITE, 3))
    return b


func _fmt_time(sec: float) -> String:
    var total := int(sec)
    return "%02d:%02d" % [total / 60, total % 60]


# --- vignette + flash (always on top of the 3D view) --------------------------------
func _build_vignette_and_flash() -> void:
    vignette_rect = ColorRect.new()
    _full(vignette_rect)
    vignette_mat = ShaderMaterial.new()
    var sh := Shader.new()
    sh.code = VIGNETTE_SHADER
    vignette_mat.shader = sh
    vignette_rect.material = vignette_mat
    add_child(vignette_rect)

    flash_rect = ColorRect.new()
    _full(flash_rect)
    flash_rect.color = Color(0, 0, 0, 0)
    add_child(flash_rect)


# --- main menu ---------------------------------------------------------------------
func _build_menu() -> void:
    menu_root = Control.new()
    _full(menu_root)
    menu_root.mouse_filter = Control.MOUSE_FILTER_STOP
    add_child(menu_root)

    var dim := ColorRect.new()
    _full(dim)
    dim.color = Color(0, 0, 0, 0.55)
    menu_root.add_child(dim)

    var center := CenterContainer.new()
    center.set_anchors_preset(Control.PRESET_FULL_RECT)
    menu_root.add_child(center)

    var v := VBoxContainer.new()
    v.add_theme_constant_override("separation", 14)
    v.alignment = BoxContainer.ALIGNMENT_CENTER
    center.add_child(v)

    var t1 := _label("LISA'S PLAYROOM", 14, Color.CYAN)
    t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    v.add_child(t1)
    var t2 := _label("CHAPTER 2: BEYOND THE SIGNAL", 26, Color.WHITE)
    t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    v.add_child(t2)
    var t3 := _label("SAFE OVERLOOK • 10 UNIQUE ACTS", 11, Color(1, 1, 1, 0.65))
    t3.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    v.add_child(t3)

    resume_btn = _button("▶  RESUME", 270, 48, 15, Color.BLACK, Color(0.0, 0.8, 0.65))
    resume_btn.pressed.connect(func(): resume_pressed.emit())
    v.add_child(resume_btn)

    new_btn = _button("▶  NEW GAME (ACT I)", 270, 48, 15, Color.BLACK, Color.CYAN, Color(0, 1, 1, 0.65), 2)
    new_btn.pressed.connect(func(): new_game_pressed.emit())
    v.add_child(new_btn)

    chapters_btn = _button("SELECT CHAPTER (ACTS I–X)", 270, 42, 12, Color(1, 1, 1, 0.85), Color(0, 0, 0, 0.55), Color(1, 1, 1, 0.25), 1)
    chapters_btn.pressed.connect(_toggle_act_selector)
    v.add_child(chapters_btn)

    act_scroll = ScrollContainer.new()
    act_scroll.custom_minimum_size = Vector2(290, 165)
    act_scroll.visible = false
    v.add_child(act_scroll)
    act_list = VBoxContainer.new()
    act_list.add_theme_constant_override("separation", 8)
    act_scroll.add_child(act_list)

    for a in GM.PLAYABLE_ACTS:
        var b := Button.new()
        b.custom_minimum_size = Vector2(270, 0)
        b.alignment = HORIZONTAL_ALIGNMENT_LEFT
        b.text = GM.act_title(a) + "\n" + GM.act_subtitle(a)
        b.add_theme_font_size_override("font_size", 11)
        b.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
        b.add_theme_stylebox_override("normal", _style(Color(1, 1, 1, 0.10), 8))
        b.add_theme_stylebox_override("hover", _style(Color(1, 1, 1, 0.20), 8))
        b.add_theme_stylebox_override("focus", _style(Color(1, 1, 1, 0.25), 8, Color.CYAN, 2))
        b.pressed.connect(func():
            _set_act_selector(false)
            jump_to_act_pressed.emit(a))
        act_list.add_child(b)


func _toggle_act_selector() -> void:
    _set_act_selector(not show_act_selector)


func _set_act_selector(on: bool) -> void:
    show_act_selector = on
    act_scroll.visible = on
    chapters_btn.text = "HIDE CHAPTERS" if on else "SELECT CHAPTER (ACTS I–X)"


# --- gameplay HUD ------------------------------------------------------------------
func _build_hud() -> void:
    hud_root = Control.new()
    _full(hud_root)
    add_child(hud_root)

    var margin := MarginContainer.new()
    margin.set_anchors_preset(Control.PRESET_FULL_RECT)
    margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
    margin.add_theme_constant_override("margin_left", 18)
    margin.add_theme_constant_override("margin_right", 18)
    margin.add_theme_constant_override("margin_top", 14)
    margin.add_theme_constant_override("margin_bottom", 18)
    hud_root.add_child(margin)

    var col := VBoxContainer.new()
    col.mouse_filter = Control.MOUSE_FILTER_IGNORE
    margin.add_child(col)

    var top := HBoxContainer.new()
    top.mouse_filter = Control.MOUSE_FILTER_IGNORE
    col.add_child(top)

    # radio panel (top-left)
    radio_panel = _panel(Color(0.14, 0.16, 0.12, 0.88), 10, Color(1, 1, 1, 0.2), 2)
    radio_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
    top.add_child(radio_panel)
    var rv := VBoxContainer.new()
    rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
    radio_panel.add_child(rv)
    var rh := HBoxContainer.new()
    rh.mouse_filter = Control.MOUSE_FILTER_IGNORE
    rv.add_child(rh)
    radio_dot = ColorRect.new()
    radio_dot.custom_minimum_size = Vector2(8, 8)
    radio_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    radio_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
    rh.add_child(radio_dot)
    radio_title = _label("", 10, Color(1, 1, 1, 0.88))
    rh.add_child(radio_title)
    radio_text = _label("", 12, Color.GREEN)
    radio_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    radio_text.custom_minimum_size = Vector2(300, 0)
    rv.add_child(radio_text)

    var spacer := Control.new()
    spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
    top.add_child(spacer)

    # right column: objective + MENU, eye charge, stamina
    var rc := VBoxContainer.new()
    rc.mouse_filter = Control.MOUSE_FILTER_IGNORE
    rc.add_theme_constant_override("separation", 6)
    top.add_child(rc)

    var orow := HBoxContainer.new()
    orow.mouse_filter = Control.MOUSE_FILTER_IGNORE
    orow.alignment = BoxContainer.ALIGNMENT_END
    rc.add_child(orow)
    objective_panel = _panel(Color(0, 0, 0, 0.75), 8)
    orow.add_child(objective_panel)
    objective_label = _label("", 11, Color.CYAN)
    objective_panel.add_child(objective_label)
    var menu_btn := _button("MENU", 56, 28, 10, Color.WHITE, Color(1, 1, 1, 0.2))
    menu_btn.pressed.connect(func(): menu_pressed.emit())
    menu_btn.focus_mode = Control.FOCUS_NONE
    orow.add_child(menu_btn)

    var eye_row := _panel(Color(0, 0, 0, 0.75), 8)
    eye_row.size_flags_horizontal = Control.SIZE_SHRINK_END
    rc.add_child(eye_row)
    var eh := HBoxContainer.new()
    eh.mouse_filter = Control.MOUSE_FILTER_IGNORE
    eye_row.add_child(eh)
    eye_icon = _label("◉", 12, Color.CYAN)
    eh.add_child(eye_icon)
    eye_bar = _bar(Color.CYAN)
    eh.add_child(eye_bar)

    var st_row := _panel(Color(0, 0, 0, 0.75), 8)
    st_row.size_flags_horizontal = Control.SIZE_SHRINK_END
    rc.add_child(st_row)
    var sh := HBoxContainer.new()
    sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
    st_row.add_child(sh)
    sh.add_child(_label("⚡", 12, Color(0.0, 0.8, 0.65)))
    stamina_bar = _bar(Color(0.0, 0.8, 0.65))
    sh.add_child(stamina_bar)

    # prompt (centered under the top row)
    var prow := CenterContainer.new()
    prow.mouse_filter = Control.MOUSE_FILTER_IGNORE
    col.add_child(prow)
    prompt_panel = _panel(Color(0, 0, 0, 0.72), 8)
    prow.add_child(prompt_panel)
    prompt_label = _label("", 12, Color.WHITE)
    prompt_panel.add_child(prompt_label)

    var fill := Control.new()
    fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
    fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
    col.add_child(fill)

    var hint_panel := _panel(Color(0, 0, 0, 0.55), 8)
    hint_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    col.add_child(hint_panel)
    hint_label = _label("", 10, Color(1, 1, 1, 0.8), false)
    hint_panel.add_child(hint_label)


func _bar(fill: Color) -> ProgressBar:
    var b := ProgressBar.new()
    b.custom_minimum_size = Vector2(65, 8)
    b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    b.min_value = 0.0
    b.max_value = 1.0
    b.step = 0.0
    b.show_percentage = false
    b.mouse_filter = Control.MOUSE_FILTER_IGNORE
    b.add_theme_stylebox_override("background", _style(Color(1, 1, 1, 0.2), 4))
    b.add_theme_stylebox_override("fill", _style(fill, 4))
    return b


func _set_bar_fill(b: ProgressBar, c: Color) -> void:
    b.add_theme_stylebox_override("fill", _style(c, 4))


# --- ending overlays -----------------------------------------------------------------
func _build_ending() -> void:
    end_root = Control.new()
    _full(end_root)
    end_root.mouse_filter = Control.MOUSE_FILTER_STOP
    add_child(end_root)
    var bg := ColorRect.new()
    _full(bg)
    bg.color = Color(0, 0, 0, 0.88)
    end_root.add_child(bg)

    var center := CenterContainer.new()
    center.set_anchors_preset(Control.PRESET_FULL_RECT)
    end_root.add_child(center)
    var v := VBoxContainer.new()
    v.add_theme_constant_override("separation", 16)
    v.custom_minimum_size = Vector2(620, 0)
    center.add_child(v)

    end_title = _label("", 32, Color.RED)
    end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    v.add_child(end_title)
    end_sub = _label("", 15, Color(1, 1, 1, 0.9), false)
    end_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    end_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    v.add_child(end_sub)

    var row := HBoxContainer.new()
    row.alignment = BoxContainer.ALIGNMENT_CENTER
    row.add_theme_constant_override("separation", 12)
    v.add_child(row)
    end_retry = _button("RETRY CHECKPOINT", 190, 46, 13, Color.BLACK, Color.RED)
    end_retry.pressed.connect(func(): retry_pressed.emit())
    row.add_child(end_retry)
    end_menu = _button("MAIN MENU", 160, 46, 14, Color.WHITE, Color(1, 1, 1, 0.2))
    end_menu.pressed.connect(func(): menu_pressed.emit())
    row.add_child(end_menu)


# --- per-frame refresh ---------------------------------------------------------------
func _process(_delta: float) -> void:
    if game == null:
        return

    vignette_mat.set_shader_parameter("strength", 0.16 + game.danger_level * 0.34)
    vignette_mat.set_shader_parameter("view_size", Vector2(get_viewport().get_visible_rect().size))
    var fc: Color = game.screen_flash_color
    flash_rect.color = Color(fc.r, fc.g, fc.b, game.screen_flash_opacity)

    var state := "menu"
    if not game.is_in_main_menu:
        if game.act == GM.Act.ESCAPED:
            state = "escaped"
        elif game.act == GM.Act.GAME_OVER:
            state = "over"
        else:
            state = "hud"

    menu_root.visible = state == "menu"
    hud_root.visible = state == "hud"
    end_root.visible = state == "escaped" or state == "over"
    vignette_rect.visible = state == "hud" or state == "menu"

    if state != _last_state:
        _last_state = state
        match state:
            "menu":
                resume_btn.visible = game.can_resume()
                _style_new_button()
                _set_act_selector(false)
                (resume_btn if resume_btn.visible else new_btn).call_deferred("grab_focus")
            "escaped":
                end_title.text = "BEYOND THE SIGNAL"
                end_title.add_theme_color_override("font_color", Color.GREEN)
                end_sub.text = "Completed in %s — you survived the cliff fall, escaped the Toy Factory, Sewer Tunnels, Train Depot, Sunken Crypt, Whispering Timberland, Flooded Dam, Radio Observatory, and Final Gatehouse." % _fmt_time(game.elapsed_seconds)
                end_retry.visible = false
                end_menu.call_deferred("grab_focus")
            "over":
                end_title.text = "SIGNAL LOST"
                end_title.add_theme_color_override("font_color", Color.RED)
                end_sub.text = game.game_over_reason
                end_retry.visible = true
                end_retry.call_deferred("grab_focus")

    if state == "hud":
        _refresh_hud()


func _style_new_button() -> void:
    var can: bool = game.can_resume()
    var fg := Color.WHITE if can else Color.BLACK
    var bg := Color(1, 1, 1, 0.18) if can else Color.CYAN
    for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
        new_btn.add_theme_color_override(c, fg)
    new_btn.add_theme_stylebox_override("normal", _style(bg, 12, Color(0, 1, 1, 0.65), 2))
    new_btn.add_theme_stylebox_override("hover", _style(bg.lightened(0.12), 12, Color(0, 1, 1, 0.65), 2))
    new_btn.add_theme_stylebox_override("focus", _style(bg.lightened(0.2), 12, Color.WHITE, 3))


func _refresh_hud() -> void:
    var integ: float = game.radio_integrity
    if integ > 0.5:
        radio_dot.color = Color.GREEN
    elif game.is_muffling_radio:
        radio_dot.color = Color.YELLOW
    else:
        radio_dot.color = Color.RED
    radio_title.text = " %s • %s" % [GM.act_title(game.act), _fmt_time(game.elapsed_seconds)]
    radio_text.text = game.radio_text
    radio_text.add_theme_color_override("font_color", Color.GREEN if integ > 0.5 else Color.ORANGE)

    var alert: bool = game.danger_level > 0.65 and not game.is_muffling_radio
    radio_panel.add_theme_stylebox_override("panel",
        _style(Color(0.14, 0.16, 0.12, 0.88), 10, Color.RED if alert else Color(1, 1, 1, 0.2), 2))

    objective_panel.visible = game.objective_target > 0
    objective_label.text = "%s: %d/%d" % [game.objective_label, game.objective_current, game.objective_target]

    eye_bar.value = game.eye_charge
    _set_bar_fill(eye_bar, Color.YELLOW if game.is_eye_focusing else Color.CYAN)
    eye_icon.add_theme_color_override("font_color", Color.CYAN if game.has_eyeball_equipped else Color.GRAY)
    stamina_bar.value = game.stamina

    prompt_panel.visible = game.prompt_text != ""
    prompt_label.text = game.prompt_text

    var tools: bool = game.act != GM.Act.CLIFF_ESCAPE and game.act != GM.Act.SHORELINE_AFTERMATH
    var eye_state := "HELD" if game.has_eyeball_equipped else "BAG"
    var s := "MOVE: WASD / L-stick    LOOK: mouse / R-stick    JUMP: Space / Cross    SPRINT: Shift / L3    EYE %s: Tab / Square" % eye_state
    if tools:
        s += "    EYE BEAM: F / R2    MUFFLE RADIO: Q / L2"
    s += "    MENU: Esc / Options"
    hint_label.text = s
