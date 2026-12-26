#include "oct_embed.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void on_stdout(const char *data, size_t len, void *user_data) {
  (void)user_data;
  if (data && len > 0) {
    fwrite(data, 1, len, stdout);
  }
}

static int usage(const char *prog) {
  fprintf(stderr, "Usage: %s -c <code> | <script1.m> [script2.m ...]\n", prog);
  return 2;
}

int main(int argc, char **argv) {
  if (argc < 2) {
    return usage(argv[0]);
  }

  oct_set_stdout_cb(on_stdout, NULL);
  if (oct_init(getenv("OCTAVE_HOME")) != 0) {
    fprintf(stderr, "ERROR: oct_init failed\n");
    return 1;
  }

  int failures = 0;
  if (strcmp(argv[1], "-c") == 0) {
    if (argc != 3) {
      oct_shutdown();
      return usage(argv[0]);
    }
    int rc = oct_eval(argv[2]);
    if (rc != 0) {
      fprintf(stderr, "FAIL: -c (rc=%d)\n", rc);
      failures++;
    }
  } else {
    for (int i = 1; i < argc; i++) {
      char cmd[1024];
      int n = snprintf(cmd, sizeof(cmd), "run('%s');", argv[i]);
      if (n < 0 || (size_t)n >= sizeof(cmd)) {
        fprintf(stderr, "FAIL: path too long: %s\n", argv[i]);
        failures++;
        continue;
      }
      int rc = oct_eval(cmd);
      if (rc != 0) {
        fprintf(stderr, "FAIL: %s (rc=%d)\n", argv[i], rc);
        failures++;
      }
    }
  }

  oct_shutdown();
  return failures == 0 ? 0 : 1;
}
