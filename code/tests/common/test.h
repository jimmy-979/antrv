#ifndef TEST_H
#define TEST_H

#include <stdint.h>
#include <stdio.h>

volatile uint32_t tohost __attribute__((section(".tohost")));

#define PASS()      \
    do              \
    {               \
        tohost = 1; \
    } while (0)

#define FAIL()      \
    do              \
    {               \
        tohost = 3; \
    } while (0)

#define CHECK(condition, message)           \
    do                                      \
    {                                       \
        if (!(condition))                   \
        {                                   \
            printf("[FAIL] %s\n", message); \
            FAIL();                         \
            return 1;                       \
        }                                   \
    } while (0)

#endif /* TEST_H */