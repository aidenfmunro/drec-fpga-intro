#include <stdint.h>

#define UARTDR 0x09000000
#define MULDEV 0x09008000

void uart_putc(char c)
{
    *(volatile uint8_t *)UARTDR = c;
}

void entry(void)
{
    volatile uint32_t *mul = (volatile uint32_t *)MULDEV;

    mul[0] = 6;
    mul[1] = 7;

    uint32_t result = mul[2];

    uart_putc('0' + result / 10);
    uart_putc('0' + result % 10);
    uart_putc('\n');
}
