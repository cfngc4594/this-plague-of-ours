shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Only the foreground flights in the outbreak use the cutaway.
uniform vec4 u_encounter = vec4(0.0);
#define STAIR_CUTAWAY
#include "charcoal_common.gdshaderinc"
