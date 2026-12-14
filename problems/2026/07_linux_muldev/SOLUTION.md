# Проверка mul-dev в Linux

В QEMU с устройством из [задания 07a](../07_qemu_muldev/) запущен Linux для ARMv7. Через BusyBox `devmem` в регистры записаны числа 6 и 7. Устройство вернуло 42.
## 1. Окружение

| Компонент | Ветка |
|---|---|
| QEMU с локальным патчем | `stable-9.2` 
| Linux 6.17.13 | `linux-6.17.y` 
| BusyBox | `1_36_stable` 

На чистой убунте виртуалке установим зависимости

```sh
sudo apt update
sudo apt install -y build-essential git python3-venv ninja-build pkg-config \
    libglib2.0-dev libpixman-1-dev libfdt-dev zlib1g-dev flex bison bc \
    libssl-dev libelf-dev cpio gcc-arm-none-eabi gcc-arm-linux-gnueabi \
    libc6-dev-armel-cross
```

## 2. QEMU с устройством mul-dev

В работе использована сборка `~/qemu/build/qemu-system-arm` из 07a 


## 3. Сборка ядра Linux

```sh
cd ~
git clone --depth 1 --branch linux-6.17.y https://github.com/gregkh/linux.git
cd ~/linux
mkdir -p build
make ARCH=arm O=build defconfig
file build/.config
grep "PL011" build/.config
```


```sh
make ARCH=arm CROSS_COMPILE=arm-linux-gnueabi- O=build -j2 zImage
```


```sh
file build/arch/arm/boot/zImage
grep -E '^CONFIG_(BLK_DEV_INITRD|DEVTMPFS|DEVMEM|SERIAL_AMBA_PL011|SERIAL_AMBA_PL011_CONSOLE)=y$' build/.config
```

В собранной конфигурации включены все пять параметров

## 4. Сборка BusyBox

```sh
cd ~
git clone --depth 1 --branch 1_36_stable https://github.com/mirror/busybox.git
cd ~/busybox
export ARCH=arm
export CROSS_COMPILE=arm-linux-gnueabi-
make defconfig
sed -i 's/^# CONFIG_STATIC is not set/CONFIG_STATIC=y/' .config
grep -E '^CONFIG_(STATIC|DEVMEM)=y' .config
```

Статическая линковка позволяет запустить BusyBox без установки разделяемых библиотек в initramfs. В конфигурации включены обе опции

```text
CONFIG_STATIC=y
CONFIG_DEVMEM=y
```

В установленных заголовках Linux отсутствуют определения CBQ. Для проверки умножителя утилита `tc` не требуется, поэтому она отключена в `~/busybox/.config` до запуска сборки

```sh
sed -i 's/^CONFIG_TC=y$/# CONFIG_TC is not set/' .config
make -j2 CONFIG_PREFIX="$HOME/rootfs" install
file ~/rootfs/bin/busybox
```

Полученный файл - статически скомпонованный 32-битный ELF  под ARM

## 5. Подготовка initramfs

```sh
cd ~/rootfs
mkdir -p proc sys dev etc/init.d
vim etc/init.d/rcS
```

В файл `etc/init.d/rcS` записан скрипт, который BusyBox запускает при старте гостевой системы
```sh
#!/bin/sh

mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev
```

Сделаем файл исполняемым и упакуем содержимое `~/rootfs` в архив формата `newc`

```sh
chmod +x etc/init.d/rcS
find . | cpio -o -H newc > ~/rootfs.img
```

После изменений в `~/rootfs` нужно повторить упаковку

## 6. Запуск Linux в QEMU

Параметр `-kernel` задаёт образ ядра, `-initrd` передаёт архив начальной файловой системы. Консоль Linux выводится через UART `ttyAMA0`, а первым процессом запускается BusyBox `/sbin/init`

```sh
cd ~
~/qemu/build/qemu-system-arm \
    -M virt \
    -cpu cortex-a15 \
    -m 512M \
    -nographic \
    -nic none \
    -kernel ~/linux/build/arch/arm/boot/zImage \
    -initrd ~/rootfs.img \
    -append "console=ttyAMA0 rdinit=/sbin/init"
```


## 7. Проверка регистров через devmem

| Физический адрес | Смещение | Регистр | Доступ |
|---|---|---|---|
| `0x09008000` | `0x00` | Множитель A | Чтение и запись |
| `0x09008004` | `0x04` | Множитель B | Чтение и запись |
| `0x09008008` | `0x08` | Младшие 32 бита A * B | Чтение |

### Команды и фактический вывод гостевой консоли

```console
~ # devmem 0x09008000 32 6
~ # devmem 0x09008004 32 7
~ # devmem 0x09008008 32
0x0000002A
```
