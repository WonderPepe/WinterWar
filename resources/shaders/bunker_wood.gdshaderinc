// L4: the logs and planks of the bunker – shared by bunker_inside.gdshader and bunker_outside.gdshader.
// How much daylight reaches each corner of the model was worked out beforehand (tools/bunker/make_mesh.py) and is
// stored in the vertex colour: r, g = the way most of it comes from, b = brightness of this log / plank,
// a = square root of the light (1 = open sky). It only dims the sky's light, so battle weather, dusk, muzzle
// flashes and the sun through the firing hole all work as usual.

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_strength = 0.8;
uniform float brightness = 1.45;
uniform float room_light = 1.62; // eyes get used to the dark: higher = a lighter room
uniform float weathered = 0.5; // out in the open the wood turns grey

varying vec3 wood_normal;
varying vec3 wood_along;
varying vec3 light_from;
varying float light;
varying float piece;

void vertex() {
	wood_normal = NORMAL;
	wood_along = TANGENT;
	vec2 o = COLOR.rg * 2.0 - 1.0; // octahedral: a direction in two numbers
	vec3 d = vec3(o.x, 1.0 - abs(o.x) - abs(o.y), o.y);
	if (d.y < 0.0) {
		d.xz = (1.0 - abs(d.zx)) * vec2(d.x >= 0.0 ? 1.0 : -1.0, d.z >= 0.0 ? 1.0 : -1.0);
	}
	light_from = d;
	light = COLOR.a;
	piece = COLOR.b * 1.25;
#ifdef ROOM
	vec3 eye = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz; // the room: 5 x 4.5 m, 2.4 m high
	vec3 outside = max(abs(eye - vec3(0.0, -0.2, 0.0)) - vec3(2.5, 1.2, 2.25), 0.0);
	clear_air = 1.0 - smoothstep(0.0, 1.5, length(outside));
#endif
}

// Returns the colour; n = normal with the wood's relief, shade = share of the sky's light.
vec3 wood(vec2 uv, out vec3 n, out float shade) {
	vec3 col = texture(albedo_texture, uv).rgb;
	float open = light * light;
	col = mix(col, dot(col, vec3(0.33)) * vec3(1.04, 1.0, 0.94), weathered * open);
	vec2 bump = (texture(normal_texture, uv).xy * 2.0 - 1.0) * normal_strength;
	vec3 g = normalize(wood_normal);
	vec3 t = normalize(wood_along);
	n = normalize(g + t * bump.x + cross(g, t) * bump.y);
	// The sky's light has no direction indoors: let the relief face the hole / the door instead.
	vec3 from = normalize(light_from);
	float relief = clamp((dot(n, from) + 0.12) / (max(dot(g, from), 0.0) + 0.12), 0.35, 1.9);
	shade = clamp(room_light * pow(light, 0.55) + 0.05, 0.0, 1.0);
	return col * brightness * piece * mix(relief, 1.0, open);
}
