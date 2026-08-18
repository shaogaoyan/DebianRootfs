# 使用debootstrap制作文件系统

## 软件准备
```bash
sudo dnf install -y debootstrap qemu-user-static
```
## 下载基础系统
```bash
# 1. 创建工作目录
mkdir -p ./debian-arm64-rootfs
cd ./debian-arm64-rootfs

# 2. 执行 debootstrap (第一阶段)
sudo debootstrap --arch=arm64 --foreign --variant=minbase trixie rootfs https://mirrors.tuna.tsinghua.edu.cn/debian/
```
- arch=arm64: 指定目标系统架构为 64位 ARM。

- foreign: 关键参数，指示只进行第一阶段，即下载和解压基础包，但不进行配置。

- variant=minbase: 构建一个最小化的基础系统，只包含必要的包和 apt。

- trixie: Debian 13 的代号。

- rootfs: 根文件系统将存放的目录。

- https://mirrors.tuna.tsinghua.edu.cn/debian/: 指定使用清华的国内镜像源以加速下载。

## 系统基本配置
```bash
# 1. 复制 QEMU 模拟器到目标系统
sudo cp /usr/bin/qemu-aarch64-static rootfs/usr/bin/

# 2. 执行第二阶段配置
sudo chroot rootfs /debootstrap/debootstrap --second-stage
```

# chroot环境定制
```bash
# 挂载必要的虚拟文件系统
sudo mount -t devpts devpts ./rootfs/dev/pts
sudo mount --bind /dev rootfs/dev
sudo mount -t proc proc rootfs/proc
sudo mount -t sysfs sys rootfs/sys

# 进入 chroot 环境
sudo chroot rootfs /bin/bash


# 1. 更新软件源并设置root密码
apt update
passwd

# 2. 配置软件源（可选，如已有国内镜像源可跳过）
cat > /etc/apt/sources.list << EOF
deb http://mirrors.ustc.edu.cn/debian/ trixie main contrib non-free
deb http://mirrors.ustc.edu.cn/debian/ trixie-updates main contrib non-free
deb http://mirrors.ustc.edu.cn/debian-security trixie-security main contrib non-free
EOF
apt update

# 3. 配置时区
ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime

# 4. 安装基础软件包（示例）
apt install -y --no-install-recommends vim sudo net-tools openssh-server

# 5. 清理APT缓存，减小镜像体积
apt clean


```

# 打包使用
```bash
# 退出chroot
exit
sudo umount rootfs/dev rootfs/proc rootfs/sys
sudo tar -jzf debian-13-arm64-rootfs.tar.bz2 -C rootfs .
```