/* Test-only fault injection: make the driver libraries unavailable to dlopen. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <string.h>

void *dlopen(const char *name, int flags)
{
    if (name && (strstr(name, "libcuda.so") || strstr(name, "libamdhip64.so")))
        return NULL;
    void *(*next_dlopen)(const char *, int) = dlsym(RTLD_NEXT, "dlopen");
    return next_dlopen(name, flags);
}
