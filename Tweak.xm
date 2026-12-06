#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <dispatch/dispatch.h>
#import "LGSwitchGlassView.h"

// 关联对象键：记录玻璃层与宿主控件
static const void *kLGSwitchGlassViewKey = &kLGSwitchGlassViewKey;
static const void *kLGHostControlKey = &kLGHostControlKey;

// ============================================================
// 调试开关：设为 1 时仅在「设置」App 内生效，方便先验证效果；
// 确认没问题后改为 0 重新编译，即可在全部 App 中生效。
// ============================================================
#define LG_DEBUG_ONLY_SETTINGS 0

/// 只接管标准尺寸（约 51x31）的开关。
/// 系统自身也大量使用 UISwitch（锁定屏幕、SOS、内置 App 内部开关等），
/// 外观或缩放异常的开关如果被隐藏原生视觉会直接“消失”，所以按尺寸过滤。
static BOOL LGSizeEligible(CGRect bounds) {
    CGFloat w = CGRectGetWidth(bounds), h = CGRectGetHeight(bounds);
    if (w < 30.0 || w > 70.0 || h < 18.0 || h > 42.0) {
        return NO;
    }
    CGFloat ratio = w / h;
    return ratio > 1.35 && ratio < 2.05;
}

static BOOL LGProcessAllowed(void) {
#if LG_DEBUG_ONLY_SETTINGS
    NSString *bundleID = [NSBundle mainBundle].bundleIdentifier;
    return [bundleID isEqualToString:@"com.apple.Preferences"];
#else
    return YES;
#endif
}

/// 检测原版 Liquidify 是否在同一进程内（避免两层玻璃叠加）
static BOOL LGConflictDetected(void) {
    static BOOL conflict = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        conflict = (NSClassFromString(@"LGLiquidGlassSwitch") != nil);
    });
    return conflict;
}

static BOOL LGShouldInstall(void) {
    return LGProcessAllowed() && !LGConflictDetected();
}

static void LGRetryInstall(UISwitch *sw, NSInteger attempt);

#pragma mark - 隐藏 UISwitch 原生视觉

/// iOS 17/18 的 UISwitch 内部视觉由 _UISwitchModernVisualElement 承载。
/// 玻璃层不能挂在 UISwitch 内部：UISwitch 自己实现触摸处理并会覆盖子视图，
/// 所以玻璃层挂在父视图上，这里只隐藏原生轨道与 thumb。
static void LGHideNativeVisuals(UISwitch *sw) {
    if (!sw) {
        return;
    }
    for (UIView *subview in sw.subviews) {
        NSString *className = NSStringFromClass(subview.class);
        if ([className containsString:@"VisualElement"] ||
            [className containsString:@"Track"] ||
            [className containsString:@"Thumb"] ||
            [className containsString:@"Knob"]) {
            subview.hidden = YES;
        }
    }
}

#pragma mark - 安装玻璃层

static void LGInstallGlassOnSwitch(UISwitch *sw) {
    if (!sw) {
        return;
    }

    UIView *container = sw.superview;
    LGSwitchGlassView *existing = objc_getAssociatedObject(sw, kLGSwitchGlassViewKey);

    if (!existing) {
        // 尺寸不符、无父视图或 Auto Layout 未完成时延后安装
        if (!LGSizeEligible(sw.bounds)) {
            return;
        }
        if (!container || CGRectGetWidth(sw.bounds) < 1.0 || CGRectGetHeight(sw.bounds) < 1.0) {
            LGRetryInstall(sw, 0);
            return;
        }
        if (objc_getAssociatedObject(sw, kLGHostControlKey)) {
            return;
        }

        LGHideNativeVisuals(sw);

        // 外层宿主：盖住开关并接收触摸，自身子视图不参与命中测试，
        // 玻璃层绘制在宿主内，交互由玻璃层手势完成。
        UIControl *host = [[UIControl alloc] initWithFrame:sw.frame];
        host.backgroundColor = [UIColor clearColor];
        host.opaque = NO;
        host.clipsToBounds = NO;

        LGSwitchGlassView *glass = [[LGSwitchGlassView alloc] initWithHostSwitch:sw];
        glass.frame = host.bounds;
        glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        glass.accessibilityIdentifier = @"liquidswitch.glass";
        [host addSubview:glass];

        objc_setAssociatedObject(sw, kLGSwitchGlassViewKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(sw, kLGHostControlKey, host, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [container insertSubview:host aboveSubview:sw];
        return;
    }

    // 已安装：尺寸异常时卸载恢复原生外观，否则跟随位置并同步状态
    if (!LGSizeEligible(sw.bounds)) {
        UIControl *host = objc_getAssociatedObject(sw, kLGHostControlKey);
        [host removeFromSuperview];
        objc_setAssociatedObject(sw, kLGHostControlKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(sw, kLGSwitchGlassViewKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }

    UIView *host = objc_getAssociatedObject(sw, kLGHostControlKey);
    if (host && container && host.superview != container) {
        [container insertSubview:host aboveSubview:sw];
    }
    host.frame = sw.frame;
    if (!CGRectEqualToRect(existing.bounds, sw.bounds)) {
        existing.bounds = sw.bounds;
    }
    [existing setNeedsLayout];
    [existing syncFromHostAnimated:NO];
    LGHideNativeVisuals(sw);
}

static void LGRetryInstall(UISwitch *sw, NSInteger attempt) {
    if (attempt > 5) {
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (objc_getAssociatedObject(sw, kLGSwitchGlassViewKey)) {
            return;
        }
        UIView *container = sw.superview;
        if (!container || sw.window == nil || !LGSizeEligible(sw.bounds)) {
            LGRetryInstall(sw, attempt + 1);
        } else {
            LGInstallGlassOnSwitch(sw);
        }
    });
}

#pragma mark - Hook

%hook UISwitch

- (void)didMoveToWindow {
    %orig;
    if (self.window != nil && LGShouldInstall()) {
        LGInstallGlassOnSwitch(self);
    }
}

- (void)layoutSubviews {
    %orig;
    LGSwitchGlassView *glass = objc_getAssociatedObject(self, kLGSwitchGlassViewKey);
    if (!glass) {
        if (self.window != nil && LGShouldInstall()) {
            LGInstallGlassOnSwitch(self);
        }
    } else {
        // 系统在 setOn:animated: 等时机可能重建内部视图，这里补一刀并保持玻璃层位置
        LGHideNativeVisuals(self);
        LGInstallGlassOnSwitch(self);
    }
}

%end
