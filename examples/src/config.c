#include "../include/parser.h"
#include <string.h>

/* Measure a configuration key before its '=' separator. */
static size_t parse(struct Parser input)
{
    const char *end = memchr(input.start, '=', input.length);
    return end ? (size_t)(end - input.start) : 0;
}
