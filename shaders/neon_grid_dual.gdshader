// Cuadrícula neón OPACA de dos colores: tapa (caras hacia arriba) y lados.
// Pensado para bloques/BoxMesh con tapa verde y lados magenta.
// Requiere neon_grid.gdshaderinc en res://shaders/.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque;

#define NEON_DUAL_COLOR
#include "res://shaders/neon_grid.gdshaderinc"
