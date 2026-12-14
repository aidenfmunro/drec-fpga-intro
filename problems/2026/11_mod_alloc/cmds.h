#ifndef ALLOC_CMDS_H
#define ALLOC_CMDS_H

#include <linux/ioctl.h>
#include <linux/types.h>

#define TRY_KMALLOC _IOW('k', 0x40, __u32)
#define TRY_VMALLOC _IOW('k', 0x41, __u32)

#endif