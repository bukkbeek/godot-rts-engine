// Team color shader for RTS Engine entities.
// One shared material for all players: the player color is a per-instance
// uniform set by RTSTeamColorComponent, so meshes still batch.
shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

// Base (non-team) color of the surface.
uniform vec4 base_color : source_color = vec4(0.8, 0.8, 0.8, 1.0);
// How much of the surface takes the team color (0 = none, 1 = all).
uniform float team_tint : hint_range(0.0, 1.0) = 1.0;
// Optional mask: white areas take the team color, black keep base_color.
uniform sampler2D team_mask : source_color, hint_default_white;
uniform float roughness : hint_range(0.0, 1.0) = 0.8;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;

// Set per instance by RTSTeamColorComponent, in sRGB (like the palette).
// Instance uniforms are not converted automatically, so fragment() linearizes it.
instance uniform vec4 team_color = vec4(1.0, 1.0, 1.0, 1.0);
// Fallback for the Compatibility renderer, where per-instance uniforms are not
// reliable: RTSTeamColorComponent then uses one material copy per player color.
uniform bool use_material_color = false;
uniform vec4 material_team_color = vec4(1.0, 1.0, 1.0, 1.0);

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void fragment() {
	float mask = texture(team_mask, UV).r * team_tint;
	vec3 player_color = use_material_color ? material_team_color.rgb : team_color.rgb;
	ALBEDO = mix(base_color.rgb, srgb_to_linear(player_color), mask);
	ROUGHNESS = roughness;
	METALLIC = metallic;
}
