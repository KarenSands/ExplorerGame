// Cuadrícula neón TRANSLÚCIDA: puertas, bloques especiales, campos de energía.
// El alfa de base_color controla el relleno y el de line_color las líneas.
// Requiere neon_grid.gdshaderinc en res://shaders/.
shader_type spatial;
// cull_disabled deja ver las aristas traseras a través de la caja.
// Cámbialo a cull_back si prefieres ver solo la cara frontal.
render_mode blend_mix, cull_disabled, depth_draw_opaque;

#define NEON_TRANSLUCENT
#include "res://shaders/neon_grid.gdshaderinc"
