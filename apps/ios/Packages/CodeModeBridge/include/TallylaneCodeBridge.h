#ifndef TALLYLANE_CODE_BRIDGE_H
#define TALLYLANE_CODE_BRIDGE_H

#include <stddef.h>

typedef int (*TLCodeTool)(void *, const char *, size_t, const char *, size_t, char *, size_t);

/* Returns 3 when the synthetic runtime is not enabled for this build. */
int tl_code_run(const char *, size_t, TLCodeTool, void *, char *, size_t);

#endif
