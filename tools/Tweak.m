//
//  Tweak.m
//  LiquidSwitch 标准版 —— Linux 交叉编译用的纯 ObjC 入口
//
//  与 Tweak.xm 逻辑等价，只是把 Logos 的 %hook 换成手写 method swizzling，
//  这样在 Linux 上不需要 Logos 预处理器也能编译。
//

#import "LGStub.h"
#import "LGSwitchGlassView.h"
#import "LGGlassRenderer.h"

static const void *kLGSwitchGlassKey = &kLGSwitchGlassKey;

// ============================================================
// 调试开关：设为 1 时仅在「设置」App 内生效
// ============================================================
#define LG_DEBUG_ONLY_SETTINGS 0

#pragma mark - 环境判断

static BOOL LGConflictDetected(void) {
    static BOOL conflict = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        conflict = (NSClassFromString(@"LGLiquidGlassSwitch") != nil);
    });
    return conflict;
}

static BOOL LGShouldInstall(void) {
#if LG_DEBUG_ONLY_SETTINGS
    NSString *bundleID = [NSBundle mainBundle].bundleIdentifier;
    return [bundleID isEqualToString:@"com.apple.Preferences"];
#else
    return YES;
#endif
}

#pragma mark - 隐藏原生视觉

static BOOL LGIsNativeSwitchVisual(UIView *view) {
    NSString *name = NSStringFromClass(view.class);
    if (!name) return NO;
    if ([name containsString:@"VisualElement"]) return YES;
    if ([name containsString:@"Track"]) return YES;
    if ([name containsString:@"Thumb"]) return YES;
    if ([name containsString:@"Knob"]) return YES;
    if ([name containsString:@"InternalView"]) return YES;
    return NO;
}

static void LGHideNativeVisuals(UISwitch *sw) {
    if (!sw) return;
    for (UIView *subview in sw.subviews) {
        if ([subview isKindOfClass:[LGSwitchGlassView class]]) continue;
        if (LGIsNativeSwitchVisual(subview)) {
            if (!subview.hidden) subview.hidden = YES;
        }
    }
}

#pragma mark - 安装玻璃层

static void LGRetryInstall(UISwitch *sw, NSInteger attempt);

static void LGInstallGlassOnSwitch(UISwitch *sw) {
    if (!sw) return;
    if (objc_getAssociatedObject(sw, kLGSwitchGlassKey)) return;
    if (!LGShouldInstall()) return;
    if (LGConflictDetected()) return;

    if (CGRectGetWidth(sw.bounds) < 1.0 || CGRectGetHeight(sw.bounds) < 1.0) {
        LGRetryInstall(sw, 0);
        return;
    }

    LGHideNativeVisuals(sw);

    LGSwitchGlassView *glass = [[LGSwitchGlassView alloc] initWithHostSwitch:sw];
    glass.frame = sw.bounds;
    glass.accessibilityIdentifier = @"liquidswitch.glass";
    [sw addSubview:glass];

    objc_setAssociatedObject(sw, kLGSwitchGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void LGRetryInstall(UISwitch *sw, NSInteger attempt) {
    if (attempt > 5) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (objc_getAssociatedObject(sw, kLGSwitchGlassKey)) return;
        if (CGRectGetWidth(sw.bounds) < 1.0 || CGRectGetHeight(sw.bounds) < 1.0) {
            LGRetryInstall(sw, attempt + 1);
        } else {
            LGInstallGlassOnSwitch(sw);
        }
    });
}

#pragma mark - Swizzling

static BOOL LGClassOwnsMethod(Class cls, SEL sel) {
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    BOOL owns = NO;
    for (unsigned int i = 0; i < count; i++) {
        if (method_getName(methods[i]) == sel) {
            owns = YES;
            break;
        }
    }
    if (methods) free(methods);
    return owns;
}

static void LGSafeExchange(Class cls, SEL originalSel, SEL replacementSel) {
    if (!cls) return;
    Method original = class_getInstanceMethod(cls, originalSel);
    Method replacement = class_getInstanceMethod(cls, replacementSel);
    if (!original || !replacement) return;

    if (!LGClassOwnsMethod(cls, originalSel)) {
        class_addMethod(cls,
                        originalSel,
                        method_getImplementation(original),
                        method_getTypeEncoding(original));
        original = class_getInstanceMethod(cls, originalSel);
    }
    if (original && replacement) {
        method_exchangeImplementations(original, replacement);
    }
}

#pragma mark - UISwitch Hook

@interface UISwitch (LiquidSwitchHook)
- (void)lg_didMoveToWindow;
- (void)lg_layoutSubviews;
- (void)lg_setOn:(BOOL)on animated:(BOOL)animated;
- (void)lg_setOnTintColor:(UIColor *)color;
- (void)lg_setThumbTintColor:(UIColor *)color;
- (void)lg_setEnabled:(BOOL)enabled;
@end

@implementation UISwitch (LiquidSwitchHook)

- (void)lg_didMoveToWindow {
    [self lg_didMoveToWindow];
    if (self.window != nil && LGShouldInstall()) {
        LGInstallGlassOnSwitch(self);
    }
}

- (void)lg_layoutSubviews {
    [self lg_layoutSubviews];

    LGSwitchGlassView *glass = objc_getAssociatedObject(self, kLGSwitchGlassKey);
    if (!glass) {
        if (self.window != nil && LGShouldInstall()) {
            LGInstallGlassOnSwitch(self);
        }
    } else {
        LGHideNativeVisuals(self);

        if (glass.superview != self) {
            [self addSubview:glass];
        } else if (self.subviews.lastObject != glass) {
            [self bringSubviewToFront:glass];
        }
        [glass layoutGlass];
    }
}

- (void)lg_setOn:(BOOL)on animated:(BOOL)animated {
    [self lg_setOn:on animated:animated];

    LGSwitchGlassView *glass = objc_getAssociatedObject(self, kLGSwitchGlassKey);
    [glass syncFromHostAnimated:animated];
}

- (void)lg_setOnTintColor:(UIColor *)color {
    [self lg_setOnTintColor:color];

    LGSwitchGlassView *glass = objc_getAssociatedObject(self, kLGSwitchGlassKey);
    [glass syncFromHostAnimated:NO];
}

- (void)lg_setThumbTintColor:(UIColor *)color {
    [self lg_setThumbTintColor:color];

    LGSwitchGlassView *glass = objc_getAssociatedObject(self, kLGSwitchGlassKey);
    [glass syncFromHostAnimated:NO];
}

- (void)lg_setEnabled:(BOOL)enabled {
    [self lg_setEnabled:enabled];

    LGSwitchGlassView *glass = objc_getAssociatedObject(self, kLGSwitchGlassKey);
    [glass syncFromHostAnimated:NO];
}

@end

#pragma mark - UIScrollView Hook

static void LGThrottledRefresh(void) {
    static CFTimeInterval lastRefresh = 0.0;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - lastRefresh < 0.08) return;
    lastRefresh = now;
    [LGSwitchGlassView refreshAllGlassViews];
}

@interface UIScrollView (LiquidSwitchHook)
- (void)lg_setContentOffset:(CGPoint)contentOffset;
- (void)lg_setContentOffset:(CGPoint)contentOffset animated:(BOOL)animated;
@end

@implementation UIScrollView (LiquidSwitchHook)

- (void)lg_setContentOffset:(CGPoint)contentOffset {
    [self lg_setContentOffset:contentOffset];
    LGThrottledRefresh();
}

- (void)lg_setContentOffset:(CGPoint)contentOffset animated:(BOOL)animated {
    [self lg_setContentOffset:contentOffset animated:animated];
    LGThrottledRefresh();
}

@end

#pragma mark - 入口

__attribute__((constructor))
static void LiquidSwitchInitialize(void) {
    Class switchClass = objc_getClass("UISwitch");
    if (switchClass) {
        LGSafeExchange(switchClass, @selector(didMoveToWindow), @selector(lg_didMoveToWindow));
        LGSafeExchange(switchClass, @selector(layoutSubviews), @selector(lg_layoutSubviews));
        LGSafeExchange(switchClass, @selector(setOn:animated:), @selector(lg_setOn:animated:));
        LGSafeExchange(switchClass, @selector(setOnTintColor:), @selector(lg_setOnTintColor:));
        LGSafeExchange(switchClass, @selector(setThumbTintColor:), @selector(lg_setThumbTintColor:));
        LGSafeExchange(switchClass, @selector(setEnabled:), @selector(lg_setEnabled:));
    }

    Class scrollClass = objc_getClass("UIScrollView");
    if (scrollClass) {
        LGSafeExchange(scrollClass, @selector(setContentOffset:), @selector(lg_setContentOffset:));
        LGSafeExchange(scrollClass,
                       @selector(setContentOffset:animated:),
                       @selector(lg_setContentOffset:animated:));
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (!LGShouldInstall()) return;
        if (LGConflictDetected()) return;
        [[LGGlassRenderer sharedRenderer] prepareWithCompletion:nil];
    });
}
