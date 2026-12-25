// trace <in> <out.ppm> : rendu rapide (tampon de profondeur, ombrage plat adouci) d'une scène exportée par _fil.gd
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <string.h>
typedef float f;
int main(int c, char **v) {
  FILE *g = fopen(v[1], "rb"); f cam[14]; int wh[2], nm;
  fread(cam, 4, 13, g); fread(wh, 4, 2, g); fread(&nm, 4, 1, g);
  int S = 2, W = wh[0]*S, H = wh[1]*S; f fov = cam[12];
  f *z = malloc(W*H*4); unsigned char *im = malloc(W*H*3);
  for (int i = 0; i < W*H; i++) { z[i] = 1e9; f t = (f)(i/W)/H; im[i*3]=200-60*t; im[i*3+1]=210-60*t; im[i*3+2]=222-60*t; }
  f k = (H*0.5f)/tanf(fov*0.5f*3.14159265f/180.f);
  f L[3] = {-0.45f, 0.80f, -0.40f};
  for (int m = 0; m < nm; m++) {
    int n[2]; f col[4]; fread(n, 4, 2, g); fread(col, 4, 4, g);
    f *p = malloc(n[0]*12); int *id = malloc(n[1]*4);
    fread(p, 12, n[0], g); fread(id, 4, n[1], g);
    f *q = malloc(n[0]*12);
    for (int i = 0; i < n[0]; i++) {
      f d[3] = {p[i*3]-cam[9], p[i*3+1]-cam[10], p[i*3+2]-cam[11]};
      for (int a = 0; a < 3; a++) q[i*3+a] = d[0]*cam[a*3] + d[1]*cam[a*3+1] + d[2]*cam[a*3+2];
    }
    // normales lissées
    f *no = calloc(n[0]*3, 4);
    for (int t = 0; t+2 < n[1]; t += 3) {
      f *A = p+id[t]*3, *B = p+id[t+1]*3, *C = p+id[t+2]*3;
      f u[3] = {B[0]-A[0],B[1]-A[1],B[2]-A[2]}, w[3] = {C[0]-A[0],C[1]-A[1],C[2]-A[2]};
      f nn[3] = {u[2]*w[1]-u[1]*w[2], u[0]*w[2]-u[2]*w[0], u[1]*w[0]-u[0]*w[1]};
      for (int j = 0; j < 3; j++) for (int a = 0; a < 3; a++) no[id[t+j]*3+a] += nn[a];
    }
    for (int t = 0; t+2 < n[1]; t += 3) {
      f *A = q+id[t]*3, *B = q+id[t+1]*3, *C = q+id[t+2]*3;
      if (-A[2] < 0.03f || -B[2] < 0.03f || -C[2] < 0.03f) continue;
      f x[3], y[3], iz[3], sh[3]; f *V[3] = {A,B,C};
      for (int j = 0; j < 3; j++) {
        x[j] = W*0.5f + V[j][0]/-V[j][2]*k; y[j] = H*0.5f - V[j][1]/-V[j][2]*k; iz[j] = 1.f/-V[j][2];
        f *N = no+id[t+j]*3; f l = sqrtf(N[0]*N[0]+N[1]*N[1]+N[2]*N[2])+1e-9f;
        f dt = (N[0]*L[0]+N[1]*L[1]+N[2]*L[2])/l; 
        f view = 0; for (int a = 0; a < 3; a++) view += N[a]/l*cam[6+a];
        if (col[3] > 0.5f && view < 0) dt = -dt;   // deux faces
        sh[j] = 0.42f + 0.50f*(dt > 0 ? dt : 0.25f*dt) + 0.14f*N[1]/l;
      }
      f ar = (x[1]-x[0])*(y[2]-y[0]) - (x[2]-x[0])*(y[1]-y[0]); if (fabsf(ar) < 1e-6f) continue;
      if (col[3] < 0.5f && ar > 0) { /* face arrière : dessinée quand même, plus sombre */ sh[0]*=.6f; sh[1]*=.6f; sh[2]*=.6f; }
      int x0 = floorf(fminf(x[0],fminf(x[1],x[2]))), x1 = ceilf(fmaxf(x[0],fmaxf(x[1],x[2])));
      int y0 = floorf(fminf(y[0],fminf(y[1],y[2]))), y1 = ceilf(fmaxf(y[0],fmaxf(y[1],y[2])));
      if (x0 < 0) x0 = 0; if (y0 < 0) y0 = 0; if (x1 > W-1) x1 = W-1; if (y1 > H-1) y1 = H-1;
      for (int j = y0; j <= y1; j++) for (int i = x0; i <= x1; i++) {
        f px = i+.5f, py = j+.5f;
        f w0 = ((x[1]-px)*(y[2]-py)-(x[2]-px)*(y[1]-py))/ar, w1 = ((x[2]-px)*(y[0]-py)-(x[0]-px)*(y[2]-py))/ar, w2 = 1-w0-w1;
        if (w0 < 0 || w1 < 0 || w2 < 0) continue;
        f dep = 1.f/(w0*iz[0]+w1*iz[1]+w2*iz[2]);
        int o = j*W+i; if (dep >= z[o]) continue; z[o] = dep;
        f s = w0*sh[0]+w1*sh[1]+w2*sh[2]; if (s < 0.05f) s = 0.05f;
        for (int a = 0; a < 3; a++) { f e = col[a]*s; e = e > 1 ? 1 : e; im[o*3+a] = 255*powf(e, 0.6f); }
      }
    }
    free(p); free(id); free(q); free(no);
  }
  FILE *o = fopen(v[2], "wb"); fprintf(o, "P6 %d %d 255\n", wh[0], wh[1]);
  for (int j = 0; j < wh[1]; j++) for (int i = 0; i < wh[0]; i++) for (int a = 0; a < 3; a++) {
    int s = 0; for (int b = 0; b < S; b++) for (int d = 0; d < S; d++) s += im[((j*S+b)*W+i*S+d)*3+a];
    fputc(s/(S*S), o);
  }
  fclose(o); return 0;
}
