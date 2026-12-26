/* Minimal explicit WASI platform stubs for single-threaded wasm32-wasip1 Octave.
 * Zero silent fallbacks: unavailable OS facilities fail loudly with explicit errors.
 */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

int system(const char *cmd) {
  (void)cmd;
  errno = ENOSYS;
  return -1;
}

void *dlopen(const char *path, int mode) {
  (void)path;
  (void)mode;
  return NULL;
}

const char *dlerror(void) { return "dlopen: not supported in static wasi32 build"; }

void *dlsym(void *handle, const char *sym) {
  (void)handle;
  (void)sym;
  return NULL;
}

int dlclose(void *handle) {
  (void)handle;
  return -1;
}

char *getlogin(void) { return NULL; }

FILE *tmpfile(void) {
  static unsigned long seq = 0;
  char tmpl[64];
  for (int attempt = 0; attempt < 1000; attempt++) {
    snprintf(tmpl, sizeof(tmpl), "/tmp/wasi-tmp-%lu-%d", ++seq, attempt);
    int fd = open(tmpl, O_CREAT | O_EXCL | O_RDWR, 0600);
    if (fd >= 0) {
      FILE *fp = fdopen(fd, "w+b");
      unlink(tmpl);
      return fp;
    }
    if (errno != EEXIST) {
      return NULL;
    }
  }
  return NULL;
}

/* LAPACK 3.4.2 omits zgejsv_/cgejsv_ (same boundary as wasm32/wasm64).
 * Match exact f2c 27-arg int-returning ABI from libnumeric_la-svd.o. */
int zgejsv_(const char *joba, const char *jobu, const char *jobv,
            const char *jobr, const char *jobt, const char *jobp,
            const int *m, const int *n, void *a, const int *lda,
            void *sva, void *u, const int *ldu, void *v, const int *ldv,
            void *cwork, const int *lwork, void *rwork, const int *lrwork,
            int *iwork, int *info,
            int l1, int l2, int l3, int l4, int l5, int l6) {
  (void)joba; (void)jobu; (void)jobv; (void)jobr; (void)jobt; (void)jobp;
  (void)m; (void)n; (void)a; (void)lda; (void)sva; (void)u; (void)ldu;
  (void)v; (void)ldv; (void)cwork; (void)lwork; (void)rwork; (void)lrwork;
  (void)iwork; (void)l1; (void)l2; (void)l3; (void)l4; (void)l5; (void)l6;
  if (info) {
    *info = -1;
  }
  return 0;
}

int cgejsv_(const char *joba, const char *jobu, const char *jobv,
            const char *jobr, const char *jobt, const char *jobp,
            const int *m, const int *n, void *a, const int *lda,
            void *sva, void *u, const int *ldu, void *v, const int *ldv,
            void *cwork, const int *lwork, void *rwork, const int *lrwork,
            int *iwork, int *info,
            int l1, int l2, int l3, int l4, int l5, int l6) {
  (void)joba; (void)jobu; (void)jobv; (void)jobr; (void)jobt; (void)jobp;
  (void)m; (void)n; (void)a; (void)lda; (void)sva; (void)u; (void)ldu;
  (void)v; (void)ldv; (void)cwork; (void)lwork; (void)rwork; (void)lrwork;
  (void)iwork; (void)l1; (void)l2; (void)l3; (void)l4; (void)l5; (void)l6;
  if (info) {
    *info = -1;
  }
  return 0;
}
