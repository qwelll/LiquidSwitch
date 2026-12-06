#!/usr/bin/env bash
# ============================================================
# 在 Linux 上交叉编译 LiquidSwitch 标准版（无需 Mac / Theos）
# 依赖：clang、lld、dpkg-deb
# 用法：bash tools/build-linux.sh
# 产物：dist/*.deb
# ============================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$ROOT/.build-linux"
TOOLS="$ROOT/tools"
DIST="$ROOT/dist"
VERSION="1.0.0"

command -v clang    >/dev/null 2>&1 || { echo "缺少 clang"; exit 1; }
command -v dpkg-deb >/dev/null 2>&1 || { echo "缺少 dpkg-deb"; exit 1; }

# ld64.lld 供 clang 链接 Mach-O 使用；只有 ld.lld 时创建别名
if ! command -v ld64.lld >/dev/null 2>&1; then
    if command -v ld.lld >/dev/null 2>&1; then
        echo "未找到 ld64.lld，尝试创建链接到 ld.lld ..."
        sudo ln -sf "$(command -v ld.lld)" /usr/local/bin/ld64.lld 2>/dev/null || true
    fi
fi

rm -rf "$WORK"
mkdir -p "$WORK/src" "$WORK/build" "$DIST"

# ---------- 准备源文件 ----------
cp "$ROOT"/*.h "$ROOT"/*.m "$WORK/src/"
cp "$TOOLS/LGStub.h" "$TOOLS/LGMetalStub.h" "$TOOLS/Tweak.m" "$WORK/src/"

# 把真实 SDK 头替换成 stub
cd "$WORK/src"
for f in *.h *.m; do
    sed -i 's|#import <UIKit/UIKit.h>|#import "LGStub.h"|' "$f"
    sed -i '/#import <Foundation\/Foundation.h>/d'        "$f"
    sed -i '/#import <CoreGraphics\/CoreGraphics.h>/d'    "$f"
    sed -i '/#import <QuartzCore\/QuartzCore.h>/d'        "$f"
    sed -i '/#import <dlfcn.h>/d'                         "$f"
done
# CGColorRef -> id 需要显式桥接
sed -i 's|(id)\[|(__bridge id)[|g' LGSwitchGlassView.m

# ---------- 编译 ----------
CFLAGS=(-target arm64-apple-ios15.0 -fobjc-arc -fblocks -O2 -Wno-nullability-completeness -I"$WORK/src")
SRCS=(LGSwitchGlassView.m LGGlassRenderer.m LGGlassBackdrop.m LGGlassCapture.m Tweak.m)
OBJS=()

step=1
for src in "${SRCS[@]}"; do
    echo "[$step/${#SRCS[@]}] 编译 $src"
    obj="$WORK/build/${src%.m}.o"
    clang "${CFLAGS[@]}" -c "$WORK/src/$src" -o "$obj"
    OBJS+=("$obj")
    step=$((step + 1))
done

# ---------- 生成 stub framework ----------
# MTLTextureDescriptor / MTLRenderPipelineDescriptor 等类符号在 __objc_classrefs 中，
# 属于加载期（eager）绑定。若注入进程尚未加载 Metal.framework，dyld 会因
# "Symbol not found" 直接拒绝加载本 tweak。这里生成一个只带 install_name 的
# 空 framework 二进制，让链接器写入 LC_LOAD_DYLIB，由 dyld 在加载前自动拉起 Metal。
STUB_SDK="$WORK/sdk"
mkdir -p "$STUB_SDK/Metal.framework"
: > "$WORK/empty.c"
clang -target arm64-apple-ios15.0 -dynamiclib -nostdlib -fuse-ld=lld \
      -Wl,-install_name,/System/Library/Frameworks/Metal.framework/Metal \
      -o "$STUB_SDK/Metal.framework/Metal" "$WORK/empty.c"

echo "[链接] 生成 dylib（ad-hoc 签名）"
clang -target arm64-apple-ios15.0 \
      -dynamiclib -nostdlib -undefined dynamic_lookup -fuse-ld=lld \
      -F"$STUB_SDK" -Wl,-framework,Metal \
      -Wl,-adhoc_codesign -Wl,-install_name,LiquidSwitch.dylib \
      -o "$WORK/build/LiquidSwitch.dylib" \
      "${OBJS[@]}"

file "$WORK/build/LiquidSwitch.dylib"

# ---------- 打包 ----------
make_deb () {
    local arch="$1" layout="$2" outname="$3"
    local pkg="$WORK/pkg-$arch"
    mkdir -p "$pkg/DEBIAN" "$pkg/$layout"
    cat > "$pkg/DEBIAN/control" <<EOF
Package: com.liquidswitch.tweak
Name: Liquid Switch
Version: $VERSION
Architecture: $arch
Description: 独立液态玻璃开关（标准版）。Metal 实时渲染：SDF 圆角、边缘折射、色散、菲涅尔高光、投影与弹簧动画。
Maintainer: LiquidSwitch
Author: LiquidSwitch
Section: Tweaks
Depends: mobilesubstrate
Installed-Size: 260
EOF
    cp "$WORK/build/LiquidSwitch.dylib" "$pkg/$layout/"
    cp "$ROOT/LiquidSwitch.plist"      "$pkg/$layout/"
    chmod 755 "$pkg/$layout/LiquidSwitch.dylib"
    dpkg-deb --build --root-owner-group "$pkg" "$DIST/$outname" >/dev/null
    echo "已生成: dist/$outname"
}

make_deb "iphoneos-arm64" "var/jb/Library/MobileSubstrate/DynamicLibraries" "LiquidSwitch_${VERSION}_iphoneos-arm64.deb"
make_deb "iphoneos-arm"   "Library/MobileSubstrate/DynamicLibraries"       "LiquidSwitch_${VERSION}_iphoneos-arm.deb"

echo ""
echo "完成。两个包都在 $DIST"
