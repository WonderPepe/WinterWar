shader_type spatial;
// F1: stones and wood on the battlefield in one material (one draw call per piece of the field).
// Vertex colour (tools/build_field.gd): r = height above the ground (0 … 1 = 0 … 0.8 m), g = lighter / darker,
// b = shade at the foot, a = what it is: 0 bark, 0.5 cut or broken wood, 1 stone.

uniform sampler2D stone_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bark_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable; // snow_mask.png
uniform vec3 stone_tint : source_color = vec3(0.86, 0.85, 0.83);
uniform vec3 wood_tint : source_color = vec3(0.85, 0.80, 0.76);
uniform vec3 broken_color : source_color = vec3(0.50, 0.37, 0.23);
uniform vec3 snow_color : source_color = vec3(0.88, 0.91, 0.95);
uniform float stone_snow : hint_range(0.0, 1.5) = 0.80; // How much snow lies on top.
uniform float wood_snow : hint_range(0.0, 1.5) = 0.82;

varying vec3 at;
varying vec3 facing;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(facing);
	float is_stone = step(0.75, COLOR.a);
	float is_broken = step(0.25, COLOR.a) - is_stone;
	// Stones have no texture coordinates: the picture is laid on from the side the stone faces most.
	vec3 side = abs(n);
	vec3 dx = dFdx(at) * 0.9;
	vec3 dy = dFdy(at) * 0.9;
	vec3 p = at * 0.9;
	vec3 stone;
	if (side.y > max(side.x, side.z)) {
		stone = textureGrad(stone_texture, p.xz, dx.xz, dy.xz).rgb;
	} else if (side.x > side.z) {
		stone = textureGrad(stone_texture, p.zy, dx.zy, dy.zy).rgb;
	} else {
		stone = textureGrad(stone_texture, p.xy, dx.xy, dy.xy).rgb;
	}
	vec3 bark = texture(bark_texture, UV).rgb;
	vec3 col = mix(bark * wood_tint, stone * stone_tint, is_stone) * (0.65 + 0.7 * COLOR.g);
	col = mix(col, broken_color * (0.7 + 0.6 * COLOR.g), is_broken);
	float noise = texture(noise_texture, at.xz * 0.9 + at.y * 0.7).b * 0.6 + texture(noise_texture, at.xz * 0.33 + at.y * 0.4).r * 0.4;
	float lying = mix(wood_snow, stone_snow, is_stone) * 0.75;
	float snow = smoothstep(0.0, 0.18, n.y - 1.02 + lying + (noise - 0.5) * 0.7);
	float foot = smoothstep(0.24, 0.05, COLOR.r + (noise - 0.5) * 0.22);
	ALBEDO = mix(col * COLOR.b, snow_color, max(snow, foot * 0.9));
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;
}

// The same soft light as on the snow (snow.gdshader).
void light() {
	DIFFUSE_LIGHT += clamp((dot(NORMAL, LIGHT) + 0.12) / 1.12, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
}
