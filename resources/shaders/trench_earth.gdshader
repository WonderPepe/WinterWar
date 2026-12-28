shader_type spatial;
// L5: the dug earth of the trench walls, with frozen snow stuck to it and the ragged edge of soil and snow on top.
// Vertex colour (tools/trench/make_mesh.py): r = 1 for a stone, b = how snowy / 1.25, a = square root of the light
// worked out beforehand (it only dims the sky's light, like in bunker_wood.gdshaderinc).

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable; // snow_mask.png
uniform vec3 stone_color : source_color = vec3(0.50, 0.49, 0.48);
uniform vec3 snow_color : source_color = vec3(0.93, 0.95, 0.98);

varying vec3 earth_normal;
varying vec3 earth_along;
varying vec3 at;
varying vec3 seen_normal; // the wall itself without its bumps, seen from the camera

void vertex() {
	earth_normal = NORMAL;
	earth_along = TANGENT;
	seen_normal = (VIEW_MATRIX * MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 g = normalize(earth_normal);
	vec3 col = mix(texture(albedo_texture, UV).rgb, texture(albedo_texture, UV * 0.37 + 0.3).rgb, 0.35);
	vec2 bump = texture(normal_texture, UV).xy * 2.0 - 1.0;
	vec3 t = normalize(earth_along - g * dot(earth_along, g));
	float noise = texture(noise_texture, at.xz * 0.75 + at.y * 0.9).r * 0.55 + texture(noise_texture, at.xz * 2.3 + at.y * 1.7).r * 0.25 + texture(noise_texture, at.xz * 0.19).b * 0.2;
	col = mix(col, stone_color * (0.7 + 0.6 * noise), COLOR.r);
	vec3 n = normalize(g + (t * bump.x + cross(g, t) * bump.y) * 1.1 * (1.0 - COLOR.r * 0.6));
	float snow = smoothstep(0.50, 0.60, COLOR.b * 0.975 + (noise - 0.5) * 1.05 + (n.y - 0.35) * 0.3);
	ALBEDO = mix(col, snow_color * (0.93 + 0.07 * noise), snow);
	n = normalize(mix(n, g, snow * 0.7));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	float shade = clamp(1.45 * pow(COLOR.a, 0.7) + 0.05, 0.0, 1.0);
	AO = mix(shade, max(shade, 0.62), snow * 0.6);
	AO_LIGHT_AFFECT = 0.0;
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;
}

// Plain matt light, but a bump can only catch the sun where the wall itself faces it – otherwise the sun behind a wall
// shows as bright specks all over its dark side.
void light() {
	float faces = smoothstep(0.0, 0.18, dot(normalize(seen_normal), LIGHT));
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0) * faces * ATTENUATION * LIGHT_COLOR / PI;
}
