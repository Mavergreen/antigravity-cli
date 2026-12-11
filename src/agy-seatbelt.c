/* platform: macOS-only -- redirects /usr/bin/sandbox-exec to our 10.9 SBPL translator */
#include <dlfcn.h>
#include <errno.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

typedef int (*execve_fn)(const char *, char *const[], char *const[]);

static execve_fn g_real_execve = NULL;
static char g_wrapper[PATH_MAX];

__attribute__((constructor))
static void agy_seatbelt_init(void) {
  void *sys = dlopen("/usr/lib/libSystem.B.dylib", RTLD_LAZY | RTLD_NOLOAD);
  if (sys != NULL) {
    g_real_execve = (execve_fn)dlsym(sys, "execve");
  }
  if (g_real_execve == NULL) {
    g_real_execve = (execve_fn)dlsym(RTLD_NEXT, "execve");
  }

  const char *w = getenv("AGY_SANDBOX_EXEC");
  if (w != NULL && w[0] == '/') {
    size_t n = strlen(w);
    if (n < sizeof(g_wrapper)) {
      memcpy(g_wrapper, w, n + 1);
    }
  }
}

/* Async-signal-safe: Go invokes execve in the child process after fork. */
int execve(const char *path, char *const argv[], char *const envp[]) {
  if (g_real_execve == NULL) {
    errno = ENOSYS;
    return -1;
  }
  if (g_wrapper[0] == '/' && path != NULL && strcmp(path, "/usr/bin/sandbox-exec") == 0) {
    return g_real_execve(g_wrapper, argv, envp);
  }
  return g_real_execve(path, argv, envp);
}
