shader_type canvas_item;
uniform vec2 centre;
uniform vec2 span;

void fragment() {
	float distance_from_centre = length((UV-centre)/span);
	float feather = max(fwidth(distance_from_centre),0.001);
	COLOR.a *= 1.0-smoothstep(0.49-feather,0.49+feather,distance_from_centre);
}
