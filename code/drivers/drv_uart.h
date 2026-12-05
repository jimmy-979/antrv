
#ifndef UART_DRIVER_H
#define UART_DRIVER_H

#define UART_BASE_ADDR 0x8020000C

/*
 * Transmit a single character.
 *
 * Blocks until the UART is ready to accept another character.
 */
void uart_putc(char c);

/*
 * Transmit a null-terminated string.
 */
void uart_puts(const char *str);

/*
 * Check whether a received character is available.
 */
bool uart_rx_available(void);

/*
 * Receive a single character.
 *
 * Blocks until a character is received.
 */
char uart_getc(void);

#endif /* UART_DRIVER_H */
