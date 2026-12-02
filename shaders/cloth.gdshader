shader_type spatial;
render_mode cull_disabled;

// One shader for every piece of clothing. Colours arrive in linear space, already scaled by the texture gain.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D mask_tex : filter_linear_mipmap, hint_default_black;
uniform float use_texture = 1.0;
uniform float normal_depth = 0.8;
uniform vec3 colour = vec3(0.2);
uniform vec3 colour2 = vec3(0.1);
uniform vec3 trim : source_color = vec3(0.35, 0.33, 0.3);
// 0 plain, 1 racing panels, 2 chest stripes, 3 camouflage, 4 side stripes, 5 bandana, 6 knit, 7 webbing
uniform int pattern = 0;
uniform float zipper = 0.0;
uniform float open_v = 0.0;   // depth of a V opening below the collar
uniform float rough = 0.85;
// landmarks taken from the skeleton of the person wearing it
uniform float neck_y = 1.45;
uniform float waist_y = 0.95;
uniform vec2 shoulder = vec2(0.17, 1.38);
uniform vec2 elbow = vec2(0.33, 1.19);
uniform vec4 leg = vec4(0.09, 0.92, 0.15, 0.08); // hip x, hip y, ankle x, ankle y
uniform float eye_y = 1.62;
uniform float eye_z = 0.12;
// hides everything below this height (relative to the eyes), tilted front to back: hats
uniform float cut_front = -10.0;
uniform float cut_back = -10.0;

varying vec3 rest;

void vertex() {
	rest = CUSTOM0.xyz;
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float band(float v, float from, float to) {
	float w = max(fwidth(v), 0.0005);
	return smoothstep(from - w, from + w, v) * (1.0 - smoothstep(to - w, to + w, v));
}

void fragment() {
	if (cut_front > -9.0) {
		float line = mix(cut_front, cut_back, smoothstep(0.02, 0.17, eye_z - rest.z));
		if (rest.y - eye_y < line) {
			discard;
		}
	}
	float v_edge = 1.0;
	if (open_v > 0.0 && rest.z > 0.02) {
		v_edge = abs(rest.x) - (rest.y - (neck_y - 0.045 - open_v)) * 0.46;
		if (v_edge < 0.0) {
			discard;
		}
	}
	vec3 tex = texture(albedo_tex, UV).rgb;
	float shade = mix(0.5, tex.r, use_texture);
	float mask = smoothstep(0.35, 0.65, texture(mask_tex, UV).r);
	vec3 main_colour = colour;
	vec3 accent = trim * 0.5;
	float x = abs(rest.x);

	if (pattern == 1) {
		// front panel, climbing from the hem to just under the collar bones
		float top = neck_y - 0.145 + 0.35 * max(x - 0.07, 0.0);
		float half_width = mix(0.105, 0.148, smoothstep(waist_y + 0.1, neck_y - 0.2, rest.y));
		float panel = band(rest.y, waist_y + 0.055, top) * (1.0 - band(x, half_width, 9.0)) * step(-0.01, rest.z);
		// bands round the upper arms
		vec2 arm = elbow - shoulder;
		vec2 from = vec2(x, rest.y) - shoulder;
		float along = dot(from, arm) / dot(arm, arm);
		float outside = step(shoulder.x - 0.005, x);
		float sleeve = band(along, 0.22, 0.78) * outside;
		float line = band(along, 0.66, 0.705) * outside;
		main_colour = mix(main_colour, accent, max(panel, sleeve * (1.0 - line)));
	} else if (pattern == 2) {
		float s = band(rest.y, neck_y - 0.25, neck_y - 0.19) + band(rest.y, neck_y - 0.285, neck_y - 0.265);
		main_colour = mix(main_colour, accent, clamp(s, 0.0, 1.0));
	} else if (pattern == 3) {
		float a = noise(rest * 11.0) + 0.5 * noise(rest * 24.0);
		float b = noise(rest * 9.0 + vec3(7.0)) + 0.5 * noise(rest * 21.0);
		main_colour = mix(main_colour, accent * 0.7, step(0.82, a));
		main_colour = mix(main_colour, colour * 0.35, step(0.88, b));
	} else if (pattern == 4) {
		float t = clamp((leg.y - rest.y) / (leg.y - leg.w), 0.0, 1.0);
		float centre = mix(leg.x, leg.z, t);
		float angle = atan(rest.z, max(x - centre, -0.2));
		float s = band(angle, -0.52, -0.34) + band(angle, -0.2, -0.02);
		s *= step(centre, x) * step(rest.y, waist_y + 0.02);
		main_colour = mix(main_colour, accent, clamp(s, 0.0, 1.0));
	} else if (pattern == 5) {
		// a printed bandana: offset rows of drops, fine dots between them and a bordered edge
		vec2 p = vec2(rest.x + 0.3 * abs(rest.z - eye_z), rest.y - eye_y) * 48.0;
		p.x += 0.5 * mod(floor(p.y), 2.0);
		vec2 q = fract(p) - 0.5;
		q.x *= 1.0 + q.y * 0.9;
		float drop = band(length(q), 0.13, 0.25);
		vec2 f = fract(p * 3.0) - 0.5;
		float speck = (1.0 - smoothstep(0.1, 0.22, length(f))) * (1.0 - band(length(q), 0.0, 0.34));
		float edge = band(UV.y, 0.86, 0.885) + band(UV.y, 0.91, 0.918) + band(UV.y, 0.055, 0.075);
		float print_ = clamp(drop * 0.8 + speck * 0.45 + edge, 0.0, 1.0);
		main_colour = mix(main_colour, main_colour * 1.6 + vec3(0.07), print_ * 0.75);
	} else if (pattern == 7) {
		// webbing: a row of stitches along each edge
		float stitch = band(UV.x, 0.525, 0.54) + band(UV.x, 0.71, 0.725);
		main_colour = mix(main_colour, main_colour * 2.0 + vec3(0.03), stitch * step(0.4, fract(UV.y * 9.0)));
		main_colour *= 0.8 + 0.35 * abs(fract(UV.y * 22.0 + abs(UV.x - 0.625) * 9.0) - 0.5) * 2.0;
	} else if (pattern == 6) {
		float turn = atan(rest.x, rest.z - eye_z + 0.09);
		main_colour *= 0.82 + 0.3 * smoothstep(0.2, 0.8, abs(fract(turn * 9.0) - 0.5) * 2.0);
	}

	vec3 result = mix(shade * main_colour, shade * colour2, mask);

	// woven fibres, fading out with distance so nothing shimmers
	float footprint = length(fwidth(rest)) * 420.0;
	float weave = mix(noise(rest * 420.0), 0.5, clamp(footprint - 0.4, 0.0, 1.0));
	result *= 0.86 + 0.28 * weave;
	result *= 0.93 + 0.14 * noise(rest * 14.0);
	// road dust gathers low down
	result = mix(result, vec3(0.22, 0.12, 0.06), 0.22 * (1.0 - smoothstep(0.02, 0.7, rest.y)) * noise(rest * 9.0));

	float metal = 0.0;
	float gloss = rough;
	if (zipper > 0.0 && rest.z > 0.0) {
		float run = band(rest.y, waist_y + 0.005, neck_y - 0.055 - open_v);
		float tape = band(x, 0.0, 0.0105) * run;
		float teeth = band(x, 0.0, 0.0042) * run;
		result = mix(result, vec3(0.012), tape);
		float tooth = mix(step(0.45, fract(rest.y * 190.0)), 0.55, clamp(fwidth(rest.y * 190.0) * 1.5 - 0.3, 0.0, 1.0));
		result = mix(result, vec3(0.55, 0.52, 0.45) * (0.45 + 0.7 * tooth), teeth);
		metal = teeth * 0.85;
		gloss = mix(gloss, 0.35, teeth);
	}

	result = mix(result, shade * colour2 * 0.55, (1.0 - smoothstep(0.006, 0.0085, v_edge)) * step(0.001, open_v));
	ALBEDO = result;
	METALLIC = metal;
	ROUGHNESS = gloss;
	SPECULAR = 0.25;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
		ALBEDO *= 0.3;
	}
}
