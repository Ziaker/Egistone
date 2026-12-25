// One mesh holds every piece of the broken frieze and every crumb: CUSTOM0 = the middle of the piece, its number, and 1 where the ink line is always drawn.
uniform vec4 shift[128];      // how far the piece is from its place; w = how loose it is, 0 to 1
uniform vec4 spin[128];       // its turn, as a quaternion

vec3 turned(vec3 v, vec4 q) {
	return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}
