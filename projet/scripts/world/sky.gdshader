shader_type sky;
// Ciel : photo de nuages réels, recolorée selon l'heure et le temps qu'il fait, soleil, lune et étoiles.

uniform sampler2D photo : filter_linear, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float spin = 0.0;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform vec3 sun_tint = vec3(1.0);
uniform float day = 1.0;       // 0 la nuit, 1 en plein jour
uniform float dusk = 0.0;      // lever et coucher
uniform float cover = 0.0;     // couverture nuageuse
uniform float haze = 0.0;      // brume et pluie à l'horizon
uniform vec3 haze_color = vec3(0.6);
uniform float flash = 0.0;     // éclair
uniform vec3 ground = vec3(0.1); // lumière renvoyée par le sol : elle éclaire ce qui est à l'ombre
global uniform float cloud_drift; // les nuages avancent, sans recalculer les reflets à chaque image

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 d = EYEDIR;
	float cs = cos(spin);
	float sn = sin(spin);
	vec3 q = vec3(d.x * cs + d.z * sn, d.y, -d.x * sn + d.z * cs);
	vec2 uv = vec2(atan(q.x, -q.z) / TAU, acos(clamp(q.y, -1.0, 1.0)) / PI);
	vec3 c = textureLod(photo, uv, 0.0).rgb;
	// le soleil de la photo est effacé : le nôtre le remplace, à la bonne hauteur
	float old_sun = smoothstep(0.80, 0.97, dot(q, vec3(-0.373, 0.741, 0.558)));
	float peak = max(c.r, max(c.g, c.b));
	c *= mix(1.0, min(1.0, 0.85 / max(peak, 0.001)), old_sun);
	c = min(c, vec3(2.4));
	float light = dot(c, vec3(0.2126, 0.7152, 0.0722));
	float cloud = 1.0 - smoothstep(0.30, 0.54, (c.b - c.r) / max(c.b, 0.001));
	float up = max(d.y, 0.0);
	float horizon = pow(1.0 - up, 5.0);
	float toward = max(dot(d, sun_dir), 0.0);
	float flat_toward = max(dot(normalize(vec3(d.x, 0.0, d.z) + vec3(0.0001)), normalize(vec3(sun_dir.x, 0.0, sun_dir.z) + vec3(0.0001))), 0.0);

	// ciel pur de nuit et de crépuscule
	vec3 night = mix(vec3(0.0035, 0.0060, 0.0150), vec3(0.010, 0.014, 0.026), horizon);
	vec3 evening = mix(vec3(0.050, 0.085, 0.20), vec3(0.30, 0.24, 0.26), pow(1.0 - up, 3.0));
	evening = mix(evening, vec3(1.05, 0.42, 0.13), pow(1.0 - up, 7.0) * pow(flat_toward, 3.0));
	evening += vec3(0.9, 0.30, 0.08) * pow(toward, 10.0) * 0.5;
	vec3 pure = mix(night, evening, dusk);
	// nuages : éclairés par le soleil couchant ou par la lune
	vec3 lit = mix(vec3(0.012, 0.016, 0.026), mix(vec3(0.22, 0.20, 0.27), vec3(1.0, 0.45, 0.24), 0.35 + 0.65 * pow(flat_toward, 2.0)), dusk) * light * 1.5;
	vec3 late = mix(pure, lit, cloud * 0.85);
	vec3 col = mix(late, c, day);

	// couvert : la nappe de nuages cache tout, avec un peu de relief
	vec2 sheet = d.xz / (up + 0.16);
	float n = texture(noise, sheet * 0.035 + vec2(cloud_drift, 0.0)).r * 0.6 + texture(noise, sheet * 0.11 + vec2(cloud_drift * 2.3, 0.3)).r * 0.4;
	vec3 grey = vec3(0.50, 0.54, 0.60) * mix(0.55, 1.10, smoothstep(0.25, 0.75, n)) * mix(0.75, 1.05, horizon);
	grey *= mix(0.012, 1.0, day) + 0.20 * dusk;
	col = mix(col, grey, cover);

	// soleil, lune, étoiles
	float open_sky = 1.0 - cover;
	float veil = 1.0 - 0.75 * cloud * smoothstep(0.35, 0.8, light);
	col += sun_tint * (smoothstep(0.99985, 0.99995, toward) * 30.0 + pow(toward, 900.0) * 6.0 + pow(toward, 60.0) * 0.55 + pow(toward, 8.0) * 0.10) * open_sky * veil * smoothstep(-0.09, 0.0, sun_dir.y);
	float dark = 1.0 - max(day, dusk * 0.8);
	if (dark > 0.02 && d.y > -0.02 && !AT_CUBEMAP_PASS) {
		vec3 stars = vec3(0.0);
		// Voie lactée : une traînée laiteuse, des étoiles plus serrées
		vec3 pole = normalize(vec3(0.62, 0.40, -0.67));
		float belt = exp(-pow(dot(d, pole) * 4.2, 2.0));
		float dust = texture(noise, vec2(atan(d.x, d.z) * 0.9, dot(d, pole) * 1.6)).r;
		stars += vec3(0.60, 0.70, 1.0) * belt * smoothstep(0.30, 0.80, dust) * 0.020;
		for (int k = 0; k < 2; k++) {
			float grid = k == 0 ? 95.0 : 210.0;
			vec3 cell = floor(d * grid);
			vec3 inside = fract(d * grid) - 0.5;
			float pick = hash(cell + float(k) * 17.0);
			float many = k == 0 ? 0.9975 : 0.9940 - 0.010 * belt;
			vec3 spot = (vec3(hash(cell + 3.1), hash(cell + 5.7), hash(cell + 9.3)) - 0.5) * 0.4;
			float wide = k == 0 ? 0.16 : 0.24;
			float power = pow(fract(pick * 7919.0), 3.0);
			vec3 hue = mix(vec3(1.0, 0.80, 0.62), vec3(0.72, 0.84, 1.0), fract(pick * 4177.0));
			stars += hue * step(many, pick) * exp(-dot(inside - spot, inside - spot) / (wide * wide) * 2.2) * (k == 0 ? 0.9 + 2.6 * power : 0.22 + 0.7 * power);
		}
		col += stars * dark * (1.0 - cloud * 0.9) * open_sky * smoothstep(0.0, 0.22, d.y);
	}
	if (dark > 0.02) {
		float m = max(dot(d, moon_dir), 0.0);
		float disc = smoothstep(0.99988, 0.99992, m);
		vec3 across = normalize(cross(moon_dir, vec3(0.0, 1.0, 0.0)));
		vec2 on_disc = vec2(dot(d, across), dot(d, cross(across, moon_dir))) / 0.0155;
		vec3 face = vec3(1.0, 0.97, 0.88) * mix(0.42, 1.0, smoothstep(0.32, 0.62, texture(noise, on_disc * 0.16 + 0.21).r)) * 2.6;
		col = mix(col, face, disc * dark * open_sky);
		col += vec3(0.55, 0.65, 0.85) * (pow(m, 900.0) * 0.30 + pow(m, 120.0) * 0.05 + pow(m, 14.0) * 0.012) * dark * open_sky;
	}
	// brume près de l'horizon
	col = mix(col, haze_color, haze * smoothstep(0.42, 0.0, d.y));
	col += vec3(0.55, 0.62, 0.80) * flash * (0.4 + 0.6 * n);
	if (AT_CUBEMAP_PASS) {
		col = mix(col, ground, smoothstep(0.03, -0.08, d.y));
	}
	COLOR = col;
}
