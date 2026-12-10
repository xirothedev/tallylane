#include <stddef.h>
typedef int (*ToolCallback)(void *, const char *, size_t, const char *, size_t, char *, size_t);
int quick_run(const char *, size_t, ToolCallback, void *, char *, size_t);
