#pragma once

#include <stddef.h>

/* A bounded slice of the input. It need not end with a NUL byte. */
struct Parser {
    const char *start;
    size_t length;
};
