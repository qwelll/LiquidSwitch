#import "LGStub.h"
#import "LGSwitchGlassView.h"

void free(void *ptr);

static const void *kLGSwitchGlassViewKey = &kLGSwitchGlassViewKey;

// ============================================================
// 调试开关：设为 1 时仅在「设置」App 内生效
// ============================================================
#define LG_DEBUG_ONLY_SETTINGS 0

static BOOL LGProcessAllowed(void) {
#if LG_DEBUG_ONLY_SETTINGS
    NSString *bundleID = [NSBundle mainBundle].bundleIdentifier;
    return [bundleID isEqualToString:@"com.apple.Preferences"];
#else
    return YES;
#endif
}

/// 检测原版 Liquidify 是否在同一进程内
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

#pragma mark - 隐藏原生视觉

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

    LGSwitchGlassView *existing = objc_getAssociatedObject(sw, kLGSwitchGlassViewKey);
    if (existing) {
        if (!CGRectEqualToRect(existing.frame, sw.bounds)) {
            existing.frame = sw.bounds;
        }
        [existing setNeedsLayout];
        [existing syncFromHostAnimated:NO];
        LGHideNativeVisuals(sw);
        return;
    }

    if (CGRectGetWidth(sw.bounds) < 1.0 || CGRectGetHeight(sw.bounds) < 1.0) {
        LGRetryInstall(sw, 0);
        return;
    }

    LGHideNativeVisuals(sw);

    LGSwitchGlassView *glass = [[LGSwitchGlassView alloc] initWithHostSwitch:sw];
    glass.frame = sw.bounds;
    glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    glass.accessibilityIdentifier = @"liquidswitch.glass";
    [sw addSubview:glass];

    objc_setAssociatedObject(sw, kLGSwitchGlassViewKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void LGRetryInstall(UISwitch *sw, NSInteger attempt) {
    if (attempt > 5) {
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (objc_getAssociatedObject(sw, kLGSwitchGlassViewKey)) {
            return;
        }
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
    if (methods) {
        free(methods);
    }
    return owns;
}

/// 安全交换：若原方法来自父类，先复制到当前类，避免污染父类
static void LGSafeExchange(Class cls, SEL originalSel, SEL replacementSel) {
    Method original = class_getInstanceMethod(cls, originalSel);
    Method replacement = class_getInstanceMethod(cls, replacementSel);
    if (!original || !replacement) {
        return;
    }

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

@interface UISwitch (LiquidSwitchHook)
- (void)lg_didMoveToWindow;
- (void)lg_layoutSubviews;
@end

@implementation UISwitch (LiquidSwitchHook)

- (void)lg_didMoveToWindow {
    // 交换后，这句实际调用系统原实现
    [self lg_didMoveToWindow];
    if (self.window != nil && LGShouldInstall()) {
        LGInstallGlassOnSwitch(self);
    }
}

- (void)lg_layoutSubviews {
    [self lg_layoutSubviews];

    LGSwitchGlassView *glass = objc_getAssociatedObject(self, kLGSwitchGlassViewKey);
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
    }
}

@end

__attribute__((constructor))
static void LiquidSwitchInitialize(void) {
    Class cls = objc_getClass("UISwitch");
    if (!cls) {
        return;
    }
    LGSafeExchange(cls, @selector(didMoveToWindow), @selector(lg_didMoveToWindow));
    LGSafeExchange(cls, @selector(layoutSubviews), @selector(lg_layoutSubviews));
}
