shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.025, 0.095, 0.18);
uniform vec3 horizon_color : source_color = vec3(0.22, 0.46, 0.56);
uniform vec3 lower_sky_color : source_color = vec3(0.035, 0.15, 0.23);
uniform vec3 aurora_green : source_color = vec3(0.20, 0.92, 0.62);
uniform vec3 aurora_cyan : source_color = vec3(0.18, 0.70, 0.91);
uniform float aurora_brightness : hint_range(0.0, 2.0) = 0.76;
uniform float aurora_speed : hint_range(0.0, 1.0) = 0.055;
uniform vec3 sun_direction = vec3(-0.289, 0.788, 0.544);
uniform vec3 sun_color : source_color = vec3(1.0, 0.89, 0.68);
uniform float sun_brightness : hint_range(0.0, 4.0) = 1.35;


float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453123);
}


float smooth_noise3(vec3 p) {
	vec3 cell = floor(p);
	vec3 local = fract(p);
	local = local * local * (3.0 - 2.0 * local);
	float n000 = hash3(cell + vec3(0.0, 0.0, 0.0));
	float n100 = hash3(cell + vec3(1.0, 0.0, 0.0));
	float n010 = hash3(cell + vec3(0.0, 1.0, 0.0));
	float n110 = hash3(cell + vec3(1.0, 1.0, 0.0));
	float n001 = hash3(cell + vec3(0.0, 0.0, 1.0));
	float n101 = hash3(cell + vec3(1.0, 0.0, 1.0));
	float n011 = hash3(cell + vec3(0.0, 1.0, 1.0));
	float n111 = hash3(cell + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, local.x);
	float nx10 = mix(n010, n110, local.x);
	float nx01 = mix(n001, n101, local.x);
	float nx11 = mix(n011, n111, local.x);
	float nxy0 = mix(nx00, nx10, local.y);
	float nxy1 = mix(nx01, nx11, local.y);
	return mix(nxy0, nxy1, local.z);
}


float layered_noise3(vec3 p) {
	float value = 0.0;
	float amplitude = 0.55;
	for (int index = 0; index < 4; index++) {
		value += smooth_noise3(p) * amplitude;
		p = p * 1.93 + vec3(7.4, 3.8, 5.1);
		amplitude *= 0.48;
	}
	return value;
}


vec2 rotate2(vec2 v, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}


void sky() {
	vec3 direction = normalize(EYEDIR);
	float upper = clamp(direction.y, 0.0, 1.0);
	float horizon_glow = pow(1.0 - abs(direction.y), 3.2);
	vec3 sky_color = mix(horizon_color, zenith_color, smoothstep(0.02, 0.86, upper));
	if (direction.y < 0.0) {
		sky_color = mix(horizon_color, lower_sky_color, smoothstep(0.0, 0.72, -direction.y));
	}
	sky_color += vec3(0.035, 0.075, 0.085) * horizon_glow;

	if (direction.y > -0.03) {
		float time = TIME * aurora_speed;
		// Use continuous unit-circle coordinates around the horizon so there is never an atan(-PI/+PI) seam.
		vec2 ring = normalize(direction.xz + vec2(0.00001, 0.0));
		float azimuth = atan(direction.z, direction.x);
		vec2 broad_ring = rotate2(ring, time * 0.45);
		vec2 narrow_ring = rotate2(ring, -time * 0.35);

		float broad_warp = layered_noise3(vec3(broad_ring * 1.35, direction.y * 2.1 - time * 0.31));
		float lower_edge = 0.018 + sin(azimuth * 3.0 + time * 1.3) * 0.035 + broad_warp * 0.042;
		float height_mask = smoothstep(lower_edge, lower_edge + 0.075, direction.y);
		height_mask *= 1.0 - smoothstep(0.64, 0.94, direction.y);
		height_mask *= smoothstep(-0.03, 0.045, direction.y);

		float narrow_warp = layered_noise3(vec3(narrow_ring * 3.1, direction.y * 3.6 + time * 0.24));
		// Integer azimuthal harmonic guarantees exact 2*PI periodicity everywhere.
		float curtain_wave = sin(azimuth * 14.0 + narrow_warp * 5.8 + time * 1.8);
		float curtains = pow(clamp(curtain_wave * 0.5 + 0.5, 0.0, 1.0), 2.8);
		curtains = mix(curtains, narrow_warp, 0.34);
		float shimmer = 0.72 + sin(azimuth * 30.0 - time * 2.6) * 0.10;
		float aurora_amount = (0.10 + curtains * 0.90) * height_mask * shimmer * aurora_brightness;
		vec3 aurora_color = mix(aurora_green, aurora_cyan, clamp(narrow_warp * 0.86, 0.0, 1.0));
		sky_color += aurora_color * aurora_amount;
	}

	vec3 normalized_sun_direction = normalize(sun_direction);
	float sun_alignment = max(dot(direction, normalized_sun_direction), 0.0);
	float sun_visibility = smoothstep(-0.03, 0.09, normalized_sun_direction.y);
	float sun_disk = smoothstep(0.99972, 0.99994, sun_alignment);
	float inner_halo = pow(sun_alignment, 420.0);
	float wide_halo = pow(sun_alignment, 34.0);
	float horizon_haze = pow(max(dot(
		normalize(vec3(direction.x, 0.08, direction.z)),
		normalize(vec3(normalized_sun_direction.x, 0.08, normalized_sun_direction.z))
	), 0.0), 18.0);
	sky_color += sun_color * (
		sun_disk * 1.55
		+ inner_halo * 0.52
		+ wide_halo * 0.075
		+ horizon_haze * horizon_glow * 0.055
	) * sun_brightness * sun_visibility;

	COLOR = sky_color;
}
