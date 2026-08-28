shader_type canvas_item;

// --- Lava wave shader ---
// Travelling sine waves fake surface motion on a flat-color lava sprite:
// the UV wobbles slightly (edges/bands ripple) and rolling brightness
// bands sweep across like slow lava currents. All values are tweakable
// from the inspector.

uniform float wave_speed : hint_range(0.0, 5.0) = 1.2;
uniform float wave_frequency : hint_range(1.0, 12.0) = 4.0;
uniform float wave_strength : hint_range(0.0, 0.05) = 0.015;
uniform float band_speed : hint_range(0.0, 5.0) = 1.8;
uniform float band_frequency : hint_range(1.0, 12.0) = 6.0;
uniform float band_intensity : hint_range(0.0, 1.0) = 0.45;
uniform vec4 highlight_color : source_color = vec4(1.0, 0.62, 0.18, 1.0);
uniform vec4 glow_color : source_color = vec4(0.85, 0.2, 0.05, 1.0);

void fragment() {
    // Primary travelling wave: scrolls left-to-right across the surface.
    float w1 = sin(UV.x * wave_frequency * TAU + TIME * wave_speed);
    // Secondary slower wave with a vertical component so the motion isn't uniform.
    float w2 = sin(UV.x * band_frequency * TAU * 0.6 - TIME * band_speed * 0.7 + UV.y * 3.0);

    // Ripple the sampling vertically: texture features near the edge undulate.
    vec2 uv = vec2(UV.x, UV.y + w1 * wave_strength);
    vec4 color = texture(TEXTURE, uv);

    // Rolling brightness bands: crests flare orange, troughs sink into deep red.
    float bands = 0.5 + 0.5 * sin(UV.x * band_frequency * TAU + TIME * band_speed);
    float bands2 = 0.5 + 0.5 * sin(UV.x * band_frequency * TAU * 0.7 - TIME * band_speed * 0.9 + UV.y * 2.0);
    float glow = max(bands, bands2 * 0.7) * band_intensity;

    color.rgb = mix(color.rgb, color.rgb + highlight_color.rgb, glow);
    color.rgb = mix(color.rgb, color.rgb * glow_color.rgb, (1.0 - bands) * band_intensity * 0.4);

    COLOR = vec4(color.rgb, color.a);
}
