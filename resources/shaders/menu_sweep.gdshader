shader_type canvas_item;
// UX5c: the selected main-menu button's shade – white → black → white, sliding slowly from left to
// right (owner-approved mockup "version B": 760 px pattern, one pass every 8 s). Soft and without
// fine detail, so the movement can't shimmer (unlike a moving photo – UX5b).

uniform float width_px = 380.0; // the button's width (set by main_menu.gd)
uniform float pattern_px = 760.0;
uniform float seconds_per_pass = 8.0;
uniform vec4 light : source_color = vec4(1.0, 1.0, 1.0, 0.34);
uniform vec4 dark : source_color = vec4(0.0, 0.0, 0.0, 0.45);

void fragment() {
	float x = UV.x * width_px - TIME * pattern_px / seconds_per_pass;
	float k = abs(fract(x / pattern_px) * 2.0 - 1.0); // 1 at the pattern's ends (light), 0 in the middle (dark)
	COLOR = mix(dark, light, k);
}
