
#include "drv_uart.h"
#include "uart.h"

/* UART register interface */
#define UART ((volatile uart_reg_file_t *)UART_BASE_ADDR)

void uart_putc(char c)
{
    while (UART->status & UART_REG_FILE__STATUS__TX_BUSY_bm)
    {
        /* Wait for transmitter */
    }

    UART->tx_data = (uint8_t)c;
}

void uart_puts(const char *str)
{
    while (*str)
    {
        uart_putc(*str++);
    }
}

bool uart_rx_available(void)
{
    return (UART->status & UART_REG_FILE__STATUS__RX_VALID_bm) != 0;
}

char uart_getc(void)
{
    while (!uart_rx_available())
    {
        /* Wait for received character */
    }

    return (char)(UART->rx_data & UART_REG_FILE__RX_DATA__DATA_bm);
}
