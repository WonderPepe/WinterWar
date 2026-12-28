shader_type spatial;
// L4: the inside of the log bunker. The weather's haze would lie as a grey veil in the dark room, so it is off
// here; only from further away (seen through the firing hole or the door) the room fades like the rest of the
// battlefield. `haze_color` / `haze_density` are set by DuskLight with every change of the weather.
render_mode fog_disabled;

uniform vec3 haze_color : source_color = vec3(0.6, 0.65, 0.7);
uniform float haze_density = 0.0;
uniform float haze_from = 7.0; // metres: longer than the room (only for a viewer who stands in it)

varying flat float clear_air; // 1 = the viewer is in the room ... 0 = more than 1.5 m outside

#define ROOM
#include "res://resources/shaders/bunker_wood.gdshaderinc"

void fragment() {
	vec3 n;
	float shade;
	float haze = 1.0 - exp(-haze_density * max(length(VERTEX) - haze_from * clear_air, 0.0));
	ALBEDO = wood(UV, n, shade) * (1.0 - haze);
	EMISSION = haze_color * haze;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	AO = shade;
	AO_LIGHT_AFFECT = 0.0;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
}
