shader_type canvas_item;
// Lettres découpées dans une tôle : peinture orange écaillée, rouille, arêtes brillantes, encore rouges quand elles arrivent.

uniform sampler2D rust_texture : source_color, repeat_enable, filter_linear_mipmap;
uniform float heat = 0.0;
uniform float shown = 1.0;
uniform float grain = 1.0;                // plus grand pour les petites lettres : la rouille garde la même allure
varying vec2 at;

void vertex() {
	at = VERTEX * grain;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// Plusieurs couches, chacune tournée : pas de quadrillage.
float layers(vec2 p) {
	float sum = 0.0;
	float force = 0.5;
	for (int i = 0; i < 5; i++) {
		sum += force * noise(p);
		p = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p * 2.07 + vec2(17.3, 9.1);
		force *= 0.5;
	}
	return sum / 0.97;
}

// La police est rangée en « distances au bord » : le contour reste net à toutes les tailles.
float letter(vec4 t, float sharp) {
	float d = max(min(t.r, t.g), min(max(t.r, t.g), t.b)) - 0.5;
	return clamp(d * sharp + 0.5, 0.0, 1.0);
}

void fragment() {
	float inside = COLOR.a;
	// relief : la lettre est éclairée par le haut
	float above = letter(texture(TEXTURE, UV - vec2(0.0, TEXTURE_PIXEL_SIZE.y * 1.3)), 7.0);
	float below = letter(texture(TEXTURE, UV + vec2(0.0, TEXTURE_PIXEL_SIZE.y * 1.3)), 7.0);
	vec2 p = at * 0.021;
	vec3 metal = texture(rust_texture, at * 0.0050).rgb;
	float tooth = dot(metal, vec3(0.45, 0.35, 0.20));
	// la peinture saute par écailles : grandes plaques, bords mangés par le grain de la rouille, petits éclats
	float wear = layers(p) + (tooth - 0.30) * 0.30;
	float chips = smoothstep(0.66, 0.70, layers(p * 5.5 + 40.0) + (tooth - 0.30) * 0.25);
	float bare = max(smoothstep(0.515, 0.530, wear), chips);
	float edge = smoothstep(0.490, 0.512, wear) * (1.0 - smoothstep(0.515, 0.525, wear));
	vec3 rust = metal * vec3(1.30, 0.86, 0.62) * (0.75 + 0.6 * layers(p * 3.0 + 9.0));
	vec3 paint = mix(vec3(0.95, 0.38, 0.06), vec3(0.72, 0.21, 0.03), layers(p * 0.9 + 3.0));
	paint *= 0.90 + 0.22 * layers(at * 0.13);
	vec3 c = mix(paint, rust, bare);
	c = mix(c, vec3(0.86, 0.72, 0.58), edge * 0.45);
	c += vec3(0.55, 0.45, 0.36) * clamp(inside - above, 0.0, 1.0);
	c *= 1.0 - 0.65 * clamp(inside - below, 0.0, 1.0);
	c = mix(c, vec3(1.0, 0.62, 0.22) * (1.2 + 0.6 * wear), heat * 0.9);
	COLOR = vec4(c, inside * shown);
}
