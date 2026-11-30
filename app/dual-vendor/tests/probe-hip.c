/* Test-only HIP probe provider. Never link or deploy with the executable.
 * ABI matches AMDGPU 2.13.1's hipDeviceProp_tR0600 (1472 bytes).
 * Exports no allocation/context/kernel API: using this for kernels must fail.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void trace(const char *phase) {
    const char *path = getenv("DUAL_TEST_HIP_TRACE");
    if (!path) return;
    FILE *file = fopen(path, "a");
    if (!file) abort();
    fprintf(file, "%s\n", phase);
    fclose(file);
}
__attribute__((constructor)) static void loaded(void) { trace("loaded"); }
int hipInit(unsigned flags) { trace("init"); return flags ? 1 : 0; }
int hipGetDeviceCount(int *count) { trace("count"); *count = 1; return 0; }
int hipGetDevicePropertiesR0600(void *props, int device) {
    trace("properties");
    if (device != 0) return 1;
    memset(props, 0, 1472);
    const char *arch = getenv("DUAL_TEST_HIP_ARCH");
    snprintf((char *)props + 1160, 256, "%s", arch ? arch : "gfx1100");
    return 0;
}
