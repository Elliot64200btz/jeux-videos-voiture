shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Store banne en toile rayée : passé par le soleil, translucide à contre-jour.

uniform vec4 stripe : source_color = vec4(0.38, 0.03, 0.03, 1.0);
uniform vec4 base : source_color = vec4(0.72, 0.68, 0.58, 1.0);
varying float across;
varying float grime;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	across = UV.x;
	grime = fract(sin(dot(floor(w.xz * 0.5), vec2(12.98, 78.23))) * 437.5);
}

void fragment() {
	float band = step(0.5, fract(across * 5.0));
	vec3 c = mix(base.rgb, stripe.rgb, band);
	c *= 0.82 + 0.18 * smoothstep(0.0, 0.7, UV.y) - 0.06 * grime;
	c *= 0.94 + 0.06 * step(0.06, abs(fract(across * 1.25) - 0.5));     // coutures
	ALBEDO = c;
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
	BACKLIGHT = c * 0.45;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
