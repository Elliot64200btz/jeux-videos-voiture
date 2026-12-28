shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Voitures garées de Grandval : silhouettes de outils/voitures_loin.py dessinées par paquets, donc sans dégâts.
// La carrosserie prend la teinte de chaque voiture ; le reste lit sa couleur au sommet (voir car_far.gdshader).

uniform bool body = true;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
varying vec3 tint;
varying float shade;
varying vec2 kind;
varying vec3 place;

void vertex() {
	tint = body ? INSTANCE_CUSTOM.rgb : COLOR.rgb * COLOR.rgb;
	shade = body ? COLOR.g : COLOR.a;
	kind = body ? vec2(0.0) : UV;
	place = VERTEX;
}

void fragment() {
	float n = texture(noise_texture, place.zy * 1.3 + place.x * 0.7).r;
	int sort = int(kind.y + 0.5);
	bool shiny = sort == 1 || sort == 2 || sort == 3 || sort == 5;
	float dirt = 0.30 * smoothstep(0.95, 0.12, place.y) * (0.30 + n * 0.9) * (sort == 1 ? 0.35 : 1.0);
	ALBEDO = mix(sort == 4 ? vec3(0.32) : tint, vec3(0.155, 0.125, 0.088), dirt) * (body ? mix(0.35, 1.0, shade) : 1.0);
	METALLIC = kind.x * (1.0 - dirt);
	ROUGHNESS = body ? mix(0.22, 0.6, dirt) : (shiny ? 0.05 : mix(0.75, 0.3, kind.x));
	SPECULAR = shiny ? 0.7 : 0.5;
	CLEARCOAT = body ? 0.8 * (1.0 - dirt) : 0.0;
	CLEARCOAT_ROUGHNESS = 0.06;
	AO = shade;
}
