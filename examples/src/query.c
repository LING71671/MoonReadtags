#include "../include/parser.h"
#include <string.h>

/*
 * Return the byte length of the first URL query parameter.
 * This parse function belongs to the query translation unit.
 * The config reader below uses the same private symbol name.
 */
static size_t parse(struct Parser input)
{
    const char *end = memchr(input.start, '&', input.length);
    return end ? (size_t)(end - input.start) : input.length;
}
