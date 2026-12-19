shader_type canvas_item;
// ============================================================
// Retro pixel-art bridge burn shader (BurnableBridge).
//
// Two flame fronts crawl inward from the left/right edges of the
// 800x10 strip (uniform `burn_front`). Behind each front the wood:
//   1. snaps to a chunky pixel grid and 8 FPS crackle cadence,
//   2. chars into dark burnt umber at the leading edge,
//   3. flares in a hard-edged arcade yellow/orange/crimson ember
//      band matching the lava palette,
//   4. erodes bottom-up per plank with a hard alpha cutout
//      (no soft semi-transparent fades).
// ============================================================

uniform float burn_front : hint_range(0.0, 0.5) = 0.0;
// Pixel-art block size in texture pixels (2.0 = chunky 2x2 pixel cells).
uniform float pixel_size : hint_range(1.0, 8.0) = 2.0;
// Number of plank columns across the 800px strip (800 / 100 = 8px planks).
uniform float plank_uv : hint_range(8.0, 200.0) = 100.0;
// Depth behind the front for the tight charred lip and glowing ember rim.
uniform float char_band : hint_range(0.0, 0.06) = 0.005;
uniform float ember_band : hint_range(0.0, 0.06) = 0.008;
// Tight per-plank collapse depth so the bridge retracts right behind each flame.
uniform float collapse_min : hint_range(0.0, 0.1) = 0.004;
uniform float collapse_var : hint_range(0.0, 0.2) = 0.012;
// Retro arcade palette matched to lava.png & lava_wave.gdshader.
uniform vec4 char_color : source_color = vec4(0.14, 0.06, 0.03, 1.0);
uniform vec4 crimson_color : source_color = vec4(0.85, 0.11, 0.03, 1.0);
uniform vec4 ember_color : source_color = vec4(1.0, 0.45, 0.08, 1.0);
uniform vec4 hot_yellow : source_color = vec4(1.0, 0.94, 0.25, 1.0);

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a < 0.5) {
		discard;
	}

	// Quantize UV to chunky pixel blocks so every burn edge is hard-pixelated.
	vec2 grid = max(TEXTURE_PIXEL_SIZE * pixel_size, vec2(0.0001));
	vec2 q_uv = floor(UV / grid) * grid;

	float rf = 1.0 - burn_front;
	float dl = burn_front - q_uv.x;
	float dr = q_uv.x - rf;
	float d = max(dl, dr);

	vec3 rgb = tex.rgb;
	float alpha = 1.0;

	// Step time to 8 FPS so crackle matches the game's pixel animation cadence.
	float step_time = floor(TIME * 8.0);
	float col = floor(q_uv.x * plank_uv);
	float cell_y = floor(q_uv.y / grid.y);
	float plank_rnd = hash12(vec2(col, 3.7));
	float cell_rnd = hash12(vec2(q_uv.x * 400.0, cell_y));
	float flick = hash12(vec2(col + cell_y * 7.0, step_time));

	// Bottom pixels (closer to the lava pit) burn slightly ahead of top pixels.
	float heat_bias = q_uv.y * 0.008 + (cell_rnd - 0.5) * 0.006;
	float eff_d = d + heat_bias;

	// Leading scorch lip just ahead of the active burn front.
	if (eff_d > -char_band && eff_d <= 0.0) {
		if (eff_d > -char_band * (0.45 + 0.55 * cell_rnd)) {
			rgb = char_color.rgb;
		}
	} else if (eff_d > 0.0) {
		float collapse = collapse_min + plank_rnd * collapse_var + (flick - 0.5) * 0.004;

		if (eff_d >= collapse) {
			// Hard pixel cutout: no semi-transparent fade.
			alpha = 0.0;
		} else {
			// Hard-stepped arcade fire bands from leading edge to crumbling edge.
			float edge_dist = collapse - eff_d;
			if (edge_dist < ember_band * 0.45) {
				rgb = (flick > 0.45) ? hot_yellow.rgb : ember_color.rgb;
			} else if (edge_dist < ember_band) {
				rgb = (flick > 0.65) ? ember_color.rgb : crimson_color.rgb;
			} else {
				rgb = (cell_rnd > 0.72 && flick > 0.5) ? crimson_color.rgb : char_color.rgb;
			}
		}
	}

	COLOR = vec4(rgb, alpha);
}
