shader_type canvas_item;

// Dry filaments reach the paper at slightly different points along the stroke.
uniform float written : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float fibre = sin(UV.y * 98.0) * 0.019 + sin(UV.y * 378.0) * 0.008;
	float tip = mix(-0.04, 1.18, written) + fibre;
	COLOR.a *= smoothstep(0.0, 0.15, tip - UV.x);
}
