#include <stdbool.h>
typedef void (*FolioProgress)(const char *stage, int tokens);
const char *generate(const char *path, const char *prompt, char *out, int capacity, FolioProgress report, bool *overflow);
