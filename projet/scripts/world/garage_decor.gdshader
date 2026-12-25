shader_type spatial;
render_mode diffuse_burley;
// Tout ce qui remplit le garage, en un seul maillage : objets pris dans l'image, et sol en béton sali par la même image.
// COLOR = teinte et rugosité ; UV2 = (1 pour le sol, métal)

uniform sampler2D sheet : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D concrete : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 ink = texture(sheet, UV).rgb;
	METALLIC = 0.0;
	ALBEDO = ink * COLOR.rgb;
	ROUGHNESS = COLOR.a;
	if (UV2.x > 0.5) {
		// même photo et même échelle que la dalle « concrete » de world.gd
		ALBEDO *= texture(concrete, at.xz * 0.45).rgb;
		// l'huile brille, le béton nu non
		ROUGHNESS = mix(0.32, COLOR.a, smoothstep(0.02, 0.08, ink.g));
	} else {
		METALLIC = UV2.y;
	}
}
