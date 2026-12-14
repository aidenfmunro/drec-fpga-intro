#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>
#include "cmds.h"

#define LIMIT (512U * 1024 * 1024)

static int attempt(int fd, unsigned long cmd, __u32 bytes)
{
    int rc = ioctl(fd, cmd, &bytes);

    if (rc < 0 && errno != ENOMEM) {
        perror("ioctl");
        exit(1);
    }

    printf("%s %u bytes -> %s\n", cmd == TRY_KMALLOC ? "kmalloc" : "vmalloc",
           bytes, rc == 0 ? "OK" : "ENOMEM");

    return rc == 0;
}

static void search(int fd, unsigned long cmd)
{
    const char *name = cmd == TRY_KMALLOC ? "kmalloc" : "vmalloc";

    long page = sysconf(_SC_PAGESIZE);

    if (page <= 0 || page > (long)LIMIT) {
        fprintf(stderr, "Invalid page size\n");
        exit(1);
    }

    unsigned int lo = 0, hi = 1, limit = LIMIT / page;

    while (attempt(fd, cmd, hi * page)) {
        lo = hi;
        if (hi == limit) {
            printf("%s: at least %u bytes (test limit)\n", name, LIMIT);
            return;
        }
        hi = hi * 2 > limit ? limit : hi * 2;
    }

    while (hi - lo > 1) {
        unsigned int mid = lo + (hi - lo) / 2;
        if (attempt(fd, cmd, mid * page))
            lo = mid;
        else
            hi = mid;
    }

    __u32 best = lo * page;

    if (!best) {
        printf("%s: even one page failed\n", name);
        return;
    }

    printf("%s: checking boundary\n", name);

    int ok = attempt(fd, cmd, best);
    int next = attempt(fd, cmd, best + 1);

    if (ok && !next)
        printf("%s: observed max = %u bytes (%u KiB)\n", name, best, best / 1024);
    else
        printf("%s: unstable boundary, repeat the experiment\n", name);
}

int main(int argc, char **argv)
{
    int fd = open("/dev/alloc", O_RDWR);

    if (fd < 0) {
        perror("/dev/alloc");
        return 1;
    }

    if (argc == 1) {
        search(fd, TRY_KMALLOC);
        search(fd, TRY_VMALLOC);
    } else if (argc == 3 && (!strcmp(argv[1], "k") || !strcmp(argv[1], "v"))) {
        char *end;
        errno = 0;
        unsigned long bytes = strtoul(argv[2], &end, 10);

        if (errno || *end || !bytes || bytes > LIMIT) {
            fprintf(stderr, "Expected 1..%u bytes\n", LIMIT);
            return 1;
        }

        if (!attempt(fd, *argv[1] == 'k' ? TRY_KMALLOC : TRY_VMALLOC, bytes))
            return 2;
    } else {
        fprintf(stderr, "Usage: %s [k|v bytes]\n", argv[0]);
        return 1;
    }

    close(fd);

    return 0;
}

