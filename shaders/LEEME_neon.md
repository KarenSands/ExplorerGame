# Cuadrícula neón: cómo usarla

## Dónde van los archivos
Copia la carpeta `shaders/` entera a la raíz de tu proyecto, para que quede `res://shaders/`.
El include y los materiales usan esa ruta. Si la cambias, edita la línea `#include` de los dos `.gdshader` y la ruta del `ext_resource` de cada `.tres`.

| Archivo | Para qué |
|---|---|
| `neon_grid.gdshader` | Versión opaca (pisos, bloques, paredes, botones) |
| `neon_grid_translucent.gdshader` | Versión translúcida (puertas, bloques especiales) |
| `neon_grid.gdshaderinc` | Código común; no se asigna directo |
| `materiales/neon_verde_piso.tres` | Pisos y bloques, modo Objeto |
| `materiales/neon_magenta_pared.tres` | Paredes rectas, modo Mundo |
| `materiales/neon_magenta_tunel_uv.tres` | Paredes curvas del túnel (mesh de Blender), modo UV |
| `materiales/neon_azul_translucido.tres` | Puertas y bloques especiales, con pulso suave |
| `materiales/neon_amarillo_boton.tres` | Botones, celda pequeña y pulso |
| `materiales/neon_entorno.tres` | Environment con fondo negro y Glow listo |

Asigna el material en `MeshInstance3D > Geometry > Material Override` (o en `Surface Material Override`).
Si dos objetos necesitan valores distintos, pulsa **Make Unique** en el material antes de cambiarlo.

## Parámetros
- **line_color / base_color**: color de líneas y del relleno. En la translúcida, el alfa de cada uno es su opacidad.
- **emission_energy**: brillo de las líneas. Por encima de 1 lo recoge el Glow.
- **halo_strength / halo_width**: resplandor suave pegado a la línea.
- **space_mode**:
  - `0 Mundo`: rejilla global; bloques contiguos comparten líneas. Ideal para el suelo y paredes estáticas.
  - `1 Objeto`: la rejilla viaja con el objeto y tiene en cuenta su escala. Úsalo en plataformas móviles, cajas empujables y puertas.
  - `2 UV`: usa las UV del mesh. Para las paredes curvas.
- **cell_size**: metros por celda. **line_width**: grosor en metros.
- **grid_offset**: mueve la rejilla. Si una caja tiene tamaño impar (3 m, por ejemplo) y las líneas no caen en sus bordes, prueba 0.5 en ese eje.
- **uv_scale**: solo modo UV; cuántos metros mide 1 unidad de UV.
- **pulse_amount / pulse_speed**: latido del brillo (pulsos por segundo).

Truco para que los bordes de las cajas brillen: haz que su tamaño sea múltiplo de `cell_size` y, en modo Mundo, colócalas alineadas a la rejilla (activa el snap del editor con el mismo paso).

## Glow en el WorldEnvironment
Lo más rápido: crea un nodo `WorldEnvironment` y arrastra `materiales/neon_entorno.tres` a su propiedad **Environment**. A mano sería:

1. **Background > Mode**: Custom Color, negro.
2. **Ambient Light > Source**: Color, casi negro (0.04, 0.04, 0.06). Así los objetos no se ven grises.
3. **Tonemap > Mode**: Linear. Con Filmic/ACES/AgX los neones se lavan hacia blanco; pruébalos si te gusta ese look.
4. **Glow**: Enabled.
   - Levels: 2 = 0.6, 3 = 1, 4 = 0.6, 5 = 0.4 (el 1 apagado). Los niveles bajos dan halo fino; los altos, neblina amplia.
   - Intensity 0.9, Strength 1, Bloom 0.
   - Blend Mode: Screen (Additive si quieres más agresivo).
   - HDR Threshold 0.9: solo brilla lo que supera ~1, o sea las líneas, no el relleno negro.
5. Si hay luces en la escena, que sean pocas y tenues: el neón ya ilumina visualmente.

Recomendado usar el renderer **Forward+**. Si el glow se ve demasiado, baja `emission_energy` en los materiales antes que tocar el entorno.

## Paredes curvas del túnel (Blender)
En una superficie curva el modo Mundo/Objeto deforma las líneas, porque proyecta desde 3 ejes. Usa el material **neon_magenta_tunel_uv** (modo UV) y prepara las UV así:

1. **Topología en tiras**: modela la pared como una franja de quads (por ejemplo, un plano subdividido y doblado, o un arco con Screw/Curve). Evita triángulos y n-gons en la zona visible.
2. **Cortes cada metro**: pon un edge loop cada 1 m a lo largo del túnel. No es obligatorio, pero ayuda a que las UV no se estiren.
3. **Desplegar**: selecciona toda la cara, marca una cara de referencia y usa **UV > Follow Active Quads** con *Length Average*. Te queda un rectángulo recto aunque la pared sea curva.
4. **UV en metros**: escala la isla UV para que 1 unidad de UV = 1 metro real. Ejemplo: pared de 20 m de largo y 4 m de alto (medido a lo largo de la curva), escala la isla para que mida 20 × 4 en el editor UV. Salirse del cuadro 0–1 no importa porque no hay textura. Así dejas `uv_scale = (1, 1)` y la cuadrícula coincide con la del suelo.
   - Alternativa: deja la isla en 0–1 y pon en Godot `uv_scale = (20, 4)`.
5. **Antes de exportar**: aplica escala y rotación (Ctrl+A > All Transforms), Shade Smooth (o Shade Auto Smooth) para la curva, y revisa que las normales miran hacia dentro del túnel si el jugador está dentro (Overlays > Face Orientation: azul hacia la cámara).
6. **Exportar** como glTF 2.0 (.glb) con UVs y normales. En Godot, ponle el material en **Surface Material Override** del MeshInstance3D importado.
7. Si en la unión entre el túnel y el suelo las líneas no casan, ajusta `grid_offset.x/.y` del material del túnel.
