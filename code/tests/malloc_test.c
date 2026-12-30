
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <stddef.h>

#include "test.h"

int main(void)
{
    printf("Starting malloc test...\n");

    /* 1. Allocate different sizes */
    uint8_t *a = malloc(1);
    uint8_t *b = malloc(32);
    uint8_t *c = malloc(128);

    CHECK(a != NULL, "malloc(1)");
    CHECK(b != NULL, "malloc(32)");
    CHECK(c != NULL, "malloc(128)");

    printf("[PASS] Basic allocations\n");

    /* 2. Check alignment */
    size_t alignment = _Alignof(max_align_t);

    CHECK((uintptr_t)a % alignment == 0, "Alignment of a");
    CHECK((uintptr_t)b % alignment == 0, "Alignment of b");
    CHECK((uintptr_t)c % alignment == 0, "Alignment of c");

    printf("[PASS] Memory alignment\n");

    /* 3. Check that allocations do not overlap */
    CHECK((uintptr_t)a + 1 <= (uintptr_t)b ||
              (uintptr_t)b + 32 <= (uintptr_t)a,
          "a and b overlap");

    CHECK((uintptr_t)b + 32 <= (uintptr_t)c ||
              (uintptr_t)c + 128 <= (uintptr_t)b,
          "b and c overlap");

    printf("[PASS] Allocations do not overlap\n");

    /* 4. Write and read allocated memory */
    for (int i = 0; i < 32; i++)
        b[i] = (uint8_t)i;

    for (int i = 0; i < 32; i++)
        CHECK(b[i] == (uint8_t)i, "Memory read/write");

    printf("[PASS] Memory read/write\n");

    /* 5. Test calloc */
    uint32_t *d = calloc(16, sizeof(uint32_t));

    CHECK(d != NULL, "calloc");

    for (int i = 0; i < 16; i++)
        CHECK(d[i] == 0, "calloc did not initialize memory");

    printf("[PASS] calloc initialization\n");

    /* 6. Test realloc */
    b[0] = 0xAA;
    b[31] = 0xBB;

    uint8_t *resized = realloc(b, 64);

    CHECK(resized != NULL, "realloc");

    CHECK(resized[0] == 0xAA, "realloc lost first byte");
    CHECK(resized[31] == 0xBB, "realloc lost last byte");

    printf("[PASS] realloc preserves data\n");

    /* 7. Free allocations */
    free(a);
    free(resized);
    free(c);
    free(d);

    printf("[PASS] free\n");

    printf("Malloc test completed successfully!\n");

    PASS();
    return 0;
}
