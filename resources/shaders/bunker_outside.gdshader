shader_type spatial;
// L4: the outside of the log bunker (haze like everything else out there).
#include "res://resources/shaders/bunker_wood.gdshaderinc"

void fragment() {
	vec3 n;
	float shade;
	ALBEDO = wood(UV, n, shade);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	AO = shade;
	AO_LIGHT_AFFECT = 0.0;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
}
