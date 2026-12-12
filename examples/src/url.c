#include "../include/parser.h"
#include <string.h>

/* Return the URL slice preceding a fragment. */
struct Parser parse_url(struct Parser input)
{
    const char *end = memchr(input.start, '#', input.length);
    if (end) {
        input.length = (size_t)(end - input.start);
    }
    return input;
}
