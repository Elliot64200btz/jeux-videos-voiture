shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Coussins de mousse dans les joints d'une voiture abandonnée.
uniform sampler2D moss_texture : source_color, filter_linear_mipmap, repeat_enable;
global uniform float wetness;
instance uniform float panel_growth : instance_index(6) = 1.0;
varying float shade;

void vertex() {
	shade = COLOR.g;
	if (COLOR.r > panel_growth) {
		VERTEX = vec3(0.0, -50.0, 0.0);
	}
}

void fragment() {
	vec3 t = texture(moss_texture, UV).rgb;
	float tuft = dot(t, vec3(1.4));
	ALBEDO = t * mix(0.35, 1.10, tuft) * mix(0.55, 1.05, shade) * mix(1.0, 0.75, wetness);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	BACKLIGHT = t * 0.25;
	AO = shade;
	AO_LIGHT_AFFECT = 0.5;
}
