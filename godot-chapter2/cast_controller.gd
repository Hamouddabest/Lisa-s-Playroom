extends RefCounted
## Port of MonstersAndAlly.swift (CastController).
## Every dimension, colour and speed below is copied from the Swift file.

const SK = preload("res://sk.gd")

var monster_lisa_node := Node3D.new()
var rolling_eye_node := Node3D.new()
var eye_spot_light := SpotLight3D.new()
var toymaker_node := Node3D.new()
var mr_static_node := Node3D.new()
var hollow_stag_node := Node3D.new()
var crawler_node := Node3D.new()

var mr_static_screen_mat: StandardMaterial3D = SK.glow(Color(0.78, 0.88, 1.0))
var toymaker_left_leg: MeshInstance3D
var toymaker_right_leg: MeshInstance3D
var toymaker_left_arm: MeshInstance3D
var toymaker_right_arm: MeshInstance3D
var crawler_phase := 0.0


func persistent_nodes() -> Array:
    return [monster_lisa_node, rolling_eye_node, toymaker_node, mr_static_node, hollow_stag_node, crawler_node]


func _attach(root: Node, n: Node3D) -> void:
    if n.get_parent() != null:
        n.get_parent().remove_child(n)
    root.add_child(n)


# ---------------------------------------------------------------- Monster Lisa
func build_monster_lisa(root: Node3D) -> void:
    SK.clear_children(monster_lisa_node)

    var skin := SK.pbr(Color(0.28, 0.21, 0.20), 0.62)
    var dress := SK.pbr(Color(0.12, 0.12, 0.15), 0.85)
    var hair := SK.pbr(Color(0.04, 0.04, 0.05), 0.9)

    SK.add(monster_lisa_node, SK.capsule(0.25, 1.05), dress, Vector3(0, 1.15, 0))

    for side in [-0.12, 0.12]:
        SK.add(monster_lisa_node, SK.capsule(0.075, 0.78), skin, Vector3(side, 0.42, 0))

    for side in [-1.0, 1.0]:
        SK.add(monster_lisa_node, SK.capsule(0.065, 0.92), skin,
            Vector3(side * 0.33, 1.38, -0.24), Vector3(PI / 2.6, 0, side * 0.14))

    SK.add(monster_lisa_node, SK.sphere(0.23), skin, Vector3(0, 1.92, 0))

    for idx in 5:
        var spread := float(idx - 2) * 0.12
        SK.add(monster_lisa_node, SK.capsule(0.055, 0.52), hair,
            Vector3(spread, 1.88, 0.14), Vector3(0.22, 0, spread * 0.5))

    var eye_mat := SK.glow(Color.RED)
    for x_off in [-0.08, 0.08]:
        SK.add(monster_lisa_node, SK.sphere(0.036), eye_mat, Vector3(x_off, 1.94, -0.20))

    monster_lisa_node.position = Vector3(0, 0, 5.0)
    monster_lisa_node.rotation = Vector3.ZERO
    _attach(root, monster_lisa_node)


func place_dead_monster_lisa_on_rocks(root: Node3D, pos: Vector3) -> void:
    build_monster_lisa(root)
    monster_lisa_node.position = pos
    monster_lisa_node.rotation = Vector3(PI / 2.05, 0.35, 1.45)

    var blood := SK.pbr(Color(0.32, 0.012, 0.012, 0.96), 0.09, 0.12)
    # (x, z, radius, scale_x, scale_z)
    var splatters := [
        [0.0, 0.0, 1.25, 1.45, 0.85],
        [0.55, 0.35, 0.58, 1.2, 0.7],
        [-0.48, 0.42, 0.48, 0.9, 1.3],
        [0.25, -0.52, 0.42, 1.1, 0.8],
        [-0.75, -0.15, 0.34, 0.8, 1.0],
    ]
    for s in splatters:
        var drop := SK.add(root, SK.cylinder(s[2], 0.03), blood,
            Vector3(pos.x + s[0], pos.y + 0.02, pos.z + s[1]))
        drop.scale = Vector3(s[3], 1.0, s[4])


# ---------------------------------------------------------------- held eyeball
func build_held_eyeball(camera: Node3D) -> void:
    if rolling_eye_node.get_parent() != null:
        rolling_eye_node.get_parent().remove_child(rolling_eye_node)
    SK.clear_children(rolling_eye_node)

    var hand := SK.pbr(Color(0.66, 0.50, 0.40), 0.65)
    SK.add(rolling_eye_node, SK.capsule(0.052, 0.22), hand,
        Vector3(0.05, -0.14, 0.14), Vector3(PI / 2.2, 0, -0.25))

    SK.add(rolling_eye_node, SK.sphere(0.105), SK.pbr(Color(0.96, 0.96, 0.96), 0.12))

    var iris := SK.pbr(Color(0.15, 0.65, 0.85))
    iris.emission_enabled = true
    iris.emission = Color(0.1, 0.45, 0.65)
    SK.add(rolling_eye_node, SK.sphere(0.05), iris, Vector3(0, 0, -0.082))

    var pupil := StandardMaterial3D.new()
    pupil.albedo_color = Color.BLACK
    SK.add(rolling_eye_node, SK.sphere(0.024), pupil, Vector3(0, 0, -0.102))

    # SceneKit: spot, intensity 950, inner 22 / outer 48, end distance 28, shadows
    eye_spot_light = SpotLight3D.new()
    eye_spot_light.light_color = Color(1.0, 0.96, 0.86)
    eye_spot_light.light_energy = 3.8
    eye_spot_light.spot_angle = 24.0       # Godot uses the half-angle
    eye_spot_light.spot_range = 28.0
    eye_spot_light.shadow_enabled = true
    rolling_eye_node.add_child(eye_spot_light)

    rolling_eye_node.position = Vector3(0.32, -0.26, -0.52)
    rolling_eye_node.rotation = Vector3.ZERO
    camera.add_child(rolling_eye_node)


func spawn_studio_cast(root: Node3D, camera: Node3D, toymaker_pos: Vector3, static_pos: Vector3) -> void:
    build_held_eyeball(camera)
    _build_toymaker(root)
    _build_mr_static(root)
    toymaker_node.position = toymaker_pos
    mr_static_node.position = static_pos


func spawn_forest_cast(root: Node3D, camera: Node3D, stag_pos: Vector3, crawler_pos: Vector3) -> void:
    build_held_eyeball(camera)
    _build_hollow_stag(root)
    _build_crawler(root)
    hollow_stag_node.position = stag_pos
    crawler_node.position = crawler_pos


# ---------------------------------------------------------------- The Toymaker
func _build_toymaker(root: Node3D) -> void:
    SK.clear_children(toymaker_node)

    var joint := SK.pbr(Color(0.16, 0.15, 0.14), 0.6, 0.4)
    var block_colors := [Color(0.68, 0.16, 0.16), Color(0.72, 0.58, 0.14), Color(0.16, 0.36, 0.62)]

    for i in 3:
        var seg_width := 0.82 - float(i) * 0.08
        SK.add(toymaker_node, SK.box(seg_width, 0.68, 0.68), SK.pbr(block_colors[i], 0.78),
            Vector3(0, 1.15 + float(i) * 0.66, 0), Vector3(0.06 * i, float(i) * 0.18, 0))

    toymaker_left_leg = SK.add(toymaker_node, SK.capsule(0.11, 0.95), joint, Vector3(-0.22, 0.52, 0))
    toymaker_right_leg = SK.add(toymaker_node, SK.capsule(0.11, 0.95), joint, Vector3(0.22, 0.52, 0))
    toymaker_left_arm = SK.add(toymaker_node, SK.capsule(0.085, 0.95), joint,
        Vector3(-0.52, 1.85, -0.15), Vector3(PI / 4, 0, 0.12))
    toymaker_right_arm = SK.add(toymaker_node, SK.capsule(0.085, 0.95), joint,
        Vector3(0.52, 1.85, -0.15), Vector3(PI / 4, 0, -0.12))

    var lamp := SK.pbr(Color(0.95, 0.55, 0.08), 0.3, 0.85)
    lamp.emission_enabled = true
    lamp.emission = Color(0.95, 0.55, 0.08)
    SK.add(toymaker_node, SK.cylinder(0.28, 0.48), lamp, Vector3(0, 2.88, -0.08), Vector3(PI / 2, 0, 0))

    _attach(root, toymaker_node)


# ---------------------------------------------------------------- Mr. Static
func _build_mr_static(root: Node3D) -> void:
    SK.clear_children(mr_static_node)

    var suit := SK.pbr(Color(0.08, 0.08, 0.10), 0.55)
    var bezel := SK.pbr(Color(0.22, 0.20, 0.18), 0.5)

    SK.add(mr_static_node, SK.box(0.72, 1.45, 0.38), suit, Vector3(0, 1.42, 0))
    for side in [-0.18, 0.18]:
        SK.add(mr_static_node, SK.capsule(0.11, 0.95), suit, Vector3(side, 0.52, 0))

    SK.add(mr_static_node, SK.box(0.76, 0.62, 0.58), bezel, Vector3(0, 2.52, 0))

    for angle in [-0.45, 0.45]:
        SK.add(mr_static_node, SK.cylinder(0.015, 0.55), bezel,
            Vector3(angle * 0.35, 3.02, 0.05), Vector3(0, 0, angle))

    mr_static_screen_mat = SK.glow(Color(0.78, 0.88, 1.0))
    SK.add(mr_static_node, SK.quad(0.60, 0.46), mr_static_screen_mat,
        Vector3(0, 2.52, -0.295), Vector3(0, PI, 0))

    _attach(root, mr_static_node)


# ---------------------------------------------------------------- Hollow Stag
func _build_hollow_stag(root: Node3D) -> void:
    SK.clear_children(hollow_stag_node)

    var bark := SK.pbr(Color(0.15, 0.11, 0.08), 0.9)
    var bone := SK.pbr(Color(0.78, 0.74, 0.65), 0.55)
    var eye := SK.glow(Color(1.0, 0.55, 0.05))

    SK.add(hollow_stag_node, SK.capsule(0.30, 1.55), bark, Vector3(0, 1.35, 0))
    for side in [-0.20, 0.20]:
        SK.add(hollow_stag_node, SK.capsule(0.08, 1.05), bark, Vector3(side, 0.52, 0))

    SK.add(hollow_stag_node, SK.box(0.36, 0.42, 0.52), bone, Vector3(0, 2.38, -0.14))

    for side in [-1.0, 1.0]:
        SK.add(hollow_stag_node, SK.cylinder(0.03, 0.95), bone,
            Vector3(side * 0.32, 2.88, -0.05), Vector3(0.25, 0, side * -0.45))

    for x_off in [-0.11, 0.11]:
        SK.add(hollow_stag_node, SK.sphere(0.04), eye, Vector3(x_off, 2.40, -0.40))

    _attach(root, hollow_stag_node)


# ---------------------------------------------------------------- The Crawler
func _build_crawler(root: Node3D) -> void:
    SK.clear_children(crawler_node)

    var husk := SK.pbr(Color(0.19, 0.17, 0.16), 0.72)
    var eye := SK.glow(Color.RED)

    SK.add(crawler_node, SK.capsule(0.22, 0.85), husk, Vector3(0, 0.36, 0), Vector3(PI / 2.2, 0, 0))
    SK.add(crawler_node, SK.sphere(0.19), husk, Vector3(0, 0.42, -0.46))
    for x_off in [-0.07, 0.07]:
        SK.add(crawler_node, SK.sphere(0.032), eye, Vector3(x_off, 0.45, -0.63))

    _attach(root, crawler_node)


# ---------------------------------------------------------------- updates
## Returns the new eye charge.
func update_held_eyeball(dt: float, time: float, is_equipped: bool, is_focusing: bool, eye_charge: float) -> float:
    rolling_eye_node.visible = is_equipped
    var bob_y := -0.26 + sin(time * 4.0) * 0.012
    var bob_x := 0.32 + cos(time * 2.5) * 0.008
    rolling_eye_node.position = Vector3(bob_x, bob_y, -0.52)

    if is_equipped and is_focusing and eye_charge > 0.02:
        eye_charge = maxf(0.0, eye_charge - 0.38 * dt)
        eye_spot_light.light_energy = 11.6      # 2900 / 950 * 3.8
        eye_spot_light.spot_angle = 16.0        # outer angle 32
    else:
        eye_charge = minf(1.0, eye_charge + 0.13 * dt)
        eye_spot_light.light_energy = 3.8 if is_equipped else 0.0
        eye_spot_light.spot_angle = 26.0        # outer angle 52
    return eye_charge


## Returns distance to the player.
func update_toymaker(dt: float, time: float, player_pos: Vector3, look_dir: Vector3, is_eye_focusing: bool, speed: float = 1.65) -> float:
    var to_x := toymaker_node.position.x - player_pos.x
    var to_z := toymaker_node.position.z - player_pos.z
    var dist := sqrt(to_x * to_x + to_z * to_z)
    var dot_v := (to_x * look_dir.x + to_z * look_dir.z) / maxf(0.01, dist)
    var is_lit := dot_v > 0.82 and dist < 15.0 and (is_eye_focusing or dist < 7.0)

    if not is_lit and dist > 1.2:
        toymaker_node.position.x -= (to_x / dist) * speed * dt
        toymaker_node.position.z -= (to_z / dist) * speed * dt
        _look(toymaker_node, player_pos)

        var stride := sin(time * 6.5) * 0.45
        toymaker_left_leg.rotation.x = stride
        toymaker_right_leg.rotation.x = -stride
        toymaker_left_arm.rotation.x = PI / 4 - stride * 0.4
        toymaker_right_arm.rotation.x = PI / 4 + stride * 0.4
    else:
        toymaker_left_leg.rotation.x = 0.0
        toymaker_right_leg.rotation.x = 0.0
    return dist


## Returns { "dist": float, "stunned": bool }
func update_mr_static(dt: float, time: float, player_pos: Vector3, look_dir: Vector3, is_eye_focusing: bool, eye_charge: float, is_muffling_radio: bool, speed: float = 2.05) -> Dictionary:
    var to_x := mr_static_node.position.x - player_pos.x
    var to_z := mr_static_node.position.z - player_pos.z
    var dist := sqrt(to_x * to_x + to_z * to_z)
    var dot_v := (to_x * look_dir.x + to_z * look_dir.z) / maxf(0.01, dist)
    var is_stunned := is_eye_focusing and eye_charge > 0.05 and dot_v > 0.85 and dist < 12.0

    if is_stunned:
        mr_static_node.position.x += (to_x / dist) * 3.4 * dt
        mr_static_node.position.z += (to_z / dist) * 3.4 * dt
        SK.set_glow(mr_static_screen_mat, Color.RED)
    else:
        SK.set_glow(mr_static_screen_mat, Color.WHITE if int(time * 22.0) % 2 == 0 else Color.CYAN)
        var move_speed := speed * 0.28 if is_muffling_radio else speed
        if dist > 1.2:
            mr_static_node.position.x -= (to_x / dist) * move_speed * dt
            mr_static_node.position.z -= (to_z / dist) * move_speed * dt
            _look(mr_static_node, player_pos)
    return {"dist": dist, "stunned": is_stunned}


## Returns { "stag": float, "crawler": float }
func update_forest_monsters(dt: float, time: float, player_pos: Vector3, look_dir: Vector3, is_eye_focusing: bool, stag_speed: float = 1.8, crawler_speed: float = 2.35) -> Dictionary:
    var s_x := hollow_stag_node.position.x - player_pos.x
    var s_z := hollow_stag_node.position.z - player_pos.z
    var stag_dist := sqrt(s_x * s_x + s_z * s_z)
    if stag_dist > 1.2:
        hollow_stag_node.position.x -= (s_x / stag_dist) * stag_speed * dt
        hollow_stag_node.position.z -= (s_z / stag_dist) * stag_speed * dt
        _look(hollow_stag_node, player_pos)

    var c_x := crawler_node.position.x - player_pos.x
    var c_z := crawler_node.position.z - player_pos.z
    var crawler_dist := sqrt(c_x * c_x + c_z * c_z)
    var dot_c := (c_x * look_dir.x + c_z * look_dir.z) / maxf(0.01, crawler_dist)
    var is_crawler_lit := is_eye_focusing and dot_c > 0.78 and crawler_dist < 15.0
    var c_speed := 0.5 if is_crawler_lit else crawler_speed

    crawler_phase += dt * (4.0 if is_crawler_lit else 14.0)
    crawler_node.position.y = absf(sin(crawler_phase)) * 0.09
    if crawler_dist > 1.15:
        crawler_node.position.x -= (c_x / crawler_dist) * c_speed * dt
        crawler_node.position.z -= (c_z / crawler_dist) * c_speed * dt
        _look(crawler_node, player_pos)

    return {"stag": stag_dist, "crawler": crawler_dist}


# SCNNode.look(at:) -> Node3D.look_at (both point -Z at the target)
func _look(n: Node3D, target: Vector3) -> void:
    if n.is_inside_tree() and not n.global_position.is_equal_approx(target):
        var dir := target - n.global_position
        if absf(dir.normalized().dot(Vector3.UP)) < 0.999:
            n.look_at(target, Vector3.UP)
