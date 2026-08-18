#!/bin/bash
# build-debian-rootfs.sh
# 在 x86_64 Fedora 上构建 arm64 Debian 13 (Trixie) 根文件系统

set -e  # 遇到错误立即退出

# ========== 配置变量 ==========
ARCH="arm64"
RELEASE="trixie"                # Debian 13 代号
MIRROR="http://mirrors.ustc.edu.cn/debian/"   # 国内镜像，可按需更换
WORKDIR="$HOME/debian-arm64-rootfs"
ROOTFS_DIR="$WORKDIR/rootfs"
PACKAGE_NAME="debian-13-arm64-rootfs.tar.gz"

# ========== 颜色输出（便于阅读） ==========
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

info()  { echo -e "${GREEN}[INFO]${NC} $1"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

# ========== 检查是否以 root 运行（脚本内部使用 sudo） ==========
if [[ $EUID -eq 0 ]]; then
    warn "检测到 root 用户运行，建议使用普通用户（脚本会自动调用 sudo）。"
fi

# ========== 1. 安装必要工具 ==========
install_deps() {
    info "检查并安装依赖包 (debootstrap, qemu-user-static)..."
    if ! command -v debootstrap &> /dev/null || ! command -v qemu-aarch64-static &> /dev/null; then
        sudo dnf install -y debootstrap qemu-user-static
    else
        info "依赖包已安装。"
    fi
}

# ========== 2. 创建工作目录并执行第一阶段 ==========
setup_rootfs() {
    if [[ -d "$ROOTFS_DIR" ]]; then
        warn "目录 $ROOTFS_DIR 已存在，是否删除重新创建？(y/n)"
        read -r answer
        if [[ "$answer" == "y" || "$answer" == "Y" ]]; then
            sudo rm -rf "$ROOTFS_DIR"
        else
            error "用户中止操作。"
        fi
    fi

    mkdir -p "$WORKDIR"
    info "开始第一阶段 debootstrap（拉取基础包）..."
    sudo debootstrap --arch="$ARCH" --foreign --variant=minbase "$RELEASE" "$ROOTFS_DIR" "$MIRROR"
}

# ========== 3. 复制 QEMU 并执行第二阶段 ==========
second_stage() {
    info "复制 qemu-aarch64-static 到目标系统..."
    sudo cp /usr/bin/qemu-aarch64-static "$ROOTFS_DIR/usr/bin/"

    info "执行第二阶段配置 (debootstrap --second-stage)..."
    sudo chroot "$ROOTFS_DIR" /debootstrap/debootstrap --second-stage
}

# ========== 4. 挂载虚拟文件系统 ==========
mount_fs() {
    info "挂载 /dev, /dev/pts, /proc, /sys..."
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount -t devpts devpts "$ROOTFS_DIR/dev/pts"
    sudo mount -t proc proc "$ROOTFS_DIR/proc"
    sudo mount -t sysfs sys "$ROOTFS_DIR/sys"
}

# ========== 5. 进入 chroot 并提示用户操作 ==========
enter_chroot() {
    info "进入 chroot 环境，请手动执行以下配置："
    echo "------------------------------------------------------------"
    echo "1. 设置 root 密码：               passwd"
    echo "2. 更新软件源（可选）：           apt update"
    echo "3. 安装必要软件（例如）：         apt install -y vim sudo net-tools openssh-server"
    echo "4. 配置时区（示例）：             ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime"
    echo "5. 清理缓存（推荐）：             apt clean"
    echo "6. 完成后，输入 exit 退出 chroot。"
    echo "------------------------------------------------------------"
    warn "注意：/dev/pts 已挂载，不会再出现 'No such device' 错误。"

    sudo chroot "$ROOTFS_DIR" /bin/bash
}

# ========== 6. 卸载挂载点 ==========
umount_fs() {
    info "正在卸载挂载点（使用懒卸载）..."
    # 先尝试正常卸载，失败则用 -l
    for mnt in dev/pts dev proc sys; do
        if mountpoint -q "$ROOTFS_DIR/$mnt" 2>/dev/null; then
            sudo umount "$ROOTFS_DIR/$mnt" 2>/dev/null || sudo umount -l "$ROOTFS_DIR/$mnt"
        fi
    done
    # 额外确保根挂载点也被清理
    sudo umount -l "$ROOTFS_DIR/dev" 2>/dev/null || true
    sudo umount -l "$ROOTFS_DIR/sys" 2>/dev/null || true
}

# ========== 7. 打包根文件系统 ==========
package_rootfs() {
    info "打包根文件系统为 $PACKAGE_NAME ..."
    cd "$WORKDIR"
    sudo tar -czf "$PACKAGE_NAME" -C rootfs .
    sudo chown "$USER":"$USER" "$PACKAGE_NAME"   # 将所有权改回普通用户
    info "打包完成，文件位于：$WORKDIR/$PACKAGE_NAME"
}

# ========== 8. 清理（删除 rootfs 目录） ==========
cleanup() {
    warn "是否删除临时目录 $ROOTFS_DIR ？(y/n)"
    read -r answer
    if [[ "$answer" == "y" || "$answer" == "Y" ]]; then
        sudo rm -rf "$ROOTFS_DIR"
        info "已删除临时目录。"
    else
        info "保留临时目录：$ROOTFS_DIR"
    fi
}

# ========== 主流程 ==========
main() {
    install_deps
    setup_rootfs
    second_stage
    mount_fs
    enter_chroot          # 等待用户手动配置并退出
    umount_fs
    package_rootfs

    info "是否执行清理（删除 rootfs 目录）？(y/n)"
    read -r answer
    if [[ "$answer" == "y" || "$answer" == "Y" ]]; then
        cleanup
    else
        info "构建完成。临时目录保留在：$ROOTFS_DIR"
    fi
    info "全部完成！"
}

# 运行主函数
main