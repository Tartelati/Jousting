extends RefCounted
## Crisp Atari ST-inspired 6x8 uppercase bitmap pixel font (5x7 glyphs + 1px gap).
## Builds a cached Godot FontFile at runtime with zero smoothing so HUD digits
## (with a clean 1px slashed zero), wave banners, and floating score popups
## render with authentic hard-edged arcade pixels.

const GLYPH_W := 6
const GLYPH_H := 8
const CELL_PAD := 1

# 6x8 pixel bitmaps (5px glyph + 1px right spacing, 7px tall + 1px bottom gap).
# 1px crisp strokes matching the Atari ST Joust HUD & wave banner typography.
const GLYPHS := {
	" ": ["......", "......", "......", "......", "......", "......", "......", "......"],
	"!": ["..#...", "..#...", "..#...", "..#...", "..#...", "......", "..#...", "......"],
	"?": [".###..", "#...#.", "....#.", "..##..", "..#...", "......", "..#...", "......"],
	"+": ["......", "..#...", "..#...", "#####.", "..#...", "..#...", "......", "......"],
	"-": ["......", "......", "......", "#####.", "......", "......", "......", "......"],
	":": ["......", "..#...", "..#...", "......", "..#...", "..#...", "......", "......"],
	".": ["......", "......", "......", "......", "......", "..#...", "..#...", "......"],
	"0": [".###..", "#...#.", "#..##.", "#.#.#.", "##..#.", "#...#.", ".###..", "......"],
	"1": ["..#...", ".##...", "..#...", "..#...", "..#...", "..#...", ".###..", "......"],
	"2": [".###..", "#...#.", "....#.", "..##..", ".#....", "#.....", "#####.", "......"],
	"3": [".###..", "#...#.", "....#.", "..##..", "....#.", "#...#.", ".###..", "......"],
	"4": ["...#..", "..##..", ".#.#..", "#..#..", "#####.", "...#..", "...#..", "......"],
	"5": ["#####.", "#.....", "####..", "....#.", "....#.", "#...#.", ".###..", "......"],
	"6": [".###..", "#.....", "####..", "#...#.", "#...#.", "#...#.", ".###..", "......"],
	"7": ["#####.", "....#.", "...#..", "..#...", ".#....", ".#....", ".#....", "......"],
	"8": [".###..", "#...#.", "#...#.", ".###..", "#...#.", "#...#.", ".###..", "......"],
	"9": [".###..", "#...#.", "#...#.", ".####.", "....#.", "....#.", ".###..", "......"],
	"A": [".###..", "#...#.", "#...#.", "#####.", "#...#.", "#...#.", "#...#.", "......"],
	"B": ["####..", "#...#.", "#...#.", "####..", "#...#.", "#...#.", "####..", "......"],
	"C": [".###..", "#...#.", "#.....", "#.....", "#.....", "#...#.", ".###..", "......"],
	"D": ["####..", "#...#.", "#...#.", "#...#.", "#...#.", "#...#.", "####..", "......"],
	"E": ["#####.", "#.....", "#.....", "####..", "#.....", "#.....", "#####.", "......"],
	"F": ["#####.", "#.....", "#.....", "####..", "#.....", "#.....", "#.....", "......"],
	"G": [".###..", "#...#.", "#.....", "#..##.", "#...#.", "#...#.", ".###..", "......"],
	"H": ["#...#.", "#...#.", "#...#.", "#####.", "#...#.", "#...#.", "#...#.", "......"],
	"I": [".###..", "..#...", "..#...", "..#...", "..#...", "..#...", ".###..", "......"],
	"J": ["..###.", "...#..", "...#..", "...#..", "#..#..", "#..#..", ".##...", "......"],
	"K": ["#...#.", "#..#..", "#.#...", "##....", "#.#...", "#..#..", "#...#.", "......"],
	"L": ["#.....", "#.....", "#.....", "#.....", "#.....", "#.....", "#####.", "......"],
	"M": ["#...#.", "##.##.", "#.#.#.", "#...#.", "#...#.", "#...#.", "#...#.", "......"],
	"N": ["#...#.", "##..#.", "#.#.#.", "#..##.", "#...#.", "#...#.", "#...#.", "......"],
	"O": [".###..", "#...#.", "#...#.", "#...#.", "#...#.", "#...#.", ".###..", "......"],
	"P": ["####..", "#...#.", "#...#.", "####..", "#.....", "#.....", "#.....", "......"],
	"Q": [".###..", "#...#.", "#...#.", "#...#.", "#.#.#.", "#..#..", ".##.#.", "......"],
	"R": ["####..", "#...#.", "#...#.", "####..", "#.#...", "#..#..", "#...#.", "......"],
	"S": [".####.", "#.....", "#.....", ".###..", "....#.", "....#.", "####..", "......"],
	"T": ["#####.", "..#...", "..#...", "..#...", "..#...", "..#...", "..#...", "......"],
	"U": ["#...#.", "#...#.", "#...#.", "#...#.", "#...#.", "#...#.", ".###..", "......"],
	"V": ["#...#.", "#...#.", "#...#.", "#...#.", "#...#.", ".#.#..", "..#...", "......"],
	"W": ["#...#.", "#...#.", "#...#.", "#.#.#.", "#.#.#.", "##.##.", "#...#.", "......"],
	"X": ["#...#.", "#...#.", ".#.#..", "..#...", ".#.#..", "#...#.", "#...#.", "......"],
	"Y": ["#...#.", "#...#.", ".#.#..", "..#...", "..#...", "..#...", "..#...", "......"],
	"Z": ["#####.", "....#.", "...#..", "..#...", ".#....", "#.....", "#####.", "......"],
}

static var _cache: Dictionary = {}  # scale (int) -> FontFile


static func get_font(scale: int = 2) -> FontFile:
	var s := maxi(1, scale)
	if _cache.has(s):
		return _cache[s]

	var chars: Array = GLYPHS.keys()
	var cell_w := GLYPH_W * s
	var cell_h := GLYPH_H * s
	var stride := cell_w + CELL_PAD
	var atlas_w := stride * chars.size()
	var atlas_h := cell_h

	var img := Image.create(atlas_w, atlas_h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var font := FontFile.new()
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	font.fixed_size = cell_h
	font.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_INTEGER_ONLY

	var size_key := Vector2i(cell_h, 0)
	font.set_cache_ascent(0, cell_h, float(cell_h - s))
	font.set_cache_descent(0, cell_h, float(s))

	for idx in chars.size():
		var ch: String = chars[idx]
		var rows: Array = GLYPHS[ch]
		var ox := idx * stride
		for y in GLYPH_H:
			var row: String = rows[y]
			for x in GLYPH_W:
				if row[x] == "#":
					for dy in s:
						for dx in s:
							img.set_pixel(ox + x * s + dx, y * s + dy, Color.WHITE)

		var codepoint := ch.unicode_at(0)
		font.set_glyph_texture_idx(0, size_key, codepoint, 0)
		font.set_glyph_uv_rect(0, size_key, codepoint, Rect2(ox, 0, cell_w, cell_h))
		font.set_glyph_size(0, size_key, codepoint, Vector2(cell_w, cell_h))
		font.set_glyph_offset(0, size_key, codepoint, Vector2(0, -(cell_h - s)))
		font.set_glyph_advance(0, cell_h, codepoint, Vector2(cell_w, 0))

		# Map lowercase letters to uppercase glyphs so any string renders cleanly.
		if codepoint >= 65 and codepoint <= 90:
			var lower_cp := codepoint + 32
			font.set_glyph_texture_idx(0, size_key, lower_cp, 0)
			font.set_glyph_uv_rect(0, size_key, lower_cp, Rect2(ox, 0, cell_w, cell_h))
			font.set_glyph_size(0, size_key, lower_cp, Vector2(cell_w, cell_h))
			font.set_glyph_offset(0, size_key, lower_cp, Vector2(0, -(cell_h - s)))
			font.set_glyph_advance(0, cell_h, lower_cp, Vector2(cell_w, 0))

	font.set_texture_image(0, size_key, 0, img)
	_cache[s] = font
	return font
