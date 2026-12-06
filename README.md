# LiquidSwitch — 独立液态玻璃开关（标准版）

从 `88液态玻璃插件（Liquidify）` 中把「液态开关」这一个功能独立出来，不依赖原插件，也不需要授权模块。

**关于来源**：本工程不是从原版二进制里"提取"的代码。原始资产包 `liquidify_assets` 由 radare2 静态分析生成，只包含 Metal 着色器明文、JSON 参数配方和 ObjC 接口清单，**没有函数体实现**。因此本工程是依据接口语义**重新实现**的，渲染管线为独立手写，未复用原版反汇编。

---

## 标准版做了什么

| 能力 | 轻量版 | 标准版 |
|---|---|---|
| 轨道玻璃 | `UIVisualEffectView` 系统毛玻璃 | Metal 自绘，SDF 距离场 |
| 边缘折射 | ✕ | ✓ 按法线方向位移采样背景，边缘最强 |
| 色散（棱镜） | ✕ | ✓ RGB 三通道不同偏移 |
| 菲涅尔高光 | 渐变模拟 | ✓ 按边缘权重计算 |
| 超椭圆圆角 | ✕ | ✓ 圆角矩形与超椭圆混合 |
| 背景捕获 | 系统毛玻璃自动 | 窗口快照 + 降采样纹理 |
| 拇指投影 | `CALayer.shadow` | shader 内基于 SDF 的指数衰减 |
| 拖动跟手 | ✓ | ✓ 并额外放大 1.11 倍 |
| 弹簧回弹 | `UIView` 弹簧动画 | 自行积分的物理弹簧（可调刚度/阻尼） |

---

## 技术架构

```
UISwitch
 └── LGSwitchGlassView (UIControl, 覆盖层，接管触摸)
      ├── CAMetalLayer          ← 渲染目标，每帧一个 drawable
      ├── 触摸状态机             ← 点击/拖动/甩动/回弹
      └── CADisplayLink         ← 仅在动画期间运行，静止时 0 开销

LGGlassRenderer (全局单例)
 ├── MTLDevice / MTLCommandQueue       共享
 ├── MTLRenderPipelineState            运行时编译的 MSL
 ├── MTLSamplerState
 └── textureFromImage:                 窗口快照 → MTLTexture

LGGlassBackdrop (全局单例)
 ├── 弱引用登记所有玻璃层
 ├── 截图时临时隐藏它们，避免自我采样
 └── 一张纹理供全部开关复用（UV 各自偏移）

LGGlassCapture
 └── 整窗 drawViewHierarchyInRect → 降采样到约 1/3
```

### 渲染管线（单 pass，无中间纹理）

1. **SDF**：`lg_sd_round_box` 与 `lg_sd_squircle` 按 0.72 混合，得到接近 iOS 连续曲率的圆角
2. **法线**：有限差分求梯度，用于折射方向
3. **折射**：`offset = -normal * edgeWeight² * refraction`，边缘权重在中心为 0
4. **色散**：R/G/B 三通道分别用 `offset * (1±aberration)` 采样
5. **染色**：`mix(refracted, tint, tintAlpha)`，关闭态偏灰、开启态透强调色
6. **高光**：顶部关键光带 + 左上方球面镜面 + 菲涅尔边缘亮圈
7. **阴影**：`exp(-max(distance,0)/blur)`，按预乘 alpha 与底层合成
8. **输出**：预乘 alpha，混合模式 `One / OneMinusSourceAlpha`

### 为什么在运行时编译着色器

MSL 源码以 C 字符串内嵌在 `LGGlassShaders.h`，设备上调用 `-newLibraryWithSource:options:error:` 编译。

好处：**不需要 Xcode 的 `metal` 工具链**，Linux 也能完整构建整个 deb（本工程的产物就是这么来的）。首次编译约 200–500 ms，已在启动后空闲时预热，并把管线状态常驻内存。

---

## 目录结构

```
LiquidSwitch/
├── Makefile                       # Theos 构建配置
├── control                        # deb 元信息
├── LiquidSwitch.plist             # 注入配置（UIKit，全局生效）
├── Tweak.xm                       # Logos 注入入口（Mac + Theos 用）
├── LGSwitchGlassView.h/.m         # 开关视图：交互 + 动画 + 渲染驱动
├── LGGlassRenderer.h/.m           # Metal 设备/管线/纹理
├── LGGlassShaders.h               # 内嵌 MSL 源码
├── LGGlassBackdrop.h/.m           # 共享背景纹理与截图调度
├── LGGlassCapture.h/.m            # 窗口快照
├── tools/
│   ├── build-linux.sh             # Linux 一键交叉编译
│   ├── LGStub.h                   # 最小 UIKit/Foundation 声明 stubs
│   ├── LGMetalStub.h              # 最小 Metal 声明 stubs
│   └── Tweak.m                    # Tweak.xm 的纯 ObjC 等价版本
└── .github/workflows/build.yml    # 无 Mac 时云端编译
```

---

## 编译

### 方式一：Linux 直接出包（无需 Mac）

已在 Ubuntu 22.04 + clang 15 验证：

```bash
bash tools/build-linux.sh
# 产物: dist/LiquidSwitch_1.0.0_iphoneos-arm64.deb  (rootless)
#       dist/LiquidSwitch_1.0.0_iphoneos-arm.deb    (rootful)
```

依赖：`clang`、`lld`（提供 `ld64.lld`）、`dpkg-deb`。

### 方式二：Mac + Theos

```bash
export THEOS=~/theos
make package THEOS_PACKAGE_SCHEME=rootless FINALPACKAGE=1   # rootless
make package FINALPACKAGE=1                                 # rootful
```

### 方式三：GitHub Actions

把目录推到 GitHub，`Actions` 会自动编出两个架构的 deb。

---

## 安装

```bash
# rootless（Dopamine / palera1n rootless 等）
dpkg -i LiquidSwitch_1.0.0_iphoneos-arm64.deb

# rootful（checkra1n / unc0ver 等）
dpkg -i LiquidSwitch_1.0.0_iphoneos-arm.deb
```

安装后**注销桌面**（respawn SpringBoard）生效。卸载：

```bash
dpkg -r com.liquidswitch.tweak
```

---

## 验证清单

装上后按顺序测：

1. 打开「设置」任意带开关的页面 —— 轨道应是半透明玻璃，能看到背后内容的模糊折射
2. 关闭态：中性灰玻璃 + 白色拇指，顶部有一条高光带
3. 点击切换 —— 拇指弹簧滑到另一端，轨道渐变为强调色（默认系统绿）
4. 按住拇指左右拖动 —— 拇指放大、跟手移动，拖出边界时有阻尼（拉不动的手感）
5. 拖过中点 —— 一次轻触感反馈
6. 松手 —— 过半切换、未过半弹回；快速甩动可按速度跨越阈值
7. 开关的实际功能正常（例如飞行模式真的会切换）
8. 滚动页面 —— 玻璃背景跟随刷新，不应有明显掉帧
9. 外部代码控制（如「还原」按钮批量关开关）—— 玻璃层同步动画

---

## 可调参数

全部集中在 `LGSwitchGlassView.m` 顶部：

```objc
static const CGFloat kLGSpringStiffness   = 340.0;  // 弹簧刚度，越大越快
static const CGFloat kLGSpringDamping     = 26.0;   // 阻尼，临界值 ≈ 36.9
static const CGFloat kLGThumbPaddingRatio = 0.055;  // 拇指与轨道间隙
static const CGFloat kLGDragOvershoot     = 0.42;   // 拖出边界的阻尼
static const float kLGRefraction   = 5.0f;   // 折射强度（点）
static const float kLGAberration   = 0.055f; // 色散强度
static const float kLGFresnel      = 0.55f;  // 菲涅尔强度
static const float kLGRim          = 0.70f;  // 描边强度
static const float kLGShadowBlur   = 2.2f;   // 阴影模糊
static const float kLGHighlightAmt = 0.60f;  // 高光强度
static const float kLGEdgeWidth    = 5.5f;   // 折射带宽度（点）
```

调完若用 Linux 构建，直接重跑 `bash tools/build-linux.sh`。

---

## 已知限制

| 项 | 说明 |
|---|---|
| 背景是快照 | 玻璃背后是最近一次截取的窗口画面，滚动时靠 UV 跟随 + 停止后重截近似。视频、游戏等高频变化内容上会有滞后感 |
| 不支持透视自身 | 截图时所有玻璃层会被临时隐藏，因此看不到"开关映在另一个开关上"的效果 |
| 着色器运行时编译 | 首次约 200–500 ms，已预热；极老设备可能更慢 |
| 未实现 thumb 放大镜 | 原版 `LGLiquidLensView` 会在拖动时放大拇指下方的内容，本版只做尺寸放大 |
| 未做边缘力度分级触觉 | 只在跨中点触发一次 `UIImpactFeedbackGenerator` |
| 需 iOS 15+ | 依赖 `CAMetalLayer` + Metal，`control` 里已声明 `firmware (>= 15.0)` |

---

## 冲突与卸载

- 若设备已装原版 **Liquidify**，本插件检测到 `LGLiquidGlassSwitch` 类会自动跳过，不会叠两层玻璃。想用本插件请先卸载原版，或在原版设置里关掉「开关」。
- 与其他修改 `UISwitch` 外观的插件（开关主题类）互斥。
- 卸载后系统开关立即恢复原生外观，无残留文件。

---

## 调试技巧

**只在「设置」App 内生效**（避免全局翻车）：

```objc
// Tweak.xm 与 tools/Tweak.m 各有一份
#define LG_DEBUG_ONLY_SETTINGS 1
```

改完重新编译，先只在设置里验证效果，确认后再改回 `0`。

**看日志**：

```bash
idevicesyslog | grep -i liquidswitch
```

着色器编译失败、Metal 设备不可用都会打日志。
