# LiquidSwitch — 独立液态玻璃开关（轻量版）

从 `88液态玻璃插件（Liquidify）` 中把「液态开关」这一个功能独立出来，做成不依赖原插件的独立 Tweak。

**注意**：本工程不是从原版二进制里"提取"的代码。原始资产包（`liquidify_assets`）只提供 Metal 着色器、JSON 配方和 ObjC 接口清单，没有函数体实现。因此本工程是**按接口语义重写的轻量实现**：用系统毛玻璃 + 渐变高光 + 弹性动画复刻开关的液态观感，未使用 Metal 折射管线。

---

## 效果范围（轻量版）

已实现：

- 覆盖系统 `UISwitch`，保留原生开关的全部行为（`on`、`isEnabled`、`onTintColor`、target-action）
- 毛玻璃轨道（`UIVisualEffectView`，实时模糊背后的内容）
- 顶部受光高光 + 玻璃描边 + thumb 投影
- 拖动跟手：thumb 随手指移动并放大 1.10 倍，跨过中点触发选择触感
- 松手回弹：过半即切换，未过半弹回原位（弹簧动画）
- 点击切换：thumb 轻微下压回弹
- 状态双向同步：外部代码改 `setOn:` 或 KVO 时，玻璃层自动跟随

未实现（需 Metal 版）：

- 折射/色散（`NativeGlass27.metal` 的棱镜效果）
- thumb 放大镜（`LGLiquidLensView` 的透镜变形）
- 背景零拷贝捕获（`LGZeroCopyBridge`）
- 边缘拖拽触觉的力度分级

---

## 目录结构

```
LiquidSwitch/
├── Makefile                              # Theos 构建配置
├── control                               # deb 元信息
├── LiquidSwitch.plist                    # 注入配置（UIKit，全局生效）
├── Tweak.xm                              # Hook UISwitch 的 didMoveToWindow / layoutSubviews
├── LGSwitchGlassView.h                   # 玻璃开关视图接口
├── LGSwitchGlassView.m                   # 玻璃开关视图实现（核心）
├── .github/workflows/build.yml           # 无 Mac 时用 GitHub Actions 云端编译
└── tools/                                # 无 Mac、无 Theos 时的 Linux 交叉编译方案
    ├── LGStub.h                          # 最小 iOS SDK 头文件子集
    ├── Tweak.m                           # 纯 ObjC 版入口（与 Tweak.xm 逻辑一致）
    └── build-linux.sh                    # 一键编译打包脚本
```

---

## 直接安装（已编译好的包）

工程目录旁已附带两个预编译包，按越狱类型选一个：

| 文件 | 适用越狱 | 安装路径 |
|---|---|---|
| `LiquidSwitch_0.1.0_iphoneos-arm64.deb` | rootless（Dopamine、palera1n rootless 等） | `/var/jb/Library/MobileSubstrate/DynamicLibraries/` |
| `LiquidSwitch_0.1.0_iphoneos-arm.deb` | rootful（checkra1n、unc0ver 等） | `/Library/MobileSubstrate/DynamicLibraries/` |

```bash
# 传到设备后二选一
dpkg -i LiquidSwitch_0.1.0_iphoneos-arm64.deb
dpkg -i LiquidSwitch_0.1.0_iphoneos-arm.deb
```

也可以用 Sileo / Zebra 直接打开 deb 安装。装完注销（respawn SpringBoard）生效。

> 这两个包是在 Linux 上用 clang + lld 交叉编译的 ad-hoc 签名版本，**未在真机验证**。如果安装后无效或出现异常，请按下面的「验证清单」反馈现象。

---

## 编译

### 方式一：本地 Mac + Theos

```bash
# 1. 安装 Theos（已装可跳过）
export THEOS=~/theos
git clone --recursive https://github.com/theos/theos.git "$THEOS"

# 2. 编译 rootless 包（iOS 15+ 设备适用，含 iOS 17/18）
cd LiquidSwitch
make package THEOS_PACKAGE_SCHEME=rootless FINALPACKAGE=1

# 产物：packages/com.liquidswitch.tweak_0.1.0_iphoneos-arm64.deb
```

如果是 rootful（palera1n 等老式越狱），去掉 `THEOS_PACKAGE_SCHEME=rootless` 即可。

### 方式二：没有 Mac，用 GitHub Actions

1. 把整个 `LiquidSwitch/` 目录推到 GitHub 仓库
2. 仓库的 Actions 会自动运行 `Build LiquidSwitch`
3. 在运行结果的 Artifacts 里下载 `LiquidSwitch-deb`

### 方式三：Linux 服务器交叉编译（无 Mac、无 Theos）

`tools/` 里是完整可用的 Linux 方案，只需 `clang`、`lld`、`dpkg-deb`：

```bash
bash tools/build-linux.sh
# 产物在 dist/ 下，同样会生成 rootless 与 rootful 两个包
```

原理：用 `tools/LGStub.h` 顶替 iOS SDK 头文件，`clang -target arm64-apple-ios15.0` 生成 Mach-O，
再由 `ld64.lld` 链接并用 `-adhoc_codesign` 签名。改完 `LGSwitchGlassView.m` 顶部的可调参数后重跑脚本即可。

---

## 安装

```bash
# 传到设备后
dpkg -i com.liquidswitch.tweak_0.1.0_iphoneos-arm64.deb
# 或直接用 Sileo / Zebra 打开 deb 安装
```

安装后**注销（respawn SpringBoard）**或重启生效。设置 App、控制中心、各 App 内的所有 `UISwitch` 都会变成玻璃样式。

卸载：

```bash
dpkg -r com.liquidswitch.tweak
```

### 先小范围验证（建议首次安装这样做）

`Tweak.xm` 顶部有一个调试开关：

```objc
#define LG_DEBUG_ONLY_SETTINGS 0
```

改成 `1` 后重新编译，插件就**只在「设置」App 内生效**。打开设置 → 任意带开关的页面（如「飞行模式」「蓝牙」），确认样式与拖动交互正常后，再改回 `0` 编译安装全局版本。这样即使出问题也不会影响其他 App。

### 验证清单

1. 打开设置，开关应变为毛玻璃轨道 + 白色圆形 thumb，顶部有高光
2. 点击开关，thumb 应弹性滑动到另一侧，轨道颜色渐变（on 为 App 主色/系统绿）
3. 按住 thumb 左右拖动，thumb 应放大并跟手，跨过中点有轻微震动
4. 松手后，过半切换、未过半弹回
5. App 自己监听 `valueChanged` 的逻辑应正常触发（例如飞行模式真的会切换）

任一步异常，直接 `dpkg -r com.liquidswitch.tweak` 卸载即可恢复，不会留下残留设置。

---

## 冲突处理

- 本插件会检测进程内是否存在原版 Liquidify 的 `LGLiquidGlassSwitch` 类，**检测到就自动让位**（不安装玻璃层），避免两层玻璃叠加。也就是说原版还装着时，本插件不会破坏原版效果。
- 想让本插件接管，请卸载原版 Liquidify，或至少在原插件设置里关闭「开关」一项后注销。
- 与其他修改 `UISwitch` 外观的插件（如自定义开关主题）同样互斥，后加载者覆盖先加载者。

---

## 可调参数

全部集中在 `LGSwitchGlassView.m` 顶部：

| 常量 | 默认值 | 作用 |
|---|---|---|
| `kLGThumbInset` | 2.0 | thumb 与轨道边缘的间距 |
| `kLGThumbExpandedScale` | 1.10 | 拖动时 thumb 放大倍数 |
| `kLGAnimDuration` | 0.28 | 切换动画时长（秒） |
| `kLGTrackOffWhite` | 0.60 | off 状态轨道灰度（0–1） |
| `kLGTrackOffAlpha` | 0.52 | off 状态轨道透明度 |
| `kLGBorderAlpha` | 0.55 | 玻璃描边透明度 |
| `kLGHighlightAlpha` | 0.50 | 顶部高光强度 |
| `kLGDisabledAlpha` | 0.45 | 禁用态整体透明度 |

on 状态的颜色直接取宿主 `UISwitch.onTintColor`，跟随系统/App 主题，无需另设。

---

## 已知限制

1. **原生视觉隐藏依赖类名匹配**。iOS 17/18 的 `UISwitch` 内部视图名为 `_UISwitchModernVisualElement`，代码用 `containsString:@"VisualElement"` 模糊匹配。若未来系统改名，匹配失败也不会崩，只是毛玻璃下面会透出原生轨道颜色。
2. **不支持自定义 thumb 图片**。App 若设置了 `thumbImage` / `onImage`，会被玻璃层覆盖。
3. **极端小尺寸**。若 App 把开关缩到 20pt 以下，圆角与 thumb 比例会失真。
4. 轻量版不读取原插件的任何配置键（`LiquidifySwitchEnabled` 等），装上即全局生效。

---

## 后续升级到 Metal 版

资产包里的 `metal/NativeGlass27.metal`（52 KB）是完整可编译源码，接口清单里 `LGLiquidGlassView : MTKView`、`LGLiquidGlassRenderer`、`LGBackdropView`、`LGZeroCopyBridge`、`LGLiquidLensView` 的 ivar 也齐全。升级路径：

1. 新建 `LGSwitchMetalView : MTKView`，按 `NativeGlass27.metal` 的 `LG27GlassBackgroundUniforms` 结构体在 ObjC 侧建同名 struct（注意内存布局必须逐字段对齐）
2. 用 `_UICABackdropLayer` 或 `CARenderer` 截取开关背后的内容作为输入纹理
3. `LGSwitchGlassView` 里的毛玻璃层替换为 `LGSwitchMetalView`
4. thumb 的放大镜用第二个 render pass 做 UV 变形（对应 `LGLiquidLensView`）

---

## 免责声明

本工程仅用于个人学习与自用美化，不含原插件的任何二进制代码或授权逻辑，也不绕过其授权验证。原插件为付费作品，若需完整体验请购买正版。
