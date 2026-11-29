#include "oct_embed.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void on_stdout(const char *data, size_t len, void *user_data) {
  (void)user_data;
  fwrite(data, 1, len, stdout);
}

int main(int argc, char **argv) {
  if (argc < 2) {
    fprintf(stderr, "Usage: %s <script1.m> [script2.m ...]\n", argv[0]);
    return 2;
  }

  oct_set_stdout_cb(on_stdout, NULL);
  if (oct_init(getenv("OCTAVE_HOME")) != 0) {
    fprintf(stderr, "ERROR: oct_init failed\n");
    return 1;
  }

  int failures = 0;
  for (int i = 1; i < argc; i++) {
    char cmd[1024];
    snprintf(cmd, sizeof(cmd), "run('%s');", argv[i]);
    int rc = oct_eval(cmd);
    if (rc != 0) {
      fprintf(stderr, "FAIL: %s (rc=%d)\n", argv[i], rc);
      failures++;
    }
  }

  oct_shutdown();
  return failures == 0 ? 0 : 1;
}
