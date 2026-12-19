shader_type canvas_item;
// ============================================================
// Bridge burn shader (BurnableBridge).
//
// Two flame fronts crawl inward from the left/right edges of the
// strip (uniform `burn_front`, 0..~0.2 in UV: the left front sits
// at UV.x == burn_front and the right one mirrors it at 1 - burn_front).
//
// Behind each front the wood:
//   1. glows in a thin ember band hugging the flame edge,
//   2. darkens into a charred trail,
//   3. then each 8px "plank" gives way at its own collapse depth
//      (per-plank random + crackle) -> ragged crumbling dissolve.
// The controller script hides the node when the fronts reach the
// centre island, which reads as the whole bridge collapsing.
//
// All the values below are exposed for tuning without touching code.
// ============================================================

uniform float burn_front : hint_range(0.0, 0.5) = 0.0;
// Number of plank columns across the strip (800px / 100 = 8px planks).
uniform float plank_uv : hint_range(8.0, 200.0) = 100.0;
// UV depth behind the front that still glows as an ember band.
uniform float ember_band : hint_range(0.0, 0.1) = 0.012;
// UV depth behind the front where the weakest planks collapse first
// (collapse depth per plank = collapse_min + rnd * collapse_var).
uniform float collapse_min : hint_range(0.0, 0.1) = 0.014;
uniform float collapse_var : hint_range(0.0, 0.2) = 0.055;
uniform vec4 char_color : source_color = vec4(0.06, 0.03, 0.015, 1.0);
uniform vec4 ember_color : source_color = vec4(1.0, 0.48, 0.10, 1.0);
uniform vec4 flame_white : source_color = vec4(1.0, 0.78, 0.35, 1.0);

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float rf = 1.0 - burn_front;

	// Depth behind the nearest front (> 0 once that side is burning).
	float dl = burn_front - UV.x;
	float dr = UV.x - rf;
	float d = max(dl, dr);

	vec3 rgb = tex.rgb;
	float alpha = tex.a;

	if (d > 0.0) {
		float col = floor(UV.x * plank_uv);
		float grain_y = floor(UV.y * 3.0);
		float rnd = hash12(vec2(col, grain_y));               // stable per plank
		float flick = hash12(vec2(col, floor(TIME * 18.0)));  // crackle per plank

		// 1) Ember band hugging the flame edge.
		float band = smoothstep(ember_band, 0.0, d);
		rgb = mix(rgb, ember_color.rgb, band * (0.45 + 0.55 * flick));

		// 2) Charred trail behind the band.
		float trail = smoothstep(ember_band * 0.5, ember_band * 7.0, d);
		rgb = mix(rgb, char_color.rgb, trail * 0.9);

		// Hot crackle right at the very edge of the front.
		if (d < ember_band) {
			rgb += flame_white.rgb * flick * (1.0 - trail) * 0.55;
		}

		// 3) Each plank collapses at its own depth (ragged edge).
		float collapse = collapse_min + rnd * collapse_var + flick * 0.006;
		float gone = smoothstep(collapse - 0.004, collapse + 0.008, d);
		alpha *= 1.0 - gone;
	}

	COLOR = vec4(rgb, alpha);
}
