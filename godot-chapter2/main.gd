extends Node3D
## Port of Chapter2SceneView.swift (SceneCoordinator) for Godot 4.3+.
## Scene building, per-frame update logic, speeds, bounds, distances and messages
## are copied from the Swift code. Touch controls were replaced by gamepad/keyboard/mouse.

const GM = preload("res://game_model.gd")
const SK = preload("res://sk.gd")
const PM = preload("res://player_movement.gd")
const CC = preload("res://cast_controller.gd")
const SE = preload("res://sound_engine.gd")
const HudScript = preload("res://hud.gd")

var game = GM.new()
var movement = PM.new()
var cast = CC.new()
var sound: Node
var hud: CanvasLayer

var player_node := Node3D.new()
var camera_node := Camera3D.new()
var ocean_node := MeshInstance3D.new()
var door_pivot := Node3D.new()
var world_env := WorldEnvironment.new()
var env := Environment.new()

var wall_nodes: Array = []      # {cabinet, indicator, lever, activated}
var beacon_nodes: Array = []    # {beacon, light_mat, activated}
var wavy_grass: Array = []      # {node, base_roll, phase}
var wavy_leaf: Array = []       # {node, base_pitch, base_roll, phase}

var door_triggered := false
var current_next_act: int = GM.Act.SHORELINE_AFTERMATH

var cliff_sequence_triggered := false
var lisa_fall_progress := 0.0
var player_fall_velocity := 0.0
var is_player_falling := false

var time_acc := 0.0
var first_frame := true
var flash_tween: Tween


# =============================================================================
# setup
# =============================================================================
func _ready() -> void:
    _setup_input()
    sound = SE.new()
    add_child(sound)

    env.glow_enabled = true               # camera.bloomIntensity 0.35 / threshold 0.9
    env.glow_intensity = 0.35
    env.glow_hdr_threshold = 0.9
    world_env.environment = env
    add_child(world_env)

    _setup_camera_and_player()

    hud = HudScript.new()
    hud.setup(game)
    add_child(hud)
    hud.new_game_pressed.connect(_handle_start_new_act1)
    hud.resume_pressed.connect(_handle_resume)
    hud.menu_pressed.connect(_handle_enter_menu_backdrop)
    hud.jump_to_act_pressed.connect(_handle_jump_to_act)
    hud.retry_pressed.connect(_handle_checkpoint_retry)

    _build_main_menu_safe_backdrop()


func _act(action: String, keys: Array, buttons: Array, axes: Array = [], mouse: Array = []) -> void:
    if InputMap.has_action(action):
        return
    InputMap.add_action(action, 0.25)
    for k in keys:
        var ek := InputEventKey.new()
        ek.physical_keycode = k
        InputMap.action_add_event(action, ek)
    for b in buttons:
        var eb := InputEventJoypadButton.new()
        eb.button_index = b
        InputMap.action_add_event(action, eb)
    for a in axes:
        var em := InputEventJoypadMotion.new()
        em.axis = a[0]
        em.axis_value = a[1]
        InputMap.action_add_event(action, em)
    for m in mouse:
        var emb := InputEventMouseButton.new()
        emb.button_index = m
        InputMap.action_add_event(action, emb)


func _setup_input() -> void:
    _act("move_forward", [KEY_W, KEY_UP], [], [[JOY_AXIS_LEFT_Y, -1.0]])
    _act("move_back", [KEY_S, KEY_DOWN], [], [[JOY_AXIS_LEFT_Y, 1.0]])
    _act("move_left", [KEY_A, KEY_LEFT], [], [[JOY_AXIS_LEFT_X, -1.0]])
    _act("move_right", [KEY_D, KEY_RIGHT], [], [[JOY_AXIS_LEFT_X, 1.0]])
    _act("look_left", [], [], [[JOY_AXIS_RIGHT_X, -1.0]])
    _act("look_right", [], [], [[JOY_AXIS_RIGHT_X, 1.0]])
    _act("look_up", [], [], [[JOY_AXIS_RIGHT_Y, -1.0]])
    _act("look_down", [], [], [[JOY_AXIS_RIGHT_Y, 1.0]])
    _act("jump", [KEY_SPACE], [JOY_BUTTON_A])                                  # JUMP      (Cross)
    _act("sprint", [KEY_SHIFT], [JOY_BUTTON_LEFT_STICK])                       # SPRINT    (L3)
    _act("eye_beam", [KEY_F], [JOY_BUTTON_RIGHT_SHOULDER], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]], [MOUSE_BUTTON_RIGHT])  # EYE BEAM (R2/R1)
    _act("muffle", [KEY_Q], [JOY_BUTTON_LEFT_SHOULDER], [[JOY_AXIS_TRIGGER_LEFT, 1.0]])                           # MUFFLE RADIO (L2/L1)
    _act("toggle_eye", [KEY_TAB], [JOY_BUTTON_X])                              # HELD / BAG (Square)
    _act("menu", [KEY_ESCAPE], [JOY_BUTTON_START])                             # MENU (Options)


func _setup_camera_and_player() -> void:
    camera_node.fov = 76.0
    camera_node.near = 0.05
    camera_node.far = 300.0
    camera_node.position = Vector3(0, 1.65, 0)
    player_node.add_child(camera_node)
    camera_node.current = true
    add_child(player_node)


# =============================================================================
# menu / flow handlers (NotificationCenter in Swift -> HUD signals)
# =============================================================================
func _handle_enter_menu_backdrop() -> void:
    sound.update_static(0.0, false, false)
    game.is_muffling_radio = false
    game.is_eye_focusing = false
    game.danger_level = 0.05
    game.is_in_main_menu = true
    _build_main_menu_safe_backdrop()


func _handle_start_new_act1() -> void:
    sound.update_static(0.0, false, false)
    game.prepare_new_game_at_act1()
    load_act(GM.Act.CLIFF_ESCAPE, false)


func _reset_run_flags() -> void:
    game.screen_flash_opacity = 0.0
    game.is_muffling_radio = false
    game.is_eye_focusing = false
    game.stamina = 1.0
    game.eye_charge = 1.0
    game.is_grounded = true


func _handle_resume() -> void:
    sound.update_static(0.0, false, false)
    var target: int = GM.Act.CLIFF_ESCAPE
    if game.has_active_run and game.act != GM.Act.GAME_OVER and game.act != GM.Act.ESCAPED:
        target = game.act
    elif game.saved_checkpoint_act != 0:
        target = game.saved_checkpoint_act
    _reset_run_flags()
    game.has_active_run = true
    game.is_in_main_menu = false
    game.act = target
    load_act(target, false)


func _handle_jump_to_act(target: int) -> void:
    sound.update_static(0.0, false, false)
    _reset_run_flags()
    game.has_active_run = true
    game.is_in_main_menu = false
    game.act = target
    load_act(target, true)


func _handle_checkpoint_retry() -> void:
    sound.update_static(0.0, false, false)
    var target: int = game.saved_checkpoint_act if game.saved_checkpoint_act != 0 else game.act
    _reset_run_flags()
    game.act = target
    load_act(target, false)


# =============================================================================
# act table
# =============================================================================
func _act_config(target: int) -> Dictionary:
    var hp := PI / 2.0
    if target == GM.Act.TOY_FACTORY:
        return {"kind": "enclosed", "arena": 80.0, "door_z": -39.6, "obj": "BREAKERS",
            "title": "TOY FACTORY — FLIP 6 ASSEMBLY LINE BREAKERS",
            "radio": "CONVEYOR HUM... 6 FACTORY BREAKERS LEFT", "next": GM.Act.SEWER_TUNNELS,
            "breakers": [
                [Vector3(-25, 1.35, -39.35), 0.0], [Vector3(25, 1.35, -39.35), 0.0],
                [Vector3(39.35, 1.35, -18), -hp], [Vector3(39.35, 1.35, 16), -hp],
                [Vector3(-39.35, 1.35, -18), hp], [Vector3(-39.35, 1.35, 16), hp]]}
    if target == GM.Act.SEWER_TUNNELS:
        return {"kind": "open", "arena": 84.0, "door_z": -41.6, "obj": "VALVES",
            "title": "SEWER TUNNELS — DRAIN 5 FLOODGATE VALVES",
            "radio": "ECHOING WATER... 5 VALVES LEFT", "next": GM.Act.TRAIN_DEPOT,
            "nodes": [Vector3(-30, 0, -28), Vector3(30, 0, -28), Vector3(-30, 0, 14), Vector3(30, 0, 14), Vector3(0, 0, -8)]}
    if target == GM.Act.TRAIN_DEPOT:
        return {"kind": "enclosed", "arena": 86.0, "door_z": -42.6, "obj": "SWITCHES",
            "title": "TRAIN DEPOT — THROW 6 RAILWAY TRACK SWITCHES",
            "radio": "STATIC ON RAILS... 6 SWITCHES LEFT", "next": GM.Act.SUNKEN_CRYPT,
            "breakers": [
                [Vector3(-28, 1.35, -42.35), 0.0], [Vector3(28, 1.35, -42.35), 0.0],
                [Vector3(42.35, 1.35, -20), -hp], [Vector3(42.35, 1.35, 14), -hp],
                [Vector3(-42.35, 1.35, -20), hp], [Vector3(-42.35, 1.35, 14), hp]]}
    if target == GM.Act.SUNKEN_CRYPT:
        return {"kind": "open", "arena": 88.0, "door_z": -43.6, "obj": "BRAZIERS",
            "title": "SUNKEN CRYPT — IGNITE 6 STONE ALTAR BRAZIERS",
            "radio": "HOLLOW ECHO... 6 BRAZIERS LEFT", "next": GM.Act.WHISPERING_TIMBERLAND,
            "nodes": [Vector3(-32, 0, -30), Vector3(32, 0, -30), Vector3(-32, 0, 12), Vector3(32, 0, 12), Vector3(0, 0, -24), Vector3(0, 0, 18)]}
    if target == GM.Act.WHISPERING_TIMBERLAND:
        return {"kind": "open", "arena": 90.0, "door_z": -44.6, "obj": "PYLONS",
            "title": "WHISPERING TIMBERLAND — POWER 6 FOREST PYLONS",
            "radio": "WIND IN PINES... 6 PYLONS LEFT", "next": GM.Act.FLOODED_DAM,
            "nodes": [Vector3(-34, 0, -32), Vector3(34, 0, -32), Vector3(-34, 0, 0), Vector3(34, 0, 0), Vector3(-34, 0, 24), Vector3(34, 0, 24)]}
    if target == GM.Act.FLOODED_DAM:
        return {"kind": "enclosed", "arena": 90.0, "door_z": -44.6, "obj": "TURBINES",
            "title": "FLOODED DAM — OVERCLOCK 7 TURBINE CONSOLES",
            "radio": "TURBINE ROAR... 7 CONSOLES LEFT", "next": GM.Act.RADIO_OBSERVATORY,
            "breakers": [
                [Vector3(-28, 1.35, -44.35), 0.0], [Vector3(28, 1.35, -44.35), 0.0],
                [Vector3(44.35, 1.35, -24), -hp], [Vector3(44.35, 1.35, 0), -hp], [Vector3(44.35, 1.35, 22), -hp],
                [Vector3(-44.35, 1.35, -22), hp], [Vector3(-44.35, 1.35, 22), hp]]}
    if target == GM.Act.RADIO_OBSERVATORY:
        return {"kind": "open", "arena": 92.0, "door_z": -45.6, "obj": "RELAYS",
            "title": "RADIO OBSERVATORY — ALIGN 7 DISH RELAY TERMINALS",
            "radio": "DISH FEEDBACK... 7 RELAYS LEFT", "next": GM.Act.FINAL_GATE_BREACH,
            "nodes": [Vector3(-34, 0, -34), Vector3(34, 0, -34), Vector3(-24, 0, -10), Vector3(24, 0, -10),
                Vector3(-24, 0, 16), Vector3(24, 0, 16), Vector3(0, 0, -24)]}
    if target == GM.Act.FINAL_GATE_BREACH:
        return {"kind": "enclosed", "arena": 92.0, "door_z": -45.6, "obj": "LOCKS",
            "title": "FINAL GATEHOUSE — UNLOCK 8 PERIMETER BREAKERS",
            "radio": "FINAL LOCKDOWN... 8 LOCKS LEFT", "next": GM.Act.ESCAPED,
            "breakers": [
                [Vector3(-30, 1.35, -45.35), 0.0], [Vector3(30, 1.35, -45.35), 0.0],
                [Vector3(45.35, 1.35, -24), -hp], [Vector3(45.35, 1.35, 0), -hp], [Vector3(45.35, 1.35, 22), -hp],
                [Vector3(-45.35, 1.35, -24), hp], [Vector3(-45.35, 1.35, 0), hp], [Vector3(-45.35, 1.35, 22), hp]]}
    return {}


func load_act(target: int, save_checkpoint: bool) -> void:
    cliff_sequence_triggered = false
    lisa_fall_progress = 0.0
    player_fall_velocity = 0.0
    is_player_falling = false
    door_triggered = false
    movement = PM.new()
    movement.pitch = -0.10

    if save_checkpoint:
        game.save_checkpoint(target)

    if target == GM.Act.CLIFF_ESCAPE:
        _build_cliffside_act()
    elif target == GM.Act.SHORELINE_AFTERMATH:
        _build_shoreline_act()
    else:
        var cfg := _act_config(target)
        if cfg.is_empty():
            return
        if cfg["kind"] == "enclosed":
            _build_enclosed_act(target, cfg)
        else:
            _build_open_act(target, cfg)


# =============================================================================
# shared scene helpers
# =============================================================================
func _clear_world_nodes() -> void:
    var keep: Array = cast.persistent_nodes()
    keep.append(ocean_node)
    keep.append(door_pivot)
    for child in get_children():
        if child == player_node or child == world_env or child == sound or child == hud:
            continue
        remove_child(child)
        if not (child in keep):
            child.queue_free()
    for c in camera_node.get_children():
        camera_node.remove_child(c)
    wall_nodes.clear()
    beacon_nodes.clear()
    wavy_grass.clear()
    wavy_leaf.clear()


func _set_env(bg: Color, fog_col: Color, fog_start: float, fog_end: float, amb_col: Color, amb_intensity: float) -> void:
    env.background_mode = Environment.BG_COLOR
    env.background_color = bg
    env.fog_enabled = true
    env.fog_mode = Environment.FOG_MODE_DEPTH
    env.fog_light_color = fog_col
    env.fog_depth_begin = fog_start
    env.fog_depth_end = fog_end
    env.fog_density = 1.0
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = amb_col
    env.ambient_light_energy = amb_intensity / 1000.0


func _add_sun(color: Color, intensity: float, rot: Vector3) -> void:
    var sun := DirectionalLight3D.new()
    sun.light_color = color
    sun.light_energy = intensity / 1000.0
    sun.shadow_enabled = true
    sun.rotation = rot
    add_child(sun)


func _fade_flash_out() -> void:
    if flash_tween != null and flash_tween.is_valid():
        flash_tween.kill()
    flash_tween = create_tween()
    flash_tween.tween_property(game, "screen_flash_opacity", 0.0, 0.8).set_ease(Tween.EASE_OUT)


func _set_flash(opacity: float) -> void:
    if flash_tween != null and flash_tween.is_valid():
        flash_tween.kill()
    game.screen_flash_color = Color.BLACK
    game.screen_flash_opacity = opacity


func _open_door_anim() -> void:
    var tw := create_tween()
    tw.tween_property(door_pivot, "rotation:y", -PI * 0.55, 0.75)


func _place_player(pos: Vector3, yaw: float, pitch: float) -> void:
    player_node.position = pos
    movement.yaw = yaw
    movement.pitch = pitch
    camera_node.rotation = Vector3(pitch, yaw, 0.0)


func _add_wavy_grass_tufts(count: int, x_min: float, x_max: float, z_min: float, z_max: float, y_base: float) -> void:
    var blade_mats := [SK.pbr(Color(0.17, 0.36, 0.11), 0.85), SK.pbr(Color(0.27, 0.45, 0.15), 0.85)]
    for i in count:
        var tuft := Node3D.new()
        tuft.position = Vector3(randf_range(x_min, x_max), y_base, randf_range(z_min, z_max))
        for b in 4:
            var angle := float(b) * (PI * 0.5) + float(i) * 0.3
            SK.add(tuft, SK.cone(0.004, 0.034, randf_range(0.24, 0.45)), blade_mats[(i + b) % 2],
                Vector3(cos(angle) * 0.04, 0.15, sin(angle) * 0.04),
                Vector3(cos(angle) * 0.25, angle, sin(angle) * 0.25))
        add_child(tuft)
        wavy_grass.append({"node": tuft, "base_roll": 0.0, "phase": float(i) * 0.65})


func _add_pine_tree(pos: Vector3, trunk_mat: Material, foliage_mat: Material) -> void:
    var tree := Node3D.new()
    tree.position = pos
    SK.add(tree, SK.cylinder(0.32, 5.5), trunk_mat, Vector3(0, 2.75, 0))
    var leaf_cluster := Node3D.new()
    leaf_cluster.position = Vector3(0, 5.4, 0)
    for tier in 2:
        SK.add(leaf_cluster, SK.cone(0.15, 2.2 - float(tier) * 0.45, 3.4), foliage_mat, Vector3(0, float(tier) * 1.45, 0))
    tree.add_child(leaf_cluster)
    add_child(tree)
    wavy_leaf.append({"node": leaf_cluster, "base_pitch": 0.0, "base_roll": 0.0, "phase": pos.x * 0.4 + pos.z * 0.2})


func _update_wavy_foliage(t: float) -> void:
    for item in wavy_grass:
        var n: Node3D = item["node"]
        n.rotation.z = item["base_roll"] + sin(t * 2.4 + item["phase"]) * 0.16
        n.rotation.x = cos(t * 1.9 + item["phase"]) * 0.10
    for leaf in wavy_leaf:
        var n2: Node3D = leaf["node"]
        n2.rotation.x = leaf["base_pitch"] + sin(t * 2.1 + leaf["phase"]) * 0.12
        n2.rotation.z = leaf["base_roll"] + cos(t * 2.6 + leaf["phase"]) * 0.15


func _build_detailed_doorway(pos: Vector3, pivot: Node3D, door_color: Color, width_total: float) -> void:
    var wall_mat := SK.pbr(Color(0.15, 0.16, 0.18), 0.82)
    var frame_mat := SK.pbr(Color(0.25, 0.26, 0.28), 0.35, 0.75)
    var door_mat := SK.pbr(door_color, 0.48, 0.45)
    var steel_mat := SK.pbr(Color(0.72, 0.72, 0.74), 0.24, 0.88)

    SK.add(self, SK.box(width_total, 8.0, 0.9), wall_mat, Vector3(pos.x, 4.0, pos.z))
    for x_jamb in [-1.22, 1.22]:
        SK.add(self, SK.box(0.18, 3.5, 1.02), frame_mat, Vector3(pos.x + x_jamb, 1.75, pos.z))
    SK.add(self, SK.box(2.62, 0.2, 1.02), frame_mat, Vector3(pos.x, 3.55, pos.z))

    SK.clear_children(pivot)
    if pivot.get_parent() != null:
        pivot.get_parent().remove_child(pivot)
    pivot.position = Vector3(pos.x - 1.12, 0, pos.z + 0.50)
    pivot.rotation = Vector3.ZERO

    SK.add(pivot, SK.box(2.24, 3.4, 0.16), door_mat, Vector3(1.12, 1.7, 0))
    SK.add(pivot, SK.box(2.04, 0.55, 0.19), steel_mat, Vector3(1.12, 0.35, 0))
    SK.add(pivot, SK.box(0.12, 0.42, 0.24), steel_mat, Vector3(1.98, 1.45, 0.14))
    add_child(pivot)


func _set_ocean(size: float, color: Color, rough: float, pos: Vector3) -> void:
    ocean_node.mesh = SK.quad(size, size)
    ocean_node.material_override = SK.pbr(color, rough)
    ocean_node.rotation = Vector3(-PI / 2.0, 0, 0)
    ocean_node.position = pos
    add_child(ocean_node)


# =============================================================================
# main menu backdrop
# =============================================================================
func _build_main_menu_safe_backdrop() -> void:
    _clear_world_nodes()
    var night := Color(0.04, 0.06, 0.14)
    _set_env(night, night, 14.0, 85.0, Color(0.28, 0.38, 0.54), 350.0)

    var stone := SK.pbr(Color(0.12, 0.18, 0.15), 0.88)
    var rail := SK.pbr(Color(0.24, 0.27, 0.32), 0.4, 0.7)

    SK.add(self, SK.box(56, 1.2, 56), stone, Vector3(0, -0.6, -14))
    for side_x in [-16.0, 16.0]:
        SK.add(self, SK.box(0.6, 1.1, 42), rail, Vector3(side_x, 0.55, -14))

    _add_wavy_grass_tufts(150, -14.0, 14.0, -32.0, 2.0, 0.0)

    SK.add(self, SK.cylinder(0.14, 2.2), rail, Vector3(0, 1.1, -18))
    SK.add(self, SK.sphere(0.32), SK.glow(Color.CYAN), Vector3(0, 2.35, -18))

    player_node.position = Vector3(0, 0, 2)
    movement.yaw = 0.0
    movement.pitch = -0.05
    camera_node.position = Vector3(0, 1.65, 0)
    camera_node.rotation = Vector3(movement.pitch, movement.yaw, 0.0)


# =============================================================================
# ACT I: cliffside ridge
# =============================================================================
func _build_cliffside_act() -> void:
    _clear_world_nodes()
    _set_env(Color(0.44, 0.70, 0.94), Color(0.62, 0.80, 0.95), 30.0, 150.0, Color(0.68, 0.82, 0.98), 520.0)
    _add_sun(Color(1.0, 0.96, 0.86), 1350.0, Vector3(-PI / 4.2, PI / 5.0, 0))

    var rock := SK.pbr(Color(0.34, 0.31, 0.28), 0.88)
    var grass := SK.pbr(Color(0.22, 0.39, 0.15), 0.92)
    var wood := SK.pbr(Color(0.24, 0.15, 0.09), 0.85)
    var pine := SK.pbr(Color(0.10, 0.28, 0.13), 0.85)

    SK.add(self, SK.box(12, 18, 64), rock, Vector3(0, -9, -27))
    SK.add(self, SK.box(10.6, 0.35, 63.5), grass, Vector3(0, 0.05, -27.2))

    for side_x in [-5.1, 5.1]:
        SK.add(self, SK.box(0.45, 0.55, 62), rock, Vector3(side_x, 0.25, -27.0))
    for z_tree in [-6.0, -18.0, -30.0, -42.0, -52.0]:
        _add_pine_tree(Vector3(-4.3, 0.2, z_tree), wood, pine)
        _add_pine_tree(Vector3(4.3, 0.2, z_tree - 4.0), wood, pine)

    for log_z in [-24.0, -38.0, -49.0]:
        var lx := -1.4 if log_z == -38.0 else 1.4
        SK.add(self, SK.cylinder(0.25, 4.2), wood, Vector3(lx, 0.36, log_z), Vector3(0, 0, PI / 2.0))

    _add_wavy_grass_tufts(160, -4.4, 4.4, -57.0, 2.0, 0.22)

    for idx in range(-14, 15):
        var boulder := SK.add(self, SK.sphere(randf_range(1.0, 2.3)), rock,
            Vector3(float(idx) * 2.2, -13.6, -59.5 + randf_range(-3.0, 2.0)))
        boulder.scale = Vector3(1.25, 0.72, 1.1)

    _set_ocean(320.0, Color(0.07, 0.36, 0.56, 0.92), 0.14, Vector3(0, -14.2, -90))

    cast.build_held_eyeball(camera_node)
    cast.build_monster_lisa(self)
    # Lisa spawns ahead & off to the left so she isn't in your face on frame 1
    cast.monster_lisa_node.position = Vector3(-2.4, 0, -20.0)

    _place_player(Vector3(0, 0, 2), 0.0, -0.14)

    game.act = GM.Act.CLIFF_ESCAPE
    game.radio_integrity = 1.0
    game.radio_text = "OLIVE RADIO: [ONLINE]"
    game.objective_current = 0
    game.objective_target = 1
    game.objective_label = "CLIFF LEDGE"
    game.prompt_text = "SPRINT & JUMP OVER LOGS TOWARD THE CLIFF LEDGE"


# =============================================================================
# ACT II: bloodied shore
# =============================================================================
func _build_shoreline_act() -> void:
    _clear_world_nodes()
    # the Swift act has a sun but no ambient light node
    _set_env(Color(0.36, 0.58, 0.78), Color(0.45, 0.62, 0.78), 20.0, 100.0, Color.BLACK, 0.0)
    _add_sun(Color(1.0, 0.94, 0.82), 1100.0, Vector3(-PI / 3.5, PI / 6.0, 0))

    var rock := SK.pbr(Color(0.22, 0.22, 0.24), 0.45)
    var timber := SK.pbr(Color(0.25, 0.17, 0.11), 0.85)

    SK.add(self, SK.box(48, 1.5, 56), rock, Vector3(0, -0.75, -18))
    for side_x in [-23.5, 23.5]:
        SK.add(self, SK.box(3.0, 9.0, 56), rock, Vector3(side_x, 4.2, -18))
    for i in 10:
        var r := SK.add(self, SK.sphere(randf_range(1.1, 2.2)), rock, Vector3(
            (-14.0 - float(i) * 0.6) if i % 2 == 0 else (12.0 + float(i) * 0.6),
            0.3, -34.0 + float(i) * 3.4))
        r.scale = Vector3(1.3, 0.75, 1.1)
    for z_post in [-28.0, -16.0, -4.0, 6.0]:
        SK.add(self, SK.cylinder(0.22, 3.4), timber, Vector3(7.5, 1.5, z_post))

    _add_wavy_grass_tufts(100, -18.0, 18.0, -36.0, 4.0, 0.0)

    _set_ocean(260.0, Color(0.06, 0.32, 0.50, 0.92), 0.15, Vector3(0, -0.3, 138))

    cast.place_dead_monster_lisa_on_rocks(self, Vector3(-4.5, 0.05, 1.0))
    _build_detailed_doorway(Vector3(0, 0, -42), door_pivot, Color(0.34, 0.15, 0.13), 48.0)
    cast.build_held_eyeball(camera_node)

    _place_player(Vector3(0, 0, 4), 0.0, -0.06)

    game.act = GM.Act.SHORELINE_AFTERMATH
    game.radio_integrity = 0.15
    game.radio_text = "*CRACK-KZZT* [BROKEN RADIO]"
    game.objective_current = 0
    game.objective_target = 1
    game.objective_label = "FACTORY DOORS"
    game.prompt_text = "LISA IS DEAD ON THE ROCKS — WALK TO THE FACTORY DOORS"
    _fade_flash_out()


# =============================================================================
# enclosed acts (toy factory, train depot, flooded dam, final gatehouse)
# =============================================================================
func _build_enclosed_act(act_type: int, cfg: Dictionary) -> void:
    _clear_world_nodes()
    current_next_act = cfg["next"]
    var arena: float = cfg["arena"]

    var bg_col: Color
    var floor_col: Color
    var trim_col: Color
    var prop_col: Color
    if act_type == GM.Act.TOY_FACTORY:
        bg_col = Color(0.06, 0.04, 0.05); floor_col = Color(0.18, 0.15, 0.14)
        trim_col = Color(0.72, 0.56, 0.12); prop_col = Color(0.58, 0.16, 0.16)
    elif act_type == GM.Act.TRAIN_DEPOT:
        bg_col = Color(0.04, 0.05, 0.08); floor_col = Color(0.13, 0.14, 0.16)
        trim_col = Color(0.45, 0.48, 0.52); prop_col = Color(0.16, 0.26, 0.38)
    elif act_type == GM.Act.FLOODED_DAM:
        bg_col = Color(0.03, 0.07, 0.09); floor_col = Color(0.12, 0.18, 0.20)
        trim_col = Color(0.18, 0.55, 0.62); prop_col = Color(0.22, 0.34, 0.36)
    else:
        bg_col = Color(0.05, 0.04, 0.06); floor_col = Color(0.15, 0.16, 0.18)
        trim_col = Color(0.65, 0.22, 0.18); prop_col = Color(0.26, 0.22, 0.20)

    _set_env(bg_col, bg_col, 9.0, 46.0, Color(0.28, 0.30, 0.34), 320.0)

    var floor_mat := SK.pbr(floor_col, 0.42)
    var trim_mat := SK.pbr(trim_col, 0.38, 0.65)
    SK.add(self, SK.box(arena, 0.5, arena), floor_mat, Vector3(0, -0.25, 0))

    for lane_x in [-16.0, 0.0, 16.0]:
        SK.add(self, SK.box(0.28, 0.04, arena - 6.0), trim_mat, Vector3(lane_x, 0.02, 0))

    var half := arena * 0.5
    var wall_mat := SK.pbr(Color(0.13, 0.14, 0.16), 0.85)
    SK.add(self, SK.box(arena, 7.5, 0.8), wall_mat, Vector3(0, 3.75, half))
    SK.add(self, SK.box(0.8, 7.5, arena), wall_mat, Vector3(-half, 3.75, 0))
    SK.add(self, SK.box(0.8, 7.5, arena), wall_mat, Vector3(half, 3.75, 0))

    var girder_mat := SK.pbr(Color(0.19, 0.20, 0.23), 0.4, 0.75)
    var z_beam := -half + 8.0
    while z_beam <= half - 8.0 + 0.001:
        SK.add(self, SK.box(arena, 0.55, 0.65), girder_mat, Vector3(0, 7.2, z_beam))
        for side_x in [-half + 0.55, half - 0.55]:
            SK.add(self, SK.box(0.4, 7.2, 0.5), girder_mat, Vector3(side_x, 3.6, z_beam))
        z_beam += 14.0

    var prop_mat := SK.pbr(prop_col, 0.55)
    for row_x in [-16.0, 16.0]:
        var block_len := 18.0 if act_type == GM.Act.TRAIN_DEPOT else 12.0
        var block_height := 3.2 if act_type == GM.Act.TRAIN_DEPOT else 1.4
        SK.add(self, SK.box(3.4, block_height, block_len), prop_mat, Vector3(row_x, block_height * 0.5, -6))
        SK.add(self, SK.box(3.55, 0.22, block_len + 0.2), trim_mat, Vector3(row_x, block_height + 0.1, -6))

    _build_detailed_doorway(Vector3(0, 0, cfg["door_z"]), door_pivot, Color(0.18, 0.34, 0.24), arena)

    for item in cfg["breakers"]:
        var parts := _build_proud_wall_breaker(item[0], item[1])
        add_child(parts["cabinet"])
        wall_nodes.append({"cabinet": parts["cabinet"], "indicator": parts["indicator"], "lever": parts["lever"], "activated": false})

    cast.spawn_studio_cast(self, camera_node, Vector3(-28, 0, -26), Vector3(28, 0, -26))
    _place_player(Vector3(0, 0, half - 4.0), 0.0, 0.0)

    game.act = act_type
    game.radio_integrity = 0.15
    game.objective_current = 0
    game.objective_target = cfg["breakers"].size()
    game.objective_label = cfg["obj"]
    game.radio_text = cfg["radio"]
    game.prompt_text = cfg["title"]
    _fade_flash_out()


# =============================================================================
# open acts (sewer, crypt, timberland, observatory)
# =============================================================================
func _build_open_act(act_type: int, cfg: Dictionary) -> void:
    _clear_world_nodes()
    current_next_act = cfg["next"]
    var arena: float = cfg["arena"]

    var sky_col: Color
    var ground_col: Color
    var orb_col: Color
    if act_type == GM.Act.SEWER_TUNNELS:
        sky_col = Color(0.04, 0.08, 0.06); ground_col = Color(0.10, 0.15, 0.12); orb_col = Color.CYAN
    elif act_type == GM.Act.SUNKEN_CRYPT:
        sky_col = Color(0.07, 0.05, 0.09); ground_col = Color(0.16, 0.14, 0.18); orb_col = Color.ORANGE
    elif act_type == GM.Act.RADIO_OBSERVATORY:
        sky_col = Color(0.03, 0.05, 0.12); ground_col = Color(0.11, 0.14, 0.20); orb_col = Color.YELLOW
    else:
        sky_col = Color(0.06, 0.11, 0.09); ground_col = Color(0.12, 0.22, 0.09); orb_col = Color.ORANGE

    _set_env(sky_col, sky_col, 9.0, 46.0, Color(0.28, 0.34, 0.30), 300.0)

    SK.add(self, SK.box(arena, 0.6, arena), SK.pbr(ground_col, 0.88), Vector3(0, -0.3, 0))

    var half := arena * 0.5
    var wall_mat := SK.pbr(Color(0.14, 0.16, 0.15), 0.88)
    SK.add(self, SK.box(arena, 7.5, 0.8), wall_mat, Vector3(0, 3.75, half))
    SK.add(self, SK.box(0.8, 7.5, arena), wall_mat, Vector3(-half, 3.75, 0))
    SK.add(self, SK.box(0.8, 7.5, arena), wall_mat, Vector3(half, 3.75, 0))

    var span := arena * 0.44
    if act_type == GM.Act.WHISPERING_TIMBERLAND or act_type == GM.Act.RADIO_OBSERVATORY:
        _add_wavy_grass_tufts(220, -span, span, -span, span, 0.0)

    var pillar_color := Color(0.18, 0.12, 0.08) if act_type == GM.Act.WHISPERING_TIMBERLAND else Color(0.22, 0.23, 0.26)
    var pillar_mat := SK.pbr(pillar_color, 0.85)
    var foliage_mat := SK.pbr(Color(0.09, 0.26, 0.12), 0.85)

    for i in 22:
        var angle := float(i) * 0.68
        var radius := float(i % 3 + 1) * (span * 0.29)
        var landmark := Node3D.new()
        landmark.position = Vector3(cos(angle) * radius, 0, sin(angle) * radius)

        var col_radius := 0.65 if (act_type == GM.Act.SUNKEN_CRYPT or act_type == GM.Act.SEWER_TUNNELS) else 0.38
        SK.add(landmark, SK.cylinder(col_radius, 6.5), pillar_mat, Vector3(0, 3.25, 0))

        if act_type == GM.Act.WHISPERING_TIMBERLAND:
            var leaf_cluster := Node3D.new()
            leaf_cluster.position = Vector3(0, 6.2, 0)
            SK.add(leaf_cluster, SK.cone(0.2, 2.35, 4.5), foliage_mat)
            landmark.add_child(leaf_cluster)
            wavy_leaf.append({"node": leaf_cluster, "base_pitch": 0.0, "base_roll": 0.0, "phase": float(i) * 0.8})
        elif act_type == GM.Act.RADIO_OBSERVATORY:
            SK.add(landmark, SK.cone(1.6, 0.3, 1.1), pillar_mat, Vector3(0, 6.7, 0), Vector3(0.45, float(i), 0))
        else:
            SK.add(landmark, SK.box(1.65, 0.45, 1.65), pillar_mat, Vector3(0, 6.45, 0))

        add_child(landmark)

    for pos in cfg["nodes"]:
        var node_obj := Node3D.new()
        node_obj.position = pos
        SK.add(node_obj, SK.cylinder(0.55, 0.25), pillar_mat, Vector3(0, 0.125, 0))
        SK.add(node_obj, SK.cylinder(0.15, 2.2), pillar_mat, Vector3(0, 1.1, 0))
        var light_mat := SK.glow(orb_col)
        SK.add(node_obj, SK.sphere(0.24), light_mat, Vector3(0, 2.35, 0))
        add_child(node_obj)
        beacon_nodes.append({"beacon": node_obj, "light_mat": light_mat, "activated": false})

    _build_detailed_doorway(Vector3(0, 0, cfg["door_z"]), door_pivot, Color(0.28, 0.20, 0.12), arena)

    cast.spawn_forest_cast(self, camera_node, Vector3(-30, 0, -30), Vector3(30, 0, -26))
    _place_player(Vector3(0, 0, arena * 0.42), 0.0, 0.0)

    game.act = act_type
    game.objective_current = 0
    game.objective_target = cfg["nodes"].size()
    game.objective_label = cfg["obj"]
    game.radio_text = cfg["radio"]
    game.prompt_text = cfg["title"]
    _fade_flash_out()


func _build_proud_wall_breaker(pos: Vector3, yaw: float) -> Dictionary:
    var cabinet := Node3D.new()
    cabinet.position = pos
    cabinet.rotation = Vector3(0, yaw, 0)

    var steel := SK.pbr(Color(0.36, 0.38, 0.40), 0.35, 0.82)
    var pipe := SK.pbr(Color(0.22, 0.23, 0.25), 0.38, 0.78)
    var indicator := SK.glow(Color.RED)

    SK.add(cabinet, SK.box(0.96, 1.36, 0.30), steel, Vector3(0, 0, 0.26))
    SK.add(cabinet, SK.cylinder(0.05, 4.5), pipe, Vector3(0, 2.85, 0.22))
    SK.add(cabinet, SK.sphere(0.075), indicator, Vector3(0.26, 0.36, 0.43))
    var lever := SK.add(cabinet, SK.box(0.11, 0.36, 0.13), pipe, Vector3(-0.12, -0.10, 0.46), Vector3(-0.5, 0, 0))

    return {"cabinet": cabinet, "indicator": indicator, "lever": lever}


# =============================================================================
# input + per-frame loop  (renderer(_:updateAtTime:))
# =============================================================================
func _unhandled_input(event: InputEvent) -> void:
    # handleLookPan: dx * 0.0055, dy * 0.0045 per pixel
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        if not game.is_in_main_menu:
            movement.apply_look_delta(event.relative.x * 0.0055, event.relative.y * 0.0045)


func _poll_gameplay_input(dt: float) -> void:
    var in_play: bool = not game.is_in_main_menu and game.act != GM.Act.ESCAPED and game.act != GM.Act.GAME_OVER
    if not in_play:
        game.move_vector = Vector2.ZERO
        game.is_sprinting = false
        return
    game.move_vector = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
    game.is_sprinting = Input.is_action_pressed("sprint")
    # EYE BEAM / MUFFLE RADIO buttons only exist from Act III on
    var tools: bool = game.act != GM.Act.CLIFF_ESCAPE and game.act != GM.Act.SHORELINE_AFTERMATH
    game.is_eye_focusing = tools and Input.is_action_pressed("eye_beam")
    game.is_muffling_radio = tools and Input.is_action_pressed("muffle")
    if Input.is_action_just_pressed("jump"):
        game.trigger_jump()
    if Input.is_action_just_pressed("toggle_eye"):
        game.has_eyeball_equipped = not game.has_eyeball_equipped
    if Input.is_action_just_pressed("menu"):
        _handle_enter_menu_backdrop()
        return
    var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
    movement.apply_look_delta(look.x * 2.6 * dt, look.y * 2.1 * dt)


func _process(delta: float) -> void:
    time_acc += delta
    var dt: float = 0.016 if first_frame else minf(0.05, delta)
    first_frame = false

    var in_play: bool = not game.is_in_main_menu and game.act != GM.Act.ESCAPED and game.act != GM.Act.GAME_OVER
    var want_mode := Input.MOUSE_MODE_CAPTURED if in_play else Input.MOUSE_MODE_VISIBLE
    if Input.mouse_mode != want_mode:
        Input.mouse_mode = want_mode

    _poll_gameplay_input(dt)

    _update_wavy_foliage(time_acc)
    ocean_node.position.y = -14.2 + sin(time_acc * 1.4) * 0.14

    if game.is_in_main_menu:
        camera_node.rotation = Vector3(-0.06, sin(time_acc * 0.22) * 0.20, 0.0)
        return

    if game.act != GM.Act.ESCAPED and game.act != GM.Act.GAME_OVER:
        game.elapsed_seconds += dt

    var a: int = game.act
    if a == GM.Act.CLIFF_ESCAPE:
        _update_cliff_act(dt, time_acc)
    elif a == GM.Act.SHORELINE_AFTERMATH:
        _update_shoreline_act(dt, time_acc)
    elif a == GM.Act.TOY_FACTORY or a == GM.Act.TRAIN_DEPOT or a == GM.Act.FLOODED_DAM or a == GM.Act.FINAL_GATE_BREACH:
        _update_enclosed_act(dt, time_acc)
    elif a == GM.Act.SEWER_TUNNELS or a == GM.Act.SUNKEN_CRYPT or a == GM.Act.WHISPERING_TIMBERLAND or a == GM.Act.RADIO_OBSERVATORY:
        _update_open_act(dt, time_acc)
    else:
        sound.update_static(0.0, false, false)


## stepPlayerWithStaminaAndJump -> returns { "stamina", "grounded" }
func _step_player(dt: float, bounds: float, z_min: float, z_max: float, stamina: float, grounded: bool) -> Dictionary:
    var has_move: bool = game.move_vector.length() > 0.05
    var can_sprint: bool = game.is_sprinting and has_move and stamina > 0.02
    if can_sprint:
        stamina = maxf(0.0, stamina - 0.20 * dt)
    else:
        stamina = minf(1.0, stamina + 0.16 * dt)

    var r: Dictionary = movement.update_player(dt, game.move_vector, can_sprint, game.jump_requested,
        grounded, stamina, player_node, camera_node, bounds, z_min, z_max)
    game.jump_requested = r["jump_requested"]
    return {"stamina": r["stamina"], "grounded": r["is_grounded"]}


func _look_dir() -> Vector3:
    return Vector3(-sin(movement.yaw), 0.0, -cos(movement.yaw))


func _update_cliff_act(dt: float, _time: float) -> void:
    var st := _step_player(dt, 4.2, -58.0, 3.0, game.stamina, game.is_grounded)
    var next_charge: float = cast.update_held_eyeball(dt, time_acc, game.has_eyeball_equipped, game.is_eye_focusing, game.eye_charge)

    var lisa: Node3D = cast.monster_lisa_node
    if not cliff_sequence_triggered:
        var dz := player_node.position.z - lisa.position.z
        var dx := player_node.position.x - lisa.position.x
        lisa.position.z += (1.0 if dz > 0.0 else -1.0) * 2.85 * dt
        lisa.position.x += dx * 1.45 * dt
        cast._look(lisa, player_node.position)

        if player_node.position.z <= -55.0:
            cliff_sequence_triggered = true
            game.objective_current = 1
            game.prompt_text = "MONSTER LISA FELL ONTO THE ROCKS!"
        elif absf(dz) < 0.75 and absf(dx) < 0.75 and player_node.position.y < 0.6:
            game.trigger_game_over("Monster Lisa caught you before you reached the cliff ledge.")
    else:
        lisa_fall_progress += dt
        lisa.position.z -= 4.6 * dt
        lisa.position.y -= 11.5 * lisa_fall_progress * dt
        lisa.rotation.x += 4.2 * dt

        if lisa_fall_progress > 0.9 and not is_player_falling:
            is_player_falling = true
            game.prompt_text = "LEAPING OFF THE CLIFF — RADIO BREAKING!"
        if is_player_falling:
            player_fall_velocity += 15.0 * dt
            player_node.position.y -= player_fall_velocity * dt
            player_node.position.z -= 3.0 * dt
            camera_node.rotation.z = sin(player_fall_velocity * 1.4) * 0.25

            if player_node.position.y <= -13.5:
                is_player_falling = false
                camera_node.rotation.z = 0.0
                _set_flash(1.0)
                game.save_checkpoint(GM.Act.SHORELINE_AFTERMATH)
                game.act = GM.Act.SHORELINE_AFTERMATH
                get_tree().create_timer(0.85).timeout.connect(_build_shoreline_act)

    game.stamina = st["stamina"]
    game.is_grounded = st["grounded"]
    game.eye_charge = next_charge


func _update_shoreline_act(dt: float, _time: float) -> void:
    var st := _step_player(dt, 21.0, -41.2, 6.0, game.stamina, game.is_grounded)
    var next_charge: float = cast.update_held_eyeball(dt, time_acc, game.has_eyeball_equipped, game.is_eye_focusing, game.eye_charge)

    if not door_triggered and player_node.position.z <= -39.5:
        door_triggered = true
        sound.play_door_creak()
        _open_door_anim()
        game.objective_current = 1
        _set_flash(0.85)
        game.save_checkpoint(GM.Act.TOY_FACTORY)
        game.act = GM.Act.TOY_FACTORY
        get_tree().create_timer(0.75).timeout.connect(func(): load_act(GM.Act.TOY_FACTORY, false))

    game.stamina = st["stamina"]
    game.is_grounded = st["grounded"]
    game.eye_charge = next_charge


func _enclosed_half_bound() -> float:
    if game.act == GM.Act.TOY_FACTORY: return 38.5
    if game.act == GM.Act.TRAIN_DEPOT: return 41.5
    if game.act == GM.Act.FLOODED_DAM: return 43.5
    return 44.5


func _update_enclosed_act(dt: float, _time: float) -> void:
    var half_bound := _enclosed_half_bound()
    var st := _step_player(dt, half_bound, -half_bound, half_bound, game.stamina, game.is_grounded)
    var next_charge: float = cast.update_held_eyeball(dt, time_acc, game.has_eyeball_equipped, game.is_eye_focusing, game.eye_charge)

    var look_dir := _look_dir()
    var focusing: bool = game.has_eyeball_equipped and game.is_eye_focusing
    var toy_dist: float = cast.update_toymaker(dt, time_acc, player_node.position, look_dir, focusing)
    var sr: Dictionary = cast.update_mr_static(dt, time_acc, player_node.position, look_dir, focusing, next_charge, game.is_muffling_radio)

    var static_danger := clampf(1.0 - (sr["dist"] / 22.0), 0.0, 1.0)
    sound.update_static(static_danger, game.is_muffling_radio, true)

    var active_count := 0
    for i in wall_nodes.size():
        var w: Dictionary = wall_nodes[i]
        if w["activated"]:
            active_count += 1
            continue
        var b_pos: Vector3 = w["cabinet"].position
        var dist := Vector2(player_node.position.x - b_pos.x, player_node.position.z - b_pos.z).length()
        if dist < 2.6:
            w["activated"] = true
            active_count += 1
            sound.play_breaker_click()
            SK.set_glow(w["indicator"], Color.GREEN)
            w["lever"].rotation.x = 0.5

    var target_count := wall_nodes.size()
    if active_count == target_count and not door_triggered:
        var exit_dist := Vector2(player_node.position.x, player_node.position.z - (-half_bound + 0.5)).length()
        if exit_dist < 3.0:
            door_triggered = true
            sound.play_door_creak()
            _open_door_anim()
            var nxt := current_next_act
            sound.update_static(0.0, false, false)
            _set_flash(0.85)
            if nxt != GM.Act.ESCAPED:
                game.save_checkpoint(nxt)
            game.act = nxt
            get_tree().create_timer(0.75).timeout.connect(func():
                if nxt == GM.Act.ESCAPED:
                    game.screen_flash_opacity = 0.0
                else:
                    load_act(nxt, false))
            return

    if toy_dist < 1.15 and player_node.position.y < 0.75:
        sound.update_static(0.0, false, false)
        game.trigger_game_over("The Toymaker caught you unlit.")
        return
    if sr["dist"] < 1.15 and not sr["stunned"] and player_node.position.y < 0.75:
        sound.update_static(0.0, false, false)
        game.trigger_game_over("Mr. Static's broadcast signal overwhelmed you.")
        return

    var danger := clampf(1.0 - (minf(toy_dist, sr["dist"]) / 22.0), 0.0, 1.0)
    game.stamina = st["stamina"]
    game.is_grounded = st["grounded"]
    game.eye_charge = next_charge
    game.objective_current = active_count
    game.danger_level = danger
    if active_count == target_count:
        game.prompt_text = "ALL ACTIVATED! PUSH OPEN THE EXIT DOOR!"
    elif static_danger > 0.65 and not game.is_muffling_radio:
        game.radio_text = "!! STATIC SCREAM — MUFFLE RADIO !!"
    elif game.is_muffling_radio:
        game.radio_text = "[RADIO MUFFLED — SIGNAL DAMPENED]"


func _open_half_bound() -> float:
    if game.act == GM.Act.SEWER_TUNNELS: return 40.5
    if game.act == GM.Act.SUNKEN_CRYPT: return 42.5
    if game.act == GM.Act.WHISPERING_TIMBERLAND: return 43.5
    return 44.5


func _update_open_act(dt: float, _time: float) -> void:
    var half_bound := _open_half_bound()
    var st := _step_player(dt, half_bound, -half_bound, half_bound, game.stamina, game.is_grounded)
    var next_charge: float = cast.update_held_eyeball(dt, time_acc, game.has_eyeball_equipped, game.is_eye_focusing, game.eye_charge)

    var look_dir := _look_dir()
    var focusing: bool = game.has_eyeball_equipped and game.is_eye_focusing
    var threat: Dictionary = cast.update_forest_monsters(dt, time_acc, player_node.position, look_dir, focusing)
    var danger := clampf(1.0 - (minf(threat["stag"], threat["crawler"]) / 22.0), 0.0, 1.0)
    sound.update_static(danger * 0.5, game.is_muffling_radio, true)

    var active_count := 0
    for i in beacon_nodes.size():
        var bcn: Dictionary = beacon_nodes[i]
        if bcn["activated"]:
            active_count += 1
            continue
        var b_pos: Vector3 = bcn["beacon"].position
        var dist := Vector2(player_node.position.x - b_pos.x, player_node.position.z - b_pos.z).length()
        if dist < 2.6:
            bcn["activated"] = true
            active_count += 1
            sound.play_breaker_click()
            SK.set_glow(bcn["light_mat"], Color.GREEN)

    var target_count := beacon_nodes.size()
    if active_count == target_count and not door_triggered:
        var gate_dist := Vector2(player_node.position.x, player_node.position.z - (-half_bound + 0.5)).length()
        if gate_dist < 3.0:
            door_triggered = true
            sound.play_door_creak()
            _open_door_anim()
            var nxt := current_next_act
            sound.update_static(0.0, false, false)
            _set_flash(0.85)
            game.save_checkpoint(nxt)
            game.act = nxt
            get_tree().create_timer(0.75).timeout.connect(func(): load_act(nxt, false))
            return

    if threat["stag"] < 1.15 and player_node.position.y < 0.75:
        sound.update_static(0.0, false, false)
        game.trigger_game_over("The Hollow Stag caught you in the dark.")
        return
    if threat["crawler"] < 1.15 and player_node.position.y < 0.45:
        sound.update_static(0.0, false, false)
        game.trigger_game_over("The Crawler ambushed you—jump over it or focus your Eyeball beam.")
        return

    game.stamina = st["stamina"]
    game.is_grounded = st["grounded"]
    game.eye_charge = next_charge
    game.objective_current = active_count
    game.danger_level = danger
    if active_count == target_count:
        game.prompt_text = "ALL NODES LIT! PUSH OPEN THE EXIT GATE DOOR!"
