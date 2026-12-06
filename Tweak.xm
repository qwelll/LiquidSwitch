//
//  Tweak.xm
//  LiquidSwitch 标准版 —— 注入入口
//
//  做法：在 UISwitch 上方覆盖一层 LGSwitchGlassView，完全接管触摸与绘制，
//  同时把系统自带的轨道/拇指隐藏。状态始终回写到 UISwitch 本体，
//  所以外部通过 .on / setOn:animated: 读写、以及 valueChanged 事件全部照常工作。
//
//  玻璃层不挂在 UISwitch 内部：UISwitch 自己实现触摸处理并会覆盖子视图，
//  这里挂在父视图的透明宿主 UIControl 上，宿主只负责接收事件。
//

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

#import "LGSwitchGlassView.h"
#import "LGGlassRenderer.h"

// ============================================================
// 调试开关：置 1 后只在「设置」App 内生效，方便先小范围验证
// ============================================================
#define LG_DEBUG_ONLY_SETTINGS 0

static const void *kLGSwitchGlassKey = &kLGSwitchGlassKey;
static const void *kLGHostControlKey = &kLGHostControlKey;

#pragma mark - 环境判断

// 检测是否已安装原版 Liquidify。两者都 hook UISwitch，
// 同时启用会叠加两层玻璃，这里主动让位。
static BOOL LGConflictDetected(void) {
    static BOOL checked = NO;
    static BOOL detected = NO;
    if (!checked) {
        checked = YES;
        detected = (NSClassFromString(@"LGLiquidGlassSwitch") != nil);
    }
    return detected;
}

static BOOL LGShouldInstall(void) {
#if LG_DEBUG_ONLY_SETTINGS
    NSString *bundleID = [NSBundle mainBundle].bundleIdentifier;
    return [bundleID isEqualToString:@"com.apple.Preferences"];
#else
    return YES;
#endif
}

// 只接管标准尺寸（约 51x31）的开关。系统组件、锁定屏幕等使用的非常规尺寸开关
// 隐藏原生视觉后会直接“消失”，所以按尺寸过滤。
static BOOL LGSizeEligible(CGRect bounds) {
    CGFloat w = CGRectGetWidth(bounds), h = CGRectGetHeight(bounds);
    if (w < 30.0 || w > 70.0 || h < 18.0 || h > 42.0) return NO;
    CGFloat ratio = w / h;
    return ratio > 1.35 && ratio < 2.05;
}

#pragma mark - 安装

// 系统开关内部只有少数几个绘制视图，按类名精确匹配比全量隐藏更安全
static BOOL LGIsNativeSwitchVisual(UIView *view) {
    if ([view isKindOfClass:[LGSwitchGlassView class]]) return NO;
    NSString *name = NSStringFromClass(view.class);
    if (!name) return NO;
    if ([name containsString:@"VisualElement"]) return YES;
    if ([name containsString:@"Track"]) return YES;
    if ([name containsString:@"Thumb"]) return YES;
    if ([name containsString:@"Knob"]) return YES;
    if ([name containsString:@"InternalView"]) return YES;
    return NO;
}

// 隐藏系统自带的轨道与拇指，只留下我们的玻璃层
static void LGHideNativeVisuals(UISwitch *sw) {
    for (UIView *subview in sw.subviews) {
        if ([subview isKindOfClass:[LGSwitchGlassView class]]) continue;
        if (LGIsNativeSwitchVisual(subview) && !subview.hidden) {
            subview.hidden = YES;
        }
    }
}

static void LGInstallGlassOnSwitch(UISwitch *sw) {
    if (!sw) return;
    if (!LGShouldInstall()) return;
    if (LGConflictDetected()) return;
    if (sw.bounds.size.width < 1.0 || sw.bounds.size.height < 1.0) return;

    UIView *container = sw.superview;
    LGSwitchGlassView *existing = objc_getAssociatedObject(sw, kLGSwitchGlassKey);

    if (!existing) {
        if (!LGSizeEligible(sw.bounds)) return;
        if (!container) return;
        if (objc_getAssociatedObject(sw, kLGHostControlKey)) return;

        UIControl *host = [[UIControl alloc] initWithFrame:sw.frame];
        host.backgroundColor = [UIColor clearColor];
        host.opaque = NO;
        host.clipsToBounds = NO;

        LGSwitchGlassView *glass = [[LGSwitchGlassView alloc] initWithHostSwitch:sw];
        glass.frame = host.bounds;
        glass.accessibilityIdentifier = @"liquidswitch.glass";
        [host addSubview:glass];

        objc_setAssociatedObject(sw, kLGSwitchGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(sw, kLGHostControlKey, host, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [container insertSubview:host aboveSubview:sw];

        LGHideNativeVisuals(sw);
        return;
    }

    // 尺寸异常（系统复用到别的用途）：卸载，恢复原生外观
    if (!LGSizeEligible(sw.bounds)) {
        UIControl *host = objc_getAssociatedObject(sw, kLGHostControlKey);
        [host removeFromSuperview];
        objc_setAssociatedObject(sw, kLGHostControlKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(sw, kLGSwitchGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        for (UIView *subview in sw.subviews) {
            if (LGIsNativeSwitchVisual(subview)) subview.hidden = NO;
        }
        return;
    }

    UIControl *host = objc_getAssociatedObject(sw, kLGHostControlKey);
    if (host) {
        if (container && host.superview != container) {
            [container insertSubview:host aboveSubview:sw];
        }
        [host setNeedsLayout];
        [host layoutIfNeeded];
        host.frame = sw.frame;
        existing.frame = host.bounds;
    }
    if (!CGRectEqualToRect(existing.bounds, sw.bounds)) {
        existing.bounds = sw.bounds;
        [existing layoutGlass];
    }
}

#pragma mark - Hook

%hook UISwitch

- (void)didMoveToWindow {
    %orig;
    if (self.window) {
        LGInstallGlassOnSwitch(self);
    }
}

- (void)layoutSubviews {
    %orig;
    LGInstallGlassOnSwitch(self);
}

- (void)setOn:(BOOL)on animated:(BOOL)animated {
    %orig;
    LGSwitchGlassView *glass = objc_getAssociatedObject(self, kLGSwitchGlassKey);
    [glass syncFromHostAnimated:animated];
}

- (void)setOnTintColor:(UIColor *)color {
    %orig;
    LGSwitchGlassView *glass = objc_getAssociatedObject(self, kLGSwitchGlassKey);
    [glass syncFromHostAnimated:NO];
}

- (void)setThumbTintColor:(UIColor *)color {
    %orig;
    LGSwitchGlassView *glass = objc_getAssociatedObject(self, kLGSwitchGlassKey);
    [glass syncFromHostAnimated:NO];
}

- (void)setEnabled:(BOOL)enabled {
    %orig;
    LGSwitchGlassView *glass = objc_getAssociatedObject(self, kLGSwitchGlassKey);
    [glass syncFromHostAnimated:NO];
}

%end

#pragma mark - 滚动跟随

// 背景是一张静态快照，页面滚动后需要重新取景。
// 节流到约 12 次/秒，避免滚动时 GPU 被打满。
static void LGThrottledRefresh(void) {
    static CFTimeInterval lastRefresh = 0.0;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - lastRefresh < 0.08) return;
    lastRefresh = now;
    [LGSwitchGlassView refreshAllGlassViews];
}

%hook UIScrollView

- (void)setContentOffset:(CGPoint)contentOffset {
    %orig;
    LGThrottledRefresh();
}

- (void)setContentOffset:(CGPoint)contentOffset animated:(BOOL)animated {
    %orig;
    LGThrottledRefresh();
}

%end

#pragma mark - 预热

%ctor {
    @autoreleasepool {
        // 延迟预热金属管线：着色器首次编译约 200~500ms，
        // 放在启动后空闲时段完成，避免用户第一次看到开关时掉帧。
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            if (!LGShouldInstall()) return;
            if (LGConflictDetected()) return;
            [[LGGlassRenderer sharedRenderer] prepareWithCompletion:nil];
        });
    }
}
