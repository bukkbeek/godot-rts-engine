// Fog layer of the minimap: same textures as the world fog.
shader_type canvas_item;

uniform sampler2D visible_texture : repeat_disable, filter_linear;
uniform sampler2D explored_texture : repeat_disable, filter_linear;
uniform vec4 unexplored_color : source_color = vec4(0.05, 0.055, 0.065, 1.0);
uniform vec4 explored_color : source_color = vec4(0.05, 0.055, 0.065, 0.55);

void fragment() {
	float seen = smoothstep(0.15, 0.85, texture(visible_texture, UV).a);
	float explored = smoothstep(0.15, 0.85, texture(explored_texture, UV).a);
	vec4 fog = mix(unexplored_color, explored_color, explored);
	COLOR = vec4(fog.rgb, fog.a * (1.0 - seen));
}
