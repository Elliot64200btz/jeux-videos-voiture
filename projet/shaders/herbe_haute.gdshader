shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Herbe à tondre : même image et mêmes couleurs que l'herbe du pays (voir grass.gdshader), mais plantée touffe par touffe.
// Image des brins : rouge = clarté, vert = part de paille, bleu = hauteur. COLOR.r : quelle case, COLOR.g : clarté.

uniform sampler2D tuft : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D lawn : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dry : source_color, filter_linear_mipmap, repeat_enable;
global uniform float wind;
global uniform float wetness;

varying vec3 soil;
varying float shade;

#include "res://scripts/world/meadow.gdshaderinc"

void vertex() {
	vec2 pos = MODEL_MATRIX[3].xz;
	vec3 close = textureLod(lawn, pos * 0.42, 5.0).rgb;
	float broad = dot(textureLod(lawn, pos * 0.047 + vec2(0.37, 0.11), 2.0).rgb, vec3(0.333));
	float n1 = textureLod(noise, pos * 0.0045, 0.0).r;
	float n2 = textureLod(noise, pos * 0.026 + vec2(0.5), 0.0).r;
	soil = meadow(close, broad, textureLod(dry, pos * 0.22, 5.0).rgb, n1, n2) * vec3(1.02, 1.08, 0.86) * mix(1.0, 0.62, wetness);
	shade = mix(0.86, 1.18, COLOR.g);
	float push = sin(TIME * 1.7 + pos.x * 0.6 + pos.y * 0.35) * 0.09 + sin(TIME * 3.3 + COLOR.g * 6.0) * 0.03;
	VERTEX.x += push * (0.6 + 1.8 * wind) * VERTEX.y;
	vec2 cell = COLOR.r < 0.34 ? vec2(0.0) : (COLOR.r < 0.67 ? vec2(0.5, 0.0) : vec2(0.5));
	UV = cell + (UV * 0.976 + 0.012) * 0.5;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec4 c = texture(tuft, UV);
	vec2 px = UV * vec2(textureSize(tuft, 0));
	float lod = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
	vec3 straw = mix(soil * vec3(1.35, 1.15, 0.95), vec3(0.30, 0.235, 0.105), 0.45);
	vec3 blade = mix(soil * vec3(1.0, 1.08, 0.94), straw, max(0.0, c.g - 0.12) * 0.62) * c.r * 1.85 * shade;
	float up = smoothstep(0.0, 0.42, c.b);
	ALBEDO = mix(soil * 0.62, blade * mix(0.72, 1.10, c.b), up);
	ALPHA = c.a * (1.0 + lod * 0.45);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ROUGHNESS = 0.95;
	BACKLIGHT = blade * 0.22 * up;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
