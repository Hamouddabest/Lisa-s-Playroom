extends RefCounted
## Small helpers that mimic the SceneKit calls used in the Swift project
## (SCNBox, SCNCapsule, SCNCylinder, SCNCone, SCNSphere, SCNPlane + SCNMaterial).
## Usage:  const SK = preload("res://sk.gd")


static func pbr(c: Color, rough: float = 0.8, metal: float = 0.0) -> StandardMaterial3D:
    # SCNMaterial with lightingModel = .physicallyBased
    var m := StandardMaterial3D.new()
    m.albedo_color = c
    m.roughness = rough
    m.metallic = metal
    if c.a < 0.99:
        m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    return m


static func glow(c: Color, energy: float = 1.6) -> StandardMaterial3D:
    # SCNMaterial with only emission.contents set
    var m := StandardMaterial3D.new()
    m.albedo_color = c
    m.emission_enabled = true
    m.emission = c
    m.emission_energy_multiplier = energy
    return m


static func set_glow(m: StandardMaterial3D, c: Color) -> void:
    m.albedo_color = c
    m.emission = c


static func box(w: float, h: float, l: float) -> BoxMesh:
    var m := BoxMesh.new()
    m.size = Vector3(w, h, l)
    return m


static func capsule(r: float, h: float) -> CapsuleMesh:
    var m := CapsuleMesh.new()
    m.radius = r
    m.height = maxf(h, r * 2.0 + 0.001)
    m.radial_segments = 16
    m.rings = 6
    return m


static func cylinder(r: float, h: float) -> CylinderMesh:
    var m := CylinderMesh.new()
    m.top_radius = r
    m.bottom_radius = r
    m.height = h
    m.radial_segments = 20
    m.rings = 1
    return m


static func cone(top: float, bottom: float, h: float) -> CylinderMesh:
    var m := CylinderMesh.new()
    m.top_radius = top
    m.bottom_radius = bottom
    m.height = h
    m.radial_segments = 12
    m.rings = 1
    return m


static func sphere(r: float) -> SphereMesh:
    var m := SphereMesh.new()
    m.radius = r
    m.height = r * 2.0
    m.radial_segments = 24
    m.rings = 12
    return m


static func quad(w: float, h: float) -> QuadMesh:
    var m := QuadMesh.new()
    m.size = Vector2(w, h)
    return m


static func add(parent: Node, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.material_override = mat
    mi.position = pos
    mi.rotation = rot
    parent.add_child(mi)
    return mi


static func clear_children(node: Node) -> void:
    for c in node.get_children():
        node.remove_child(c)
        c.queue_free()
