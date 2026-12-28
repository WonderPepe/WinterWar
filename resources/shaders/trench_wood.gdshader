shader_type spatial;
// L5: logs, posts and slats of the trench: the bunker's wood (bunker_wood.gdshaderinc) with snow lying on it.
#include "res://resources/shaders/bunker_wood.gdshaderinc"

uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable; // snow_mask.png
uniform vec3 snow_color : source_color = vec3(0.93, 0.95, 0.98);

void fragment() {
	vec3 n;
	float shade;
	vec3 col = wood(UV, n, shade);
	vec3 g = normalize(wood_normal);
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float noise = texture(noise_texture, at.xz * 0.9 + at.y * 1.3).r * 0.65 + texture(noise_texture, at.xz * 0.23 + at.y * 0.4).b * 0.35;
	// On whatever faces up ...
	float snow = smoothstep(0.62, 0.80, n.y * 0.75 + noise * 0.55 - 0.05) * smoothstep(0.35, 0.7, light);
	// ... but trodden off the slats of the walkway (only a trace) ...
	snow *= 1.0 - 0.9 * step(0.97, g.y) * step(at.y, -1.2);
	// ... and piled against the foot of logs and posts (not on the slats' edges).
	float foot = smoothstep(-1.12, -1.38, at.y + (noise - 0.5) * 0.35) * step(g.y, 0.8) * step(-1.366, at.y);
	snow = max(snow, foot * 0.8);
	ALBEDO = mix(col, snow_color, snow);
	n = normalize(mix(n, g, snow * 0.6));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	AO = mix(shade, max(shade, 0.6), snow * 0.5);
	AO_LIGHT_AFFECT = 0.0;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
}
