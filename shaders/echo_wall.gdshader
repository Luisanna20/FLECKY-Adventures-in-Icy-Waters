shader_type spatial;

uniform sampler2D bedrock : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D frost : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 wall_pos;
varying vec3 wall_normal;

void vertex() {
	wall_pos = VERTEX;
	wall_normal = NORMAL;
}

vec3 triplanar(sampler2D image, vec3 p, vec3 weights) {
	return texture(image,p.zy).rgb*weights.x + texture(image,p.xz).rgb*weights.y + texture(image,p.xy).rgb*weights.z;
}

void fragment() {
	vec3 weights = pow(abs(normalize(wall_normal)),vec3(4.0));
	weights /= max(dot(weights,vec3(1.0)),0.001);
	vec3 rock = triplanar(bedrock,wall_pos*0.23,weights);
	vec3 snow = triplanar(frost,wall_pos*0.16,weights);
	float grain = dot(rock,vec3(0.3,0.5,0.2));
	float shelf = -5.4 + 1.5*sin(wall_pos.x*0.40 + wall_pos.z*0.22) + 1.1*sin(wall_pos.z*0.59-wall_pos.x*0.27);
	float ice = smoothstep(shelf-2.2,shelf+2.1,wall_pos.y + 3.6*grain);
	vec3 blue = mix(vec3(0.20,0.48,0.58),vec3(0.48,0.70,0.76),snow.r);
	float cap = smoothstep(1.0,6.5,wall_pos.y)*smoothstep(0.15,0.8,wall_normal.y);
	ALBEDO = mix(mix(rock*vec3(0.57,0.73,0.75),blue*(0.77+grain*0.55),ice),snow*0.91,cap);
	ROUGHNESS = mix(0.92,0.68,ice*(1.0-cap));
}
