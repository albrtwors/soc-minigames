extends Node3D
class_name ExplosionBalls3D

@export var cantidad: int = 18
@export var radio: float = 0.9
@export var duracion: float = 0.55
@export var color: Color = Color(1.0, 0.45, 0.1, 1.0)

func empezar(p_color: Color = color, p_cantidad: int = cantidad) -> void:
	color = p_color
	cantidad = maxi(6, p_cantidad)
	var mesh := SphereMesh.new()
	mesh.radius = 0.055
	mesh.height = 0.11
	mesh.radial_segments = 8
	mesh.rings = 5

	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 2.5
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var tween := create_tween()
	tween.set_parallel(true)
	for i in range(cantidad):
		var ball := MeshInstance3D.new()
		ball.mesh = mesh
		ball.material_override = material
		ball.scale = Vector3.ONE * randf_range(0.7, 1.4)
		add_child(ball)

		var angulo := TAU * float(i) / float(cantidad) + randf_range(-0.15, 0.15)
		var elevacion := randf_range(0.35, 1.0)
		var direccion := Vector3(cos(angulo), elevacion, sin(angulo)).normalized()
		var distancia := radio * randf_range(0.65, 1.25)
		var destino := direccion * distancia + Vector3(0.0, -0.35, 0.0)
		var tiempo := duracion * randf_range(0.8, 1.2)

		tween.tween_property(ball, "position", destino, tiempo).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(ball, "scale", Vector3.ZERO, tiempo).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

	tween.chain().tween_callback(queue_free)
