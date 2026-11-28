class_name AbilityEffects
extends RefCounted
## Efectos visuales sencillos para las habilidades.


static func glow_material(alpha: float = 0.45) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.82, 0.35, alpha)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.78, 0.3)
	mat.emission_energy_multiplier = 2.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


## Disco plano (para el aura y el pulso).
static func disc(radius: float, alpha: float = 0.35) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.04
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = glow_material(alpha)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Pulso que crece y se desvanece en `at`.
static func pulse(parent: Node, at: Vector3, radius: float) -> void:
	var mi := disc(radius, 0.6)
	parent.add_child(mi)
	mi.global_position = at + Vector3.UP * 0.05
	mi.scale = Vector3(0.2, 1, 0.2)
	var tween := mi.create_tween()
	tween.set_parallel(true)
	tween.tween_property(mi, "scale", Vector3.ONE, 0.25)
	tween.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.35)
	tween.chain().tween_callback(mi.queue_free)
