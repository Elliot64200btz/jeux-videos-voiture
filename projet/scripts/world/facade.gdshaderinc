// Outils communs aux fenêtres, volets et portes : repère de la façade et relief peint.
varying vec3 at;
varying vec3 wall_n;

float hash1(float p) { return fract(sin(p * 91.3458) * 47453.5453); }
float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// 1 à l'intérieur du rectangle, 0 dehors
float inside_box(vec2 p, vec2 low, vec2 high) {
	vec2 s = step(low, p) * step(p, high);
	return s.x * s.y;
}

// pente du biseau d'un panneau : dirige la lumière sur ses bords
vec2 bevel(vec2 p, vec2 low, vec2 high, float w) {
	float in_ = inside_box(p, low, high);
	vec2 a = 1.0 - smoothstep(vec2(0.0), vec2(w), p - low);
	vec2 b = 1.0 - smoothstep(vec2(0.0), vec2(w), high - p);
	return (a - b) * in_;
}
