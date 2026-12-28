shader_type spatial;
render_mode cull_disabled, diffuse_burley, depth_draw_never, shadows_disabled;
// Garde-corps de fer forgé : barreaux, volutes et main courante. UV = mètres, UV2 = taille du panneau.

float line(float d, float half_size, float px) {
	return clamp((half_size - abs(d)) / px + 0.5, 0.0, 1.0);
}

void fragment() {
	vec2 foot = max(abs(dFdx(UV)), abs(dFdy(UV)));
	float px = max(max(foot.x, foot.y), 0.0005);
	float x = mod(UV.x, 0.125) - 0.0625;
	float bars = line(x, 0.008, px);
	float rails = max(line(UV.y - UV2.y + 0.02, 0.022, px), max(line(UV.y - 0.05, 0.012, px), line(UV.y - UV2.y + 0.16, 0.010, px)));
	vec2 k = vec2(mod(UV.x, 0.25) - 0.125, UV.y - UV2.y * 0.47);
	float curls = line(length(k * vec2(1.0, 0.62)) - 0.085, 0.009, px) + line(length(k * vec2(1.0, 1.0)) - 0.034, 0.008, px);
	ALPHA = clamp(max(max(bars, rails), curls), 0.0, 1.0);
	ALBEDO = vec3(0.012, 0.013, 0.014);
	ROUGHNESS = 0.45;
	METALLIC = 0.3;
}
