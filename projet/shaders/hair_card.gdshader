shader_type spatial;
render_mode cull_disabled, depth_draw_always, alpha_to_coverage_and_one;

// Mèches, quand l'image est lissée par échantillons (MSAA) : la transparence devient une couverture partielle du point.
#include "res://shaders/hair_card.gdshaderinc"
