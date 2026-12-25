// Voiture brûlée, commun à toutes ses matières. panel_burnt : 0 intacte, 1 calcinée ; une pièce remplacée repart à 0.
// Le feu part du moteur, prend d'abord le haut des tôles et finit par l'arrière et les bas de caisse.
instance uniform float panel_burnt : instance_index(9) = 0.0;

// Avancée du feu en un point : 0 rien, 0,2 la peinture cloque, 0,5 tout est noir, au-delà de 0,8 la tôle est nue.
float fire_front(vec3 p, float rough) {
	return panel_burnt * 2.15 - smoothstep(-1.4, 2.2, p.z) * 0.70 - smoothstep(0.72, 0.16, p.y) * 0.42 - 0.10 + (rough - 0.5) * 0.55 * smoothstep(0.0, 0.12, panel_burnt);
}

// Tôle et métal. p : place dans la voiture, n : son sens, spots : plaques, piqûres, coulures, craquelures.
void burn_metal(vec3 p, vec3 n, vec4 spots, float big, float fine, inout vec3 col, inout float rough, inout float shine, inout float metal, inout float height) {
	if (panel_burnt < 0.002) {
		return;
	}
	float go = fire_front(p, big * 0.6 + spots.r * 0.4);
	float up = smoothstep(-0.2, 0.9, n.y);
	// la peinture cloque et brunit
	float blister = smoothstep(0.02, 0.20, go) * (1.0 - smoothstep(0.62, 0.80, go));
	float bubble = smoothstep(0.52, 0.74, spots.g * 0.65 + fine * 0.35);
	col = mix(col, col * vec3(0.52, 0.36, 0.25), smoothstep(0.0, 0.16, go));
	// suie, puis peinture carbonisée qui se fendille
	float soot = smoothstep(0.10, 0.34, go + (fine - 0.5) * 0.10);
	vec3 char_ = vec3(0.013, 0.0118, 0.0110) * (0.65 + 0.8 * fine) + vec3(0.020, 0.017, 0.015) * bubble * blister;
	char_ = mix(char_, vec3(0.060, 0.055, 0.050), spots.a * 0.55 * smoothstep(0.35, 0.6, go));
	col = mix(col, char_, soot * 0.97);
	// l'acier nu : cendre gris-blanc sur le dessus, bleu-gris recuit, rouille orange qui part des coulures et des bas
	float line = go + (spots.r - 0.5) * 0.34 + (fine - 0.5) * 0.10;
	float bare = smoothstep(0.66, 0.74, line);
	float edge = smoothstep(0.56, 0.68, line) * (1.0 - bare);
	float pale = smoothstep(0.34, 0.66, big * 0.62 + spots.g * 0.26 + up * 0.20 + (go - 1.1) * 0.10);
	float gone = smoothstep(0.42, 0.60, spots.r * 0.62 + spots.b * 0.24 * (1.0 - up) + (1.0 - big) * 0.30 - pale * 0.10);
	vec3 steel = mix(vec3(0.105, 0.100, 0.102), vec3(0.42, 0.405, 0.385), pale) * (0.72 + 0.56 * fine);
	vec3 orange = mix(vec3(0.155, 0.055, 0.021), vec3(0.42, 0.175, 0.062), spots.g * 0.7 + fine * 0.4 - 0.05);
	vec3 metal_ = mix(steel, orange, gone * mix(0.92, 0.62, pale));
	// il reste de la suie dans le bas des tôles et sous les plis
	metal_ = mix(metal_, char_ * 1.6, smoothstep(0.62, 0.30, p.y + (big - 0.5) * 0.34 + (spots.b - 0.5) * 0.18) * 0.80);
	col = mix(col, vec3(0.115, 0.100, 0.088), edge * 0.45);
	col = mix(col, metal_, bare);
	height = mix(height, 0.0, soot);
	height += blister * bubble * 0.0016 + bare * (spots.g - 0.5) * 0.0007 - edge * 0.0004;
	rough = mix(rough, mix(0.93, 0.80, pale * bare), soot);
	shine *= 1.0 - smoothstep(0.0, 0.16, go);
	metal *= 1.0 - soot;
}

// Tissu, mousse, plastique, caoutchouc : ils fondent, charbonnent, et ne laissent que des ressorts et des lambeaux.
// Renvoie faux là où il ne reste rien.
bool burn_soft(vec3 p, vec3 n, float big, float fine, inout vec3 col, inout float rough) {
	if (panel_burnt < 0.002) {
		return true;
	}
	float go = fire_front(p, big);
	col = mix(col, vec3(0.012, 0.011, 0.010) + vec3(0.035) * smoothstep(0.55, 0.8, fine), smoothstep(0.05, 0.35, go));
	col = mix(col, mix(vec3(0.085, 0.080, 0.076), vec3(0.205, 0.090, 0.040), smoothstep(0.45, 0.62, big)) * (0.5 + fine), smoothstep(0.70, 1.0, go));
	rough = mix(rough, 0.95, smoothstep(0.05, 0.3, go));
	float left = smoothstep(0.62, 1.15, go);
	if (left < 0.02) {
		return true;
	}
	// armature : fils et ressorts en travers
	vec2 q = abs(n.y) > 0.6 ? p.xz : (abs(n.x) > 0.6 ? p.zy : p.xy);
	float wire = min(abs(fract(q.x * 17.0 + 0.16 * sin(q.y * 95.0)) - 0.5) / 17.0, abs(fract(q.y * 7.0) - 0.5) / 7.0);
	return wire < 0.0042 || big * 0.55 + fine * 0.45 > left * 0.74;
}
