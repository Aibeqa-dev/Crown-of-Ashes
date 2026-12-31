shader_type spatial;
render_mode blend_mix, unshaded, fog_disabled, depth_draw_never, cull_disabled, shadows_disabled;

// For the portrait and the icons, which have no background.
#define CLEAR
#include "res://art/nature/flame.gdshaderinc"
