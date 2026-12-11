shader_type canvas_item;
render_mode unshaded;

uniform sampler2D paintings : source_color, filter_linear, repeat_disable;
uniform vec2 cell;
uniform float progress;
uniform vec2 drift;

void fragment() {
	vec2 local = (UV - 0.5) * (0.99 - 0.07 * progress) + 0.5 + drift * (progress - 0.5);
	vec3 ink = texture(paintings, (cell + clamp(local, vec2(0.003), vec2(0.997))) / 3.0).rgb;
	float edge = smoothstep(0.0, 0.13, UV.x) * smoothstep(0.0, 0.13, 1.0-UV.x)
		* smoothstep(0.0, 0.09, UV.y) * smoothstep(0.0, 0.09, 1.0-UV.y);
	float fiber = sin(UV.y*76.0 + sin(UV.y*31.0)*5.0)*0.024;
	float reveal = 1.0-smoothstep(progress*5.5-0.13,progress*5.5+0.04,UV.x+fiber);
	COLOR *= vec4(ink,edge*reveal);
}
