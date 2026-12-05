extends RefCounted
## Port of playermovement.swift (PlayerMovementController).
## The virtual thumbstick / hold buttons are replaced by gamepad + keyboard input in main.gd.

var yaw := 0.0
var pitch := 0.0
var walk_bob_phase := 0.0
var vertical_velocity := 0.0
var player_y := 0.0


func apply_look_delta(dx: float, dy: float) -> void:
    yaw -= dx
    pitch = clampf(pitch - dy, -1.15, 1.15)


## Returns { "jump_requested": bool, "is_grounded": bool, "stamina": float }
func update_player(dt: float, move_vector: Vector2, is_sprinting: bool, jump_requested: bool, is_grounded: bool, stamina: float, player_node: Node3D, camera_node: Node3D, bounds: float, z_min: float, z_max: float) -> Dictionary:
    # Horizontal movement
    var forward_x := -sin(yaw)
    var forward_z := -cos(yaw)
    var right_x := cos(yaw)
    var right_z := -sin(yaw)

    var input_x := move_vector.x
    var input_y := -move_vector.y

    var speed := 7.6 if is_sprinting else 4.5
    var move_x := (forward_x * input_y + right_x * input_x) * speed * dt
    var move_z := (forward_z * input_y + right_z * input_x) * speed * dt

    var next_x := player_node.position.x + move_x
    var next_z := player_node.position.z + move_z

    next_x = maxf(-bounds, minf(bounds, next_x))
    next_z = maxf(z_min, minf(z_max, next_z))

    player_node.position.x = next_x
    player_node.position.z = next_z

    # Jump & gravity
    if jump_requested and is_grounded:
        jump_requested = false
        is_grounded = false
        vertical_velocity = 6.8
        stamina = maxf(0.0, stamina - 0.10)
    else:
        jump_requested = false

    if not is_grounded or vertical_velocity > 0.0:
        vertical_velocity -= 18.5 * dt
        player_y += vertical_velocity * dt
        if player_y <= 0.0:
            player_y = 0.0
            vertical_velocity = 0.0
            is_grounded = true
        player_node.position.y = player_y

    # Camera bobbing & orientation
    var moving_mag := Vector2(input_x, input_y).length()
    if moving_mag > 0.08 and is_grounded:
        walk_bob_phase += dt * (14.0 if is_sprinting else 9.0)
        camera_node.position.y = 1.65 + sin(walk_bob_phase) * 0.055
    else:
        camera_node.position.y += (1.65 - camera_node.position.y) * minf(1.0, dt * 10.0)

    camera_node.rotation = Vector3(pitch, yaw, 0.0)

    return {"jump_requested": jump_requested, "is_grounded": is_grounded, "stamina": stamina}
