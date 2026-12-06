#!/usr/bin/env bash
# ============================================================
# 在 Linux 上交叉编译 LiquidSwitch（无需 Mac / Theos）
# 依赖：clang、lld、dpkg-deb
# 用法：bash tools/build-linux.sh
# 产物：dist/*.deb
# ============================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$ROOT/.build-linux"
TOOLS="$ROOT/tools"
DIST="$ROOT/dist"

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
cp "$ROOT/LGSwitchGlassView.h" "$ROOT/LGSwitchGlassView.m" "$WORK/src/"
cp "$TOOLS/LGStub.h" "$WORK/src/"
cp "$TOOLS/Tweak.m"  "$WORK/src/"

# 把真实 SDK 头替换成 stub，并把 CGColorRef -> id 的转换补上 __bridge
sed -i 's|#import <UIKit/UIKit.h>|#import "LGStub.h"|' "$WORK/src/LGSwitchGlassView.h"
sed -i '/#import <QuartzCore\/QuartzCore.h>/d' "$WORK/src/LGSwitchGlassView.m"
sed -i 's|(id)\[|(__bridge id)[|g' "$WORK/src/LGSwitchGlassView.m"

# ---------- 编译 ----------
CFLAGS=(-target arm64-apple-ios15.0 -fobjc-arc -fblocks -O2 -I"$WORK/src")

echo "[1/3] 编译 LGSwitchGlassView.m"
clang "${CFLAGS[@]}" -c "$WORK/src/LGSwitchGlassView.m" -o "$WORK/build/LGSwitchGlassView.o"

echo "[2/3] 编译 Tweak.m"
clang "${CFLAGS[@]}" -c "$WORK/src/Tweak.m" -o "$WORK/build/Tweak.o"

echo "[3/3] 链接 dylib（ad-hoc 签名）"
clang -target arm64-apple-ios15.0 \
      -dynamiclib -nostdlib -undefined dynamic_lookup -fuse-ld=lld \
      -Wl,-adhoc_codesign -Wl,-install_name,LiquidSwitch.dylib \
      -o "$WORK/build/LiquidSwitch.dylib" \
      "$WORK/build/LGSwitchGlassView.o" "$WORK/build/Tweak.o"

file "$WORK/build/LiquidSwitch.dylib"

# ---------- 打包 ----------
make_deb () {
    local arch="$1" layout="$2" outname="$3"
    local pkg="$WORK/pkg-$arch"
    mkdir -p "$pkg/DEBIAN" "$pkg/$layout"
    cat > "$pkg/DEBIAN/control" <<EOF
Package: com.liquidswitch.tweak
Name: Liquid Switch
Version: 0.1.0
Architecture: $arch
Description: 独立液态玻璃开关（轻量版），为系统 UISwitch 叠加毛玻璃、高光与跟手动画。
Maintainer: LiquidSwitch
Author: LiquidSwitch
Section: Tweaks
Depends: mobilesubstrate
Installed-Size: 120
EOF
    cp "$WORK/build/LiquidSwitch.dylib" "$pkg/$layout/"
    cp "$ROOT/LiquidSwitch.plist"      "$pkg/$layout/"
    chmod 755 "$pkg/$layout/LiquidSwitch.dylib"
    dpkg-deb --build --root-owner-group "$pkg" "$DIST/$outname" >/dev/null
    echo "已生成: dist/$outname"
}

make_deb "iphoneos-arm64" "var/jb/Library/MobileSubstrate/DynamicLibraries" "LiquidSwitch_0.1.0_iphoneos-arm64.deb"
make_deb "iphoneos-arm"   "Library/MobileSubstrate/DynamicLibraries"       "LiquidSwitch_0.1.0_iphoneos-arm.deb"

echo ""
echo "完成。两个包都在 $DIST"
