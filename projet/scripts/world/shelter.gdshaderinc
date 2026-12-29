// Lieux couverts au niveau de la rue : la pluie n'y mouille rien, et rien ne s'y reflète comme sur un sol mouillé.
const vec4 SHELTERS[2] = {
	vec4(-96.2, 25.6, -63.8, 46.2),       // l'atelier de Marcel : x mini, z mini, x maxi, z maxi
	vec4(631.0, 297.0, 663.0, 322.0)      // le hall de la concession (city_showroom.gd, ROOM)
};

float sheltered(vec2 at) {
	float inside = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 in_ = step(SHELTERS[i].xy, at) * step(at, SHELTERS[i].zw);
		inside = max(inside, in_.x * in_.y);
	}
	return inside;
}
