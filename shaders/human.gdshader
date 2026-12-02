shader_type spatial;
// Both sides are drawn so that hoods and collars have an inside.
render_mode cull_disabled;

// Photo-textured skin and clothing. The mask picks out the top (R), trousers (G), shoes (B)
// and bare skin (A), so clothes can be recoloured and the skin matched to another face.
uniform sampler2D albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mask : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform vec3 top_colour = vec3(0.2);      // linear
uniform vec3 legs_colour = vec3(0.2);      // linear
uniform vec3 shoes_colour = vec3(0.2);      // linear
uniform vec3 amount = vec3(0.0);       // how far top, trousers and shoes are recoloured
uniform vec3 mean = vec3(0.2);         // typical brightness of each in the photograph
uniform vec3 skin_gain = vec3(1.0);
uniform float skin_only = 0.0;         // the head is skin and hair all over

void fragment() {
	vec3 colour = texture(albedo, UV).rgb;
	vec4 parts = texture(mask, UV) * (1.0 - skin_only);
	float light = dot(colour, vec3(0.2126, 0.7152, 0.0722));
	// the photograph supplies the folds and seams, the chosen colour the dye
	vec3 shade = clamp(vec3(light) / max(mean, vec3(0.012)), vec3(0.0), vec3(2.4));
	colour = mix(colour, (top_colour + 0.005) * shade.r, parts.r * amount.r);
	colour = mix(colour, (legs_colour + 0.005) * shade.g, parts.g * amount.g);
	colour = mix(colour, (shoes_colour + 0.005) * shade.b, parts.b * amount.b);
	float skin = max(parts.a, skin_only);
	colour = mix(colour, colour * skin_gain, skin);
	if (!FRONT_FACING) {
		colour *= 0.4;
	}
	ALBEDO = colour;
	ROUGHNESS = mix(0.9, 0.62, skin);
	SPECULAR = mix(0.1, 0.25, skin);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	// a little warmth in the shadows, as light does under skin
	EMISSION = colour * vec3(0.045, 0.018, 0.01) * skin;
}
