// Fog of war, drawn as a full-screen pass. Each pixel finds its world position from
// the depth buffer and darkens it by the fog textures from RTSFogOfWar.
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, blend_mix, fog_disabled, shadows_disabled;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
// Alpha 1 where the viewer's team sees now / has ever seen.
uniform sampler2D visible_texture : repeat_disable, filter_linear;
uniform sampler2D explored_texture : repeat_disable, filter_linear;
uniform vec2 map_origin = vec2(-60.0, -60.0);
uniform vec2 map_size = vec2(120.0, 120.0);
uniform vec4 unexplored_color : source_color = vec4(0.05, 0.055, 0.065, 0.94);
uniform vec4 explored_color : source_color = vec4(0.05, 0.055, 0.065, 0.55);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).x;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	vec2 uv = (world.xz - map_origin) / map_size;
	float inside = step(0.0, uv.x) * step(0.0, uv.y) * step(uv.x, 1.0) * step(uv.y, 1.0);
	// smoothstep turns the blocky cell edges into a soft, even border.
	float seen = smoothstep(0.15, 0.85, texture(visible_texture, uv).a) * inside;
	float explored = smoothstep(0.15, 0.85, texture(explored_texture, uv).a) * inside;
	vec4 fog = mix(unexplored_color, explored_color, explored);
	ALBEDO = fog.rgb;
	ALPHA = fog.a * (1.0 - seen);
}
