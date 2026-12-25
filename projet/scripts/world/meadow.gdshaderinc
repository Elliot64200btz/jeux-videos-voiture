// Couleur de l'herbe, commune au sol du village, à la campagne et aux touffes en 3D.
// close : photo de pelouse de près, broad : la même à grande échelle, dry_ : photo d'herbe sèche.

vec3 meadow(vec3 close, float broad, vec3 dry_, float n1, float n2) {
	vec3 col = close * mix(1.0, broad * 8.0, 0.45) * vec3(0.92, 0.98, 1.10);
	col = mix(col, col * vec3(1.32, 1.12, 0.86), smoothstep(0.45, 0.70, n1));
	col = mix(col, dry_ * vec3(0.62, 0.74, 0.54), smoothstep(0.55, 0.78, n1 * 0.5 + n2 * 0.5) * 0.55);
	col = mix(col, vec3(dot(col, vec3(0.30, 0.59, 0.11))) * vec3(1.02, 1.0, 0.82), 0.30);
	return col * vec3(0.84, 0.92, 0.84);
}
