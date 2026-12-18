shader_type canvas_item;
render_mode unshaded;

// Атласын тухайн хэсгийг 80 × 80 орчим пикселээр зурна.
uniform vec4 cell;
uniform vec4 aura : source_color;
uniform float age;
uniform float flash;
uniform float dissolve;
varying float strength;

void vertex() {
	strength = COLOR.a;
}

float grain(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Зэргэлдээ амьтны өнгө хилээр нэвтрэхээс хамгаална.
float sample_alpha(sampler2D atlas, vec2 p, vec2 pixel) {
	vec2 uv = (cell.xy + clamp(p, vec2(1.0), cell.zw - 1.0)) * pixel;
	return texture(atlas, uv).a;
}

void fragment() {
	vec2 grid = floor((UV / TEXTURE_PIXEL_SIZE - cell.xy) / 4.0);
	vec2 p = grid * 4.0 + 2.0;
	vec2 local = p / cell.zw;
	vec2 texel = TEXTURE_PIXEL_SIZE;
	vec4 spirit = texture(TEXTURE, (cell.xy + clamp(p, vec2(1.0), cell.zw - 1.0)) * texel);
	float rim = 0.0;
	float glow = 0.0;
	for (int i = 0; i < 4; i++) {
		vec2 dir = vec2(cos(float(i) * 1.570796), sin(float(i) * 1.570796));
		rim = max(rim, sample_alpha(TEXTURE, p + dir * 4.0, texel));
		glow += sample_alpha(TEXTURE, p + dir * 9.0, texel);
	}
	float body = smoothstep(0.18, 0.88, spirit.a);
	float noise = grain(grid);
	float wave = 0.5 + 0.5 * sin(local.y * 9.0 + age * 7.0 + noise * 0.4);
	vec3 light = mix(aura.rgb, vec3(1.0), 0.25 + flash * 0.35);
	float luma = dot(spirit.rgb, vec3(0.299, 0.587, 0.114));
	vec3 fur = mix(spirit.rgb, vec3(luma), 0.23) + aura.rgb * (0.09 + wave * 0.09);
	fur = mix(fur, light, flash * 0.27);
	float opacity = mix(rim * 0.36 + glow * 0.065, 0.55 + 0.23 * luma + 0.12 * flash, body);
	// Доороосоо эхлэн жижиг хэсгүүд болж сарнина.
	float life = (1.0 - local.y) * 0.62 + noise * 0.38;
	float fade = smoothstep(0.0, 0.12, life - dissolve);
	COLOR = vec4(mix(light, fur, body * fade), opacity * fade * strength);
}
