shader_type spatial;
render_mode cull_disabled, specular_disabled;
// F1: bushes, dry grass, pine branches and barbed wire: flat pictures with holes.
// Vertex colour: g = lighter / darker, b = 1 fades out at fade_end (pines and wire: 0 = never), a = frost.

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform float texture_pixels = 1024.0;
uniform float fade_end = 120.0; // Set by the quality level (Battlefield.set_plant_distance).

varying float far;

void vertex() {
	far = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec4 t = texture(albedo_texture, UV);
	// Thin twigs would vanish in the small far-away versions of the picture: make them a little stronger there.
	vec2 dx = dFdx(UV) * texture_pixels;
	vec2 dy = dFdy(UV) * texture_pixels;
	float mip = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	ALPHA = t.a * (1.0 + mip * 0.28) * (1.0 - smoothstep(fade_end * 0.8, fade_end, far) * COLOR.b);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 grey = mix(vec3(dot(t.rgb, vec3(0.33))), t.rgb, 0.72);
	ALBEDO = mix(grey * (0.6 + 0.6 * COLOR.g), vec3(0.8, 0.84, 0.9), 0.2 * COLOR.a);
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz); // lit like the ground they stand on
}

void light() { // twigs are lit from behind as well
	DIFFUSE_LIGHT += (0.20 + 0.45 * clamp(dot(NORMAL, LIGHT) + 0.3, 0.0, 1.0)) * ATTENUATION * LIGHT_COLOR / PI;
}
