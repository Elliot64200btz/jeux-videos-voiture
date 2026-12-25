shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// Mèches, quand l'image est lissée dans le temps (MetalFX sur Mac) : transparence tramée, avec vecteurs de mouvement.
#define TRAMEE
#include "res://shaders/hair_card.gdshaderinc"
