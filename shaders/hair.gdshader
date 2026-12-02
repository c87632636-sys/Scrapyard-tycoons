shader_type spatial;
render_mode cull_disabled;

// Hair cards are seen from both sides and bend every way. They are lit as one rounded head of
// hair, so that the underside of a fringe does not turn into a black band.
uniform sampler2D albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 centre = vec3(0.0, 1.66, 0.0);

void vertex() {
	NORMAL = normalize(mix(NORMAL, normalize(VERTEX - centre), 0.8));
}

void fragment() {
	vec4 colour = texture(albedo, UV);
	ALBEDO = colour.rgb;
	ALPHA = colour.a;
	ALPHA_SCISSOR_THRESHOLD = 0.32;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(albedo, 0));
	ROUGHNESS = 0.82;
	SPECULAR = 0.12;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	// light carries a little way through hair
	BACKLIGHT = colour.rgb * 0.35;
	EMISSION = colour.rgb * 0.035;
}
