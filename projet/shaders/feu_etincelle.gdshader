shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;

// Étincelles et escarbilles : un trait étiré dans le sens de sa course, qui refroidit du blanc au rouge.
uniform float power = 1.0;
uniform float thickness = 0.006;      // demi-largeur du trait, en mètres
uniform float trail = 0.055;          // longueur du trait, en mètres
varying float heat;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 along = MODEL_MATRIX[1].xyz;                       // axe de la vitesse, longueur comprise
	float size = max(length(MODEL_MATRIX[0].xyz), 1e-4);
	vec3 to_eye = CAMERA_POSITION_WORLD - at;
	float far = max(length(to_eye), 0.05);
	vec3 side = normalize(cross(normalize(along), to_eye / far) + vec3(1e-5));
	// de loin, le trait ne descend pas sous un point d'écran : il pâlit au lieu de scintiller
	float thin = max(size * thickness, far * 0.0016);
	vec3 p = at + side * VERTEX.x * thin * 2.0 + normalize(along) * VERTEX.y * size * trail;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	heat = COLOR.a * min(1.0, size * thickness / thin);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float glow = exp(-q.x * q.x * 5.0) * (1.0 - q.y * q.y);
	ALBEDO = COLOR.rgb * glow * heat * power;
}
