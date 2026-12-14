#include <linux/module.h>
#include <linux/miscdevice.h>
#include <linux/fs.h>
#include <linux/uaccess.h>
#include <linux/slab.h>
#include <linux/vmalloc.h>
#include "cmds.h"

static long alloc_ioctl(struct file *filp,
        unsigned int cmd, unsigned long arg)
{
    __u32 bytes;
    void* p;

    if (get_user(bytes, (__u32 __user*)arg))
        return -EFAULT;

    if (!bytes)
        return -EFAULT;

    switch (cmd) {
        case TRY_KMALLOC:
            p = kmalloc(bytes, GFP_KERNEL | GFP_NOWAIT);

            if (!p)
                return -ENOMEM;
            
            kfree(p);
            break;
        case TRY_VMALLOC:
            p = vmalloc(bytes);

            if (!p)
                return -ENOMEM;
            
            vfree(p);
            break;

        default:
            return -ENOTTY;
    }

    return 0;
}

static const struct file_operations alloc_fops = {
    .owner = THIS_MODULE,
    .unlocked_ioctl = alloc_ioctl,
};

static struct miscdevice alloc_dev = {
    .minor = MISC_DYNAMIC_MINOR,
    .name = "alloc",
    .fops = &alloc_fops,
    .mode = 0600,
};

module_misc_device(alloc_dev);
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("kmalloc/vmalloc allocation probe");
