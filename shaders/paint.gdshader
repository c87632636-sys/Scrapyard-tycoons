shader_type spatial;
render_mode cull_back;

// Sun-beaten vehicle paint: faded colour, rust breaking through, scratches, and road dust low down.
uniform vec3 paint : source_color = vec3(0.1, 0.55, 0.85);
uniform sampler2D rust_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rust_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wear = 0.5;
uniform float metallic = 0.25;

varying vec3 local;
varying vec3 local_normal;
varying float height;

void vertex() {
	local = VERTEX;
	local_normal = NORMAL;
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - MODEL_MATRIX[3].y;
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

void fragment() {
	vec3 w = pow(abs(local_normal), vec3(4.0));
	w /= w.x + w.y + w.z + 0.0001;
	vec3 p = local * 0.75;
	vec3 rust = texture(rust_tex, p.zy).rgb * w.x + texture(rust_tex, p.xz).rgb * w.y + texture(rust_tex, p.xy).rgb * w.z;
	float grain = dot(rust, vec3(0.299, 0.587, 0.114));

	float patches = noise(local * 2.3) * 0.62 + noise(local * 7.0) * 0.26 + noise(local * 23.0) * 0.12;
	float chip = smoothstep(0.71 - wear * 0.16, 0.76 - wear * 0.16, patches);
	float halo = smoothstep(0.65 - wear * 0.16, 0.75 - wear * 0.16, patches);
	float streak = noise(vec3(local.x * 16.0, local.y * 1.6, local.z * 16.0));
	float scratch = step(0.86, noise(vec3(local.x * 5.0, local.y * 70.0, local.z * 5.0))) * wear;

	vec3 colour = paint * (0.82 + 0.36 * noise(local * 1.3)) * (0.8 + 0.7 * grain);
	colour = mix(colour, colour * vec3(0.55, 0.38, 0.28), halo * 0.8);
	colour = mix(colour, colour * 0.6, smoothstep(0.55, 0.95, streak) * 0.45);
	colour = mix(colour, vec3(0.45, 0.42, 0.38), scratch * 0.5);
	colour = mix(colour, rust * vec3(0.75, 0.55, 0.45), chip);

	float dust = (1.0 - smoothstep(0.35, 1.35, height + noise(local * 4.0) * 0.35)) * 0.7;
	dust += max(local_normal.y, 0.0) * 0.18 * noise(local * 5.0);
	colour = mix(colour, vec3(0.34, 0.19, 0.095), dust);

	ALBEDO = colour * 0.8;
	METALLIC = mix(metallic, 0.1, max(chip, dust));
	ROUGHNESS = clamp(0.38 + 0.5 * max(chip, dust) + 0.15 * grain, 0.0, 1.0);
	NORMAL_MAP = texture(rust_normal, abs(local_normal.y) > 0.6 ? p.xz : (abs(local_normal.x) > 0.6 ? p.zy : p.xy)).rgb;
	NORMAL_MAP_DEPTH = 0.15 + 0.6 * chip;
}
