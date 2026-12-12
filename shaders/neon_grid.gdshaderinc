// =====================================================================
//  Cuadrícula neón: código común.
//  No lo asignes a un material directamente. Usa neon_grid.gdshader
//  (opaco) o neon_grid_translucent.gdshader (translúcido).
// =====================================================================

group_uniforms Colores;
// Color de las líneas. En la versión translúcida su alfa es la opacidad de la línea.
uniform vec4 line_color : source_color = vec4(0.0, 1.0, 0.35, 1.0);
// Color del relleno entre líneas. En la versión translúcida su alfa es la opacidad del relleno.
uniform vec4 base_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
// Brillo de las líneas. Por encima de ~1 empieza a actuar el Glow del WorldEnvironment.
uniform float emission_energy : hint_range(0.0, 16.0, 0.1) = 4.0;
// Resplandor suave alrededor de cada línea (además del Glow de pantalla).
uniform float halo_strength : hint_range(0.0, 2.0, 0.01) = 0.3;
// Ancho del halo, en múltiplos del grosor de línea.
uniform float halo_width : hint_range(1.0, 10.0, 0.1) = 4.0;

#ifdef NEON_DUAL_COLOR
group_uniforms Tapa;
// Solo en neon_grid_dual: colores para las caras que miran hacia ARRIBA (en mundo).
// line_color / base_color de arriba se usan para los lados.
uniform vec4 top_line_color : source_color = vec4(0.0, 1.0, 0.35, 1.0);
uniform vec4 top_base_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
// Qué tan "hacia arriba" debe mirar una cara para ser tapa (1 = totalmente horizontal).
uniform float top_threshold : hint_range(0.0, 1.0, 0.01) = 0.7;
#endif

group_uniforms Cuadricula;
// 0 = Mundo: coordenadas globales. Cajas contiguas comparten la misma rejilla.
// 1 = Objeto: la rejilla viaja con el objeto (plataformas móviles, puertas) y
//     respeta su escala, así que funciona en cajas de cualquier tamaño.
// 2 = UV: usa las UV del mesh. Para mallas curvas hechas en Blender.
uniform int space_mode : hint_range(0, 2) = 1;
// Tamaño de cada celda, en metros (en modo UV, en "unidades de UV * uv_scale").
uniform float cell_size : hint_range(0.05, 10.0, 0.01) = 1.0;
// Grosor de la línea, en las mismas unidades que cell_size.
uniform float line_width : hint_range(0.001, 1.0, 0.001) = 0.04;
// Desplaza la rejilla. Con 0.5 las líneas caen en los bordes de cajas de tamaño impar.
uniform vec3 grid_offset = vec3(0.0);
// Solo modo UV: cuántos metros representa 1 unidad de UV en U y en V.
uniform vec2 uv_scale = vec2(1.0, 1.0);
// Qué tan dura es la transición entre caras en modos Mundo/Objeto.
uniform float triplanar_sharpness : hint_range(1.0, 32.0, 0.5) = 8.0;

group_uniforms Animacion;
// Pulso del brillo (0 = sin pulso). Útil para puertas y botones.
uniform float pulse_amount : hint_range(0.0, 1.0, 0.01) = 0.0;
// Pulsos por segundo.
uniform float pulse_speed : hint_range(0.0, 10.0, 0.05) = 1.0;

group_uniforms Superficie;
uniform float roughness_value : hint_range(0.0, 1.0, 0.01) = 0.6;
uniform float specular_value : hint_range(0.0, 1.0, 0.01) = 0.3;
group_uniforms;

varying vec3 v_pos;
varying vec3 v_nrm;
#ifdef NEON_DUAL_COLOR
varying float v_up;
#endif

void vertex() {
#ifdef NEON_DUAL_COLOR
	v_up = normalize(mat3(MODEL_MATRIX) * NORMAL).y;
#endif
	if (space_mode == 0) {
		v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		v_nrm = mat3(MODEL_MATRIX) * NORMAL;
	} else {
		// Escala del nodo, para que 1 celda = cell_size metros aunque la caja esté escalada.
		vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		v_pos = VERTEX * s;
		v_nrm = NORMAL;
	}
}

// Devuelve la cobertura de línea (0..1) en el punto p, con antialiasing.
// halo recibe el resplandor suave alrededor de la línea.
float neon_line(vec2 p, out float halo) {
	vec2 c = p / cell_size;
	vec2 fw = max(fwidth(c), vec2(1e-5));
	// Distancia a la línea más cercana: 0 sobre la línea, 0.5 en el centro de la celda.
	vec2 d = abs(fract(c - 0.5) - 0.5);
	float hw = 0.5 * line_width / cell_size;
	vec2 l = 1.0 - smoothstep(vec2(hw) - fw, vec2(hw) + fw, d);
	// A lo lejos las celdas miden menos de un píxel: se mezcla hacia el valor medio
	// para evitar parpadeo (moiré).
	vec2 far = smoothstep(vec2(0.15), vec2(0.45), fw);
	l = mix(l, vec2(min(2.0 * hw, 1.0)), far);
	vec2 h = 1.0 - smoothstep(vec2(0.0), vec2(hw * halo_width) + fw, d);
	h *= 1.0 - far;
	halo = max(h.x, h.y);
	return max(l.x, l.y);
}

void fragment() {
	float line;
	float halo;
	if (space_mode == 2) {
		line = neon_line(UV * uv_scale + grid_offset.xy, halo);
	} else {
		vec3 p = v_pos + grid_offset;
		vec3 w = pow(abs(normalize(v_nrm)), vec3(triplanar_sharpness));
		w /= max(w.x + w.y + w.z, 1e-5);
		float hx;
		float hy;
		float hz;
		float lx = neon_line(p.zy, hx);
		float ly = neon_line(p.xz, hy);
		float lz = neon_line(p.xy, hz);
		line = lx * w.x + ly * w.y + lz * w.z;
		halo = hx * w.x + hy * w.y + hz * w.z;
	}

	vec4 lc = line_color;
	vec4 bc = base_color;
#ifdef NEON_DUAL_COLOR
	// Tapa vs. lados según hacia dónde mira la cara en el mundo (funciona aunque el bloque gire).
	float top = step(top_threshold, v_up);
	lc = mix(lc, top_line_color, top);
	bc = mix(bc, top_base_color, top);
#endif

	float pulse = 1.0 + pulse_amount * sin(TIME * pulse_speed * TAU);
	float glow = (line + halo * halo_strength) * emission_energy * pulse;

	ALBEDO = mix(bc.rgb, lc.rgb, line);
	EMISSION = lc.rgb * glow;
	METALLIC = 0.0;
	ROUGHNESS = roughness_value;
	SPECULAR = specular_value;

#ifdef NEON_TRANSLUCENT
	ALPHA = clamp(mix(bc.a, lc.a, line) + halo * halo_strength * lc.a, 0.0, 1.0);
#endif
}
