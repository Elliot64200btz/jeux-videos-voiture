// Solveur de gaz chauds en trois dimensions, pour les planches de flammes et de fumée du jeu (voir feu.py).
// Grille décalée (vitesses sur les faces), advection de MacCormack, tourbillons entretenus, combustion simple.
// La pression est résolue par feu.py. Compilation : gcc -O3 -march=native -fopenmp -ffast-math -shared -fPIC
#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <xmmintrin.h>

static int NX, NY, NZ, SOL;

// Les nombres minuscules laissés par la fumée qui s'éteint ralentiraient tout : ils valent zéro.
void taille(int nx, int ny, int nz, int sol) {
	NX = nx; NY = ny; NZ = nz; SOL = sol;
	#pragma omp parallel
	_mm_setcsr(_mm_getcsr() | 0x8040);
}

static inline float lit(const float *a, int nx, int ny, int nz, float x, float y, float z) {
	x = x < 0.f ? 0.f : (x > nx - 1.001f ? nx - 1.001f : x);
	y = y < 0.f ? 0.f : (y > ny - 1.001f ? ny - 1.001f : y);
	z = z < 0.f ? 0.f : (z > nz - 1.001f ? nz - 1.001f : z);
	int i = (int)x, j = (int)y, k = (int)z;
	float fx = x - i, fy = y - j, fz = z - k;
	const float *p = a + ((size_t)k * ny + j) * nx + i;
	const float *q = p + (size_t)nx * ny;
	float a0 = (p[0] * (1 - fx) + p[1] * fx) * (1 - fy) + (p[nx] * (1 - fx) + p[nx + 1] * fx) * fy;
	float a1 = (q[0] * (1 - fx) + q[1] * fx) * (1 - fy) + (q[nx] * (1 - fx) + q[nx + 1] * fx) * fy;
	return a0 * (1 - fz) + a1 * fz;
}

static inline void bornes(const float *a, int nx, int ny, int nz, float x, float y, float z, float *lo, float *hi) {
	x = x < 0.f ? 0.f : (x > nx - 1.001f ? nx - 1.001f : x);
	y = y < 0.f ? 0.f : (y > ny - 1.001f ? ny - 1.001f : y);
	z = z < 0.f ? 0.f : (z > nz - 1.001f ? nz - 1.001f : z);
	const float *p = a + ((size_t)(int)z * ny + (int)y) * nx + (int)x;
	const float *q = p + (size_t)nx * ny;
	float v[8] = {p[0], p[1], p[nx], p[nx + 1], q[0], q[1], q[nx], q[nx + 1]};
	*lo = *hi = v[0];
	for (int i = 1; i < 8; i++) { if (v[i] < *lo) *lo = v[i]; if (v[i] > *hi) *hi = v[i]; }
}

// Vitesse (en cases par pas de temps) au point x, y, z compté depuis le coin de la grille.
static inline void vitesse(const float *u, const float *v, const float *w, float x, float y, float z, float *o) {
	o[0] = lit(u, NX + 1, NY, NZ, x, y - .5f, z - .5f);
	o[1] = lit(v, NX, NY + 1, NZ, x - .5f, y, z - .5f);
	o[2] = lit(w, NX, NY, NZ + 1, x - .5f, y - .5f, z);
}

// Transporte « n » champs qui partagent les mêmes points (ox, oy, oz : place du point dans sa case).
void transporte(const float *u, const float *v, const float *w, float **src, float **dst, int n,
		int nx, int ny, int nz, float ox, float oy, float oz, float dt, float precis) {
	size_t total = (size_t)nx * ny * nz;
	float *back = malloc(total * 3 * sizeof(float));
	#pragma omp parallel for schedule(static)
	for (int k = 0; k < nz; k++) for (int j = 0; j < ny; j++) for (int i = 0; i < nx; i++) {
		float x = i + ox, y = j + oy, z = k + oz, a[3], b[3];
		vitesse(u, v, w, x, y, z, a);
		vitesse(u, v, w, x - .5f * dt * a[0], y - .5f * dt * a[1], z - .5f * dt * a[2], b);
		size_t c = ((size_t)k * ny + j) * nx + i;
		back[c * 3] = dt * b[0]; back[c * 3 + 1] = dt * b[1]; back[c * 3 + 2] = dt * b[2];
		for (int f = 0; f < n; f++)
			dst[f][c] = lit(src[f], nx, ny, nz, i - back[c * 3], j - back[c * 3 + 1], k - back[c * 3 + 2]);
	}
	if (precis > 0.f) {
		float *fix = malloc(total * sizeof(float));
		for (int f = 0; f < n; f++) {
			#pragma omp parallel for schedule(static)
			for (int k = 0; k < nz; k++) for (int j = 0; j < ny; j++) for (int i = 0; i < nx; i++) {
				size_t c = ((size_t)k * ny + j) * nx + i;
				float again = lit(dst[f], nx, ny, nz, i + back[c * 3], j + back[c * 3 + 1], k + back[c * 3 + 2]);
				float better = dst[f][c] + precis * .5f * (src[f][c] - again), lo, hi;
				bornes(src[f], nx, ny, nz, i - back[c * 3], j - back[c * 3 + 1], k - back[c * 3 + 2], &lo, &hi);
				fix[c] = better < lo ? lo : (better > hi ? hi : better);
			}
			memcpy(dst[f], fix, total * sizeof(float));
		}
		free(fix);
	}
	free(back);
}

#define C(i, j, k) (((size_t)(k) * NY + (j)) * NX + (i))
#define U(i, j, k) (((size_t)(k) * NY + (j)) * (NX + 1) + (i))
#define V(i, j, k) (((size_t)(k) * (NY + 1) + (j)) * NX + (i))

// Tourbillons entretenus et poussée des gaz chauds. dx en mètres, dt en secondes ; vitesses en m/s.
void forces(float *u, float *v, float *w, const float *heat, const float *soot, float dx, float dt, float lift, float heavy, float curl, float curl_hot) {
	size_t total = (size_t)NX * NY * NZ;
	float *cu = malloc(total * 3 * sizeof(float)), *om = calloc(total * 3, sizeof(float)), *mag = calloc(total, sizeof(float));
	float *fx = calloc(total * 3, sizeof(float));
	#pragma omp parallel for
	for (int k = 0; k < NZ; k++) for (int j = 0; j < NY; j++) for (int i = 0; i < NX; i++) {
		size_t c = C(i, j, k);
		cu[c * 3] = .5f * (u[U(i, j, k)] + u[U(i + 1, j, k)]);
		cu[c * 3 + 1] = .5f * (v[V(i, j, k)] + v[V(i, j + 1, k)]);
		cu[c * 3 + 2] = .5f * (w[C(i, j, k)] + w[C(i, j, k) + (size_t)NX * NY]);
	}
	const size_t sy = NX, sz = (size_t)NX * NY;
	#pragma omp parallel for
	for (int k = 1; k < NZ - 1; k++) for (int j = 1; j < NY - 1; j++) for (int i = 1; i < NX - 1; i++) {
		size_t c = C(i, j, k);
		float h = .5f / dx;
		float ox = (cu[(c + sy) * 3 + 2] - cu[(c - sy) * 3 + 2] - cu[(c + sz) * 3 + 1] + cu[(c - sz) * 3 + 1]) * h;
		float oy = (cu[(c + sz) * 3] - cu[(c - sz) * 3] - cu[(c + 1) * 3 + 2] + cu[(c - 1) * 3 + 2]) * h;
		float oz = (cu[(c + 1) * 3 + 1] - cu[(c - 1) * 3 + 1] - cu[(c + sy) * 3] + cu[(c - sy) * 3]) * h;
		om[c * 3] = ox; om[c * 3 + 1] = oy; om[c * 3 + 2] = oz;
		mag[c] = sqrtf(ox * ox + oy * oy + oz * oz);
	}
	#pragma omp parallel for
	for (int k = 1; k < NZ - 1; k++) for (int j = 1; j < NY - 1; j++) for (int i = 1; i < NX - 1; i++) {
		size_t c = C(i, j, k);
		float gx = mag[c + 1] - mag[c - 1], gy = mag[c + sy] - mag[c - sy], gz = mag[c + sz] - mag[c - sz];
		float l = 1.f / (sqrtf(gx * gx + gy * gy + gz * gz) + 1e-4f);
		gx *= l; gy *= l; gz *= l;
		float e = (curl + curl_hot * (heat[c] > 1.f ? 1.f : heat[c])) * dx;
		fx[c * 3] = e * (gy * om[c * 3 + 2] - gz * om[c * 3 + 1]);
		fx[c * 3 + 1] = e * (gz * om[c * 3] - gx * om[c * 3 + 2]);
		fx[c * 3 + 2] = e * (gx * om[c * 3 + 1] - gy * om[c * 3]);
	}
	#pragma omp parallel for
	for (int k = 0; k < NZ; k++) for (int j = 0; j < NY; j++) for (int i = 0; i < NX; i++) {
		size_t c = C(i, j, k);
		fx[c * 3 + 2] += lift * heat[c] - heavy * soot[c];
	}
	#pragma omp parallel for
	for (int k = 0; k < NZ; k++) for (int j = 0; j < NY; j++) for (int i = 1; i < NX; i++)
		u[U(i, j, k)] += .5f * dt * (fx[C(i, j, k) * 3] + fx[C(i - 1, j, k) * 3]);
	#pragma omp parallel for
	for (int k = 0; k < NZ; k++) for (int j = 1; j < NY; j++) for (int i = 0; i < NX; i++)
		v[V(i, j, k)] += .5f * dt * (fx[C(i, j, k) * 3 + 1] + fx[C(i, j - 1, k) * 3 + 1]);
	#pragma omp parallel for
	for (int k = 1; k < NZ; k++) for (int j = 0; j < NY; j++) for (int i = 0; i < NX; i++)
		w[C(i, j, k)] += .5f * dt * (fx[C(i, j, k) * 3 + 2] + fx[C(i, j, k - 1) * 3 + 2]);
	free(cu); free(om); free(mag); free(fx);
}

// Combustion : le gaz brûle à vitesse constante, chauffe, puis laisse de la suie ; l'air chaud refroidit en rayonnant.
void brule(float *fuel, float *react, float *heat, float *soot, float dt, float rate, float yield, float cool, float fade) {
	size_t total = (size_t)NX * NY * NZ;
	#pragma omp parallel for
	for (size_t c = 0; c < total; c++) {
		float f0 = fuel[c], f1 = f0 - rate * dt;
		if (f1 < 0.f) f1 = 0.f;
		react[c] = f0 > 1e-5f ? react[c] * f1 / f0 : 0.f;
		fuel[c] = f1;
		float flame = sqrtf(react[c]);
		if (f0 > 1e-5f) {
			soot[c] += (f0 - f1) * yield * (1.5f - (f0 < 1.f ? f0 : 1.f));
			float hot = .55f + .45f * flame;
			hot *= f0 < .15f ? f0 / .15f : 1.f;
			if (hot > heat[c]) heat[c] = hot;
		}
		float t = heat[c];
		heat[c] = t / (1.f + cool * dt * (.15f + t * t * t));
		soot[c] *= 1.f - fade * dt;
	}
}

// Divergence (gain : dilatation du gaz qui brûle) et correction par la pression.
void divergence(const float *u, const float *v, const float *w, const float *react, float *div, float swell) {
	const size_t sz = (size_t)NX * NY;
	#pragma omp parallel for
	for (int k = 0; k < NZ; k++) for (int j = 0; j < NY; j++) for (int i = 0; i < NX; i++) {
		size_t c = C(i, j, k);
		div[c] = u[U(i + 1, j, k)] - u[U(i, j, k)] + v[V(i, j + 1, k)] - v[V(i, j, k)] + w[c + sz] - w[c] - swell * react[c];
	}
}

void corrige(float *u, float *v, float *w, const float *p) {
	const size_t sz = (size_t)NX * NY;
	#pragma omp parallel for
	for (int k = 0; k < NZ; k++) for (int j = 0; j < NY; j++) for (int i = 0; i <= NX; i++) {
		float a = i > 0 ? p[C(i - 1, j, k)] : -p[C(0, j, k)];
		float b = i < NX ? p[C(i, j, k)] : -p[C(NX - 1, j, k)];
		u[U(i, j, k)] -= b - a;
	}
	#pragma omp parallel for
	for (int k = 0; k < NZ; k++) for (int j = 0; j <= NY; j++) for (int i = 0; i < NX; i++) {
		float a = j > 0 ? p[C(i, j - 1, k)] : -p[C(i, 0, k)];
		float b = j < NY ? p[C(i, j, k)] : -p[C(i, NY - 1, k)];
		v[V(i, j, k)] -= b - a;
	}
	#pragma omp parallel for
	for (int k = 1; k <= NZ; k++) for (int j = 0; j < NY; j++) for (int i = 0; i < NX; i++) {
		size_t c = C(i, j, k);
		float a = p[c - sz], b = k < NZ ? p[c] : -p[c - sz];
		w[c] -= b - a;
	}
	if (SOL)
		memset(w, 0, sz * sizeof(float));
	else
		for (size_t c = 0; c < sz; c++) w[c] -= 2.f * p[c];
}

// Image de la flamme vue le long de y, de l'avant vers l'arrière : lumière, suie, mouvement à l'écran.
// out : NZ x NX x 6 (lumière, chaleur pondérée, transparence, mouvement x, mouvement z, poids)
void photo(const float *u, const float *v, const float *w, const float *react, const float *fuel, const float *heat, const float *soot,
		float *out, float shine, float ember, float dark, float r0, float r1) {
	#pragma omp parallel for
	for (int k = 0; k < NZ; k++) for (int i = 0; i < NX; i++) {
		float through = 1.f, light = 0.f, warm = 0.f, mx = 0.f, mz = 0.f, weight = 1e-6f;
		for (int j = 0; j < NY; j++) {
			size_t c = C(i, j, k);
			float r = react[c], t = heat[c];
			// la suie brille surtout dans la peau de la flamme, là où le gaz rencontre l'air
			float a = r / r0; a = a > 1.f ? 1.f : a;
			float b = (r - r0) / (r1 - r0); b = b < 0.f ? 0.f : (b > 1.f ? 1.f : b);
			float e = shine * a * a * (3.f - 2.f * a) * (1.f - .86f * b * b * (3.f - 2.f * b));
			float g = t * t; e += ember * g * g;
			float s = dark * soot[c];
			light += through * e; warm += through * e * t;
			float m = through * (e + s * .25f);
			mx += m * .5f * (u[U(i, j, k)] + u[U(i + 1, j, k)]);
			mz += m * .5f * (w[c] + w[c + (size_t)NX * NY]);
			weight += m;
			through *= expf(-s);
		}
		float *o = out + ((size_t)k * NX + i) * 6;
		o[0] = light; o[1] = warm / (light + 1e-6f); o[2] = through; o[3] = mx / weight; o[4] = mz / weight; o[5] = weight;
	}
}
