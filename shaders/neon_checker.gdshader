// Tablero de ajedrez neón para la META del nivel.
// Dos colores alternos con antialiasing y una línea brillante opcional entre casillas.
// Independiente: no necesita el .gdshaderinc.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque;

group_uniforms Colores;
uniform vec4 color_a : source_color = vec4(1.0, 0.1, 0.85, 1.0);  // magenta
uniform vec4 color_b : source_color = vec4(1.0, 1.0, 1.0, 1.0);   // blanco
// Brillo propio de cada color. Entre 0.3 y 1 se ve "iluminado" sin saturar el Glow;
// por encima de ~1 empieza a brillar con el Glow del WorldEnvironment.
uniform float emission_a : hint_range(0.0, 8.0, 0.05) = 0.8;
uniform float emission_b : hint_range(0.0, 8.0, 0.05) = 0.5;

group_uniforms Tablero;
// 0 = Mundo, 1 = Objeto (sigue al objeto y respeta su escala), 2 = UV.
uniform int space_mode : hint_range(0, 2) = 1;
// Lado de cada casilla, en metros.
uniform float cell_size : hint_range(0.05, 10.0, 0.01) = 1.0;
uniform vec3 grid_offset = vec3(0.0);
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform float triplanar_sharpness : hint_range(1.0, 32.0, 0.5) = 8.0;

group_uniforms Linea;
// Línea neón entre casillas (0 = sin línea).
uniform vec4 line_color : source_color = vec4(1.0, 0.1, 0.85, 1.0);
uniform float line_width : hint_range(0.0, 0.5, 0.001) = 0.0;
uniform float line_emission : hint_range(0.0, 16.0, 0.1) = 4.0;

group_uniforms Animacion;
// Pulso del brillo: útil para que la meta "llame" al jugador.
uniform float pulse_amount : hint_range(0.0, 1.0, 0.01) = 0.25;
uniform float pulse_speed : hint_range(0.0, 10.0, 0.05) = 0.8;

group_uniforms Superficie;
uniform float roughness_value : hint_range(0.0, 1.0, 0.01) = 0.4;
uniform float specular_value : hint_range(0.0, 1.0, 0.01) = 0.4;
group_uniforms;

varying vec3 v_pos;
varying vec3 v_nrm;

void vertex() {
	if (space_mode == 0) {
		v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		v_nrm = mat3(MODEL_MATRIX) * NORMAL;
	} else {
		vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		v_pos = VERTEX * s;
		v_nrm = NORMAL;
	}
}

// Tablero filtrado (sin dientes ni parpadeo a lo lejos). 0 = color_a, 1 = color_b.
// lin recibe la cobertura de la línea entre casillas.
float checker(vec2 p, out float lin) {
	vec2 c = p / cell_size;
	vec2 w = fwidth(c) + 1e-4;
	vec2 i = 2.0 * (abs(fract((c - 0.5 * w) * 0.5) - 0.5) - abs(fract((c + 0.5 * w) * 0.5) - 0.5)) / w;
	float k = 0.5 - 0.5 * i.x * i.y;

	vec2 d = abs(fract(c - 0.5) - 0.5);
	float hw = 0.5 * line_width / cell_size;
	vec2 l = 1.0 - smoothstep(vec2(hw) - w, vec2(hw) + w, d);
	l *= step(1e-5, hw);
	l = mix(l, vec2(min(2.0 * hw, 1.0)), smoothstep(vec2(0.15), vec2(0.45), w));
	lin = max(l.x, l.y);
	return k;
}

void fragment() {
	float k;
	float lin;
	if (space_mode == 2) {
		k = checker(UV * uv_scale + grid_offset.xy, lin);
	} else {
		vec3 p = v_pos + grid_offset;
		vec3 wt = pow(abs(normalize(v_nrm)), vec3(triplanar_sharpness));
		wt /= max(wt.x + wt.y + wt.z, 1e-5);
		float lx;
		float ly;
		float lz;
		float kx = checker(p.zy, lx);
		float ky = checker(p.xz, ly);
		float kz = checker(p.xy, lz);
		k = kx * wt.x + ky * wt.y + kz * wt.z;
		lin = lx * wt.x + ly * wt.y + lz * wt.z;
	}

	float pulse = 1.0 + pulse_amount * sin(TIME * pulse_speed * TAU);
	vec3 tile = mix(color_a.rgb, color_b.rgb, k);
	vec3 tile_glow = mix(color_a.rgb * emission_a, color_b.rgb * emission_b, k);

	ALBEDO = mix(tile, line_color.rgb, lin);
	EMISSION = mix(tile_glow, line_color.rgb * line_emission, lin) * pulse;
	METALLIC = 0.0;
	ROUGHNESS = roughness_value;
	SPECULAR = specular_value;
}
