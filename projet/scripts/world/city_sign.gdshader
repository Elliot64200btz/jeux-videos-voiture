shader_type spatial;
render_mode diffuse_burley, depth_draw_never;
// Lettres d'enseigne : peintes le jour, éclairées le soir.

uniform sampler2D names : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float evening = 0.0;
uniform float late = 0.0;

void fragment() {
	vec4 t = texture(names, UV);
	ALBEDO = t.rgb * 0.85;
	EMISSION = t.rgb * evening * (1.0 - 0.7 * late) * 1.3;
	ALPHA = t.a;
	ROUGHNESS = 0.4;
}
