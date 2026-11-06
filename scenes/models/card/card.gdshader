shader_type spatial;
render_mode cull_front, unshaded;

// Color del neón
uniform vec4 neon_color : source_color = vec4(0.0, 0.8, 1.0, 1.0);

// Grosor principal
uniform float thickness : hint_range(0.001, 0.5) = 0.02;

// Ajusta cuánto cambia el grosor según la distancia a la cámara (0 = grosor constante en mundo)
uniform float distance_scaling : hint_range(0.0, .0) = 0.5;

// Intensidad del brillo
uniform float emission_energy : hint_range(1.0, 20.0) = 5.0;

void vertex() {
	// Calcula la distancia desde la cámara hasta el vértice
	float dist = length(MODELVIEW_MATRIX[3].xyz);
	
	// Escala el grosor dinámicamente según la distancia
	float scale = mix(1.0, dist * 0.1, distance_scaling);
	
	// Extruye la geometría sobre sus normales
	VERTEX += NORMAL * thickness * scale;
}

void fragment() {
	ALBEDO = neon_color.rgb * emission_energy;
}