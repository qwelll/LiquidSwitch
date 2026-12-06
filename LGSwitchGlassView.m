//
//  LGSwitchGlassView.m
//  LiquidSwitch 标准版 —— 液态玻璃开关视图实现
//

#import "LGSwitchGlassView.h"
#import "LGGlassRenderer.h"
#import "LGGlassBackdrop.h"

#if __has_include(<QuartzCore/QuartzCore.h>)
#import <QuartzCore/QuartzCore.h>
#endif

// ============================================================
// 可调参数
// ============================================================
static const CGFloat kLGSpringStiffness   = 340.0;   // 弹簧刚度
static const CGFloat kLGSpringDamping     = 26.0;    // 弹簧阻尼（略欠阻尼，有轻微回弹）
static const CGFloat kLGThumbPaddingRatio = 0.055;   // 拇指与轨道边缘的间隙占高度比
static const CGFloat kLGDragOvershoot     = 0.42;    // 拖出边界时的阻尼系数
static const CGFloat kLGDisabledAlpha     = 0.45;    // 禁用态整体透明度
static const CGFloat kLGDragThreshold     = 3.0;     // 判定为拖动的位移阈值（点）

static const float kLGRefraction   = 5.0f;   // 折射强度（点）
static const float kLGAberration   = 0.055f; // 色散强度
static const float kLGFresnel      = 0.55f;  // 菲涅尔强度
static const float kLGRim          = 0.70f;  // 描边强度
static const float kLGShadowOffset = 2.0f;   // 阴影下偏移
static const float kLGShadowBlur   = 2.2f;   // 阴影模糊半径
static const float kLGShadowOpacity= 0.32f;  // 阴影不透明度
static const float kLGShadowSpread = 0.04f;  // 阴影扩散
static const float kLGHighlightAmt = 0.60f;  // 高光强度
static const float kLGEdgeWidth    = 5.5f;   // 边缘折射带宽度（点）

// ============================================================
// 存活实例登记（滚动时批量刷新用）
// ============================================================
static NSHashTable *LGGlassLiveViews(void) {
    static NSHashTable *table = nil;
    static NSLock *lock = nil;
    if (!lock) lock = [[NSLock alloc] init];
    [lock lock];
    if (!table) {
        table = [NSHashTable weakObjectsHashTable];
    }
    [lock unlock];
    return table;
}

// CADisplayLink 会强引用 target，直接传 self 会导致视图永不释放。
// 这里用一个弱代理做转发，target 释放后自动 invalidate。
@interface LGSwitchGlassView (LGPrivateTick)
- (void)lg_step:(CADisplayLink *)link;
@end

@interface LGDisplayLinkProxy : NSObject
@property (nonatomic, weak) id target;
+ (instancetype)proxyForTarget:(id)target;
- (void)lg_tick:(CADisplayLink *)link;
@end

@implementation LGDisplayLinkProxy
+ (instancetype)proxyForTarget:(id)target {
    LGDisplayLinkProxy *proxy = [[LGDisplayLinkProxy alloc] init];
    proxy.target = target;
    return proxy;
}
- (void)lg_tick:(CADisplayLink *)link {
    id target = self.target;
    if (!target) {
        [link invalidate];
        return;
    }
    [(LGSwitchGlassView *)target lg_step:link];
}
@end

@interface LGSwitchGlassView () <UIGestureRecognizerDelegate>

@property (nonatomic, weak, readwrite, nullable) UISwitch *hostSwitch;

@end

@implementation LGSwitchGlassView {
    id<MTLTexture> _backdropTexture;
    CGSize _backdropWindowSize;
    BOOL _metalReady;

    BOOL _on;
    CGFloat _progress;          // 当前位置 0..1（可短暂越界）
    CGFloat _targetProgress;    // 目标位置
    CGFloat _velocity;          // 弹簧速度
    CGFloat _liftAmount;        // 拇指抬起量 0..1

    BOOL _dragging;
    BOOL _dragMoved;
    BOOL _didCrossMid;
    CGFloat _dragStartProgress;
    CGPoint _dragStartPoint;
    CFTimeInterval _lastTouchTime;

    BOOL _updatingHost;
    BOOL _capturing;

    CADisplayLink *_displayLink;
    CFTimeInterval _lastFrameTime;

    UIImpactFeedbackGenerator *_haptics;

    CALayer *_fallbackTrack;
    CALayer *_fallbackThumb;

    CGRect _lastRectInWindow;
    NSInteger _backdropRefreshToken;
}

#pragma mark - 生命周期

+ (Class)layerClass {
    return [CAMetalLayer class];
}

- (instancetype)initWithHostSwitch:(UISwitch *)hostSwitch {
    self = [super initWithFrame:hostSwitch.bounds];
    if (!self) return nil;

    self.hostSwitch = hostSwitch;
    _on = hostSwitch.on;
    _progress = _on ? 1.0 : 0.0;
    _targetProgress = _progress;
    _velocity = 0.0;
    _liftAmount = 0.0;
    _lastRectInWindow = CGRectZero;

    self.userInteractionEnabled = hostSwitch.enabled;
    self.opaque = NO;
    self.backgroundColor = [UIColor clearColor];
    self.alpha = hostSwitch.enabled ? 1.0 : kLGDisabledAlpha;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.isAccessibilityElement = NO;

    _haptics = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];

    [self lg_setupFallbackLayers];
    [self lg_setupMetal];

    NSHashTable *table = LGGlassLiveViews();
    @synchronized (table) {
        [table addObject:self];
    }
    [[LGGlassBackdrop shared] registerGlassView:self];

    return self;
}

- (void)dealloc {
    [_displayLink invalidate];
    _displayLink = nil;

    NSHashTable *table = LGGlassLiveViews();
    @synchronized (table) {
        [table removeObject:self];
    }
    [[LGGlassBackdrop shared] unregisterGlassView:self];
}

#pragma mark - 初始化

- (void)lg_setupMetal {
    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    layer.opaque = NO;
    layer.framebufferOnly = YES;
    layer.allowsGroupOpacity = NO;

    __weak typeof(self) weakSelf = self;
    [[LGGlassRenderer sharedRenderer] prepareWithCompletion:^(BOOL success) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        strongSelf->_metalReady = success;
        if (!success) {
            return;
        }

        [[LGGlassRenderer sharedRenderer] configureLayer:(CAMetalLayer *)strongSelf.layer
                                               pointSize:strongSelf.bounds.size
                                                   scale:[strongSelf lg_screenScale]];

        strongSelf->_fallbackTrack.hidden = YES;
        strongSelf->_fallbackThumb.hidden = YES;

        [[LGGlassBackdrop shared] invalidate];
        [strongSelf lg_refreshBackdropForce:YES];
        [strongSelf lg_render];
    }];
}

- (void)lg_setupFallbackLayers {
    _fallbackTrack = [CALayer layer];
    _fallbackTrack.backgroundColor = [UIColor colorWithWhite:0.62 alpha:0.55].CGColor;
    [self.layer addSublayer:_fallbackTrack];

    _fallbackThumb = [CALayer layer];
    _fallbackThumb.backgroundColor = [UIColor whiteColor].CGColor;
    _fallbackThumb.shadowColor = [UIColor blackColor].CGColor;
    _fallbackThumb.shadowOpacity = 0.18f;
    _fallbackThumb.shadowRadius = 1.5f;
    _fallbackThumb.shadowOffset = CGSizeMake(0.0, 1.0);
    [self.layer addSublayer:_fallbackThumb];

    [self lg_updateFallbackLayout];
    [self lg_updateFallbackColors];
}

- (CGFloat)lg_screenScale {
    CGFloat scale = 3.0;
    UIScreen *screen = self.window.screen;
    if (screen && screen.scale > 0.1) {
        scale = screen.scale;
    }
    return MAX(scale, 1.0);
}

#pragma mark - 布局

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self lg_render];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self lg_applyGeometry];
}

- (void)layoutGlass {
    if (!self.hostSwitch) return;

    CGRect hostBounds = self.hostSwitch.bounds;
    if (!CGRectEqualToRect(self.frame, hostBounds)) {
        self.frame = hostBounds;
    }
    [self lg_applyGeometry];
}

- (void)lg_applyGeometry {
    [self lg_updateFallbackLayout];

    if (!_metalReady) return;
    if (self.bounds.size.width < 1.0 || self.bounds.size.height < 1.0) return;

    [[LGGlassRenderer sharedRenderer] configureLayer:(CAMetalLayer *)self.layer
                                           pointSize:self.bounds.size
                                               scale:[self lg_screenScale]];

    // 位置大幅变化时让共享背景失效，避免采样错位
    CGRect rectInWindow = [self convertRect:self.bounds toView:self.window];
    if (!CGRectEqualToRect(rectInWindow, _lastRectInWindow)) {
        CGFloat dx = fabs(rectInWindow.origin.x - _lastRectInWindow.origin.x);
        CGFloat dy = fabs(rectInWindow.origin.y - _lastRectInWindow.origin.y);
        if (dx > 12.0 || dy > 12.0 || _lastRectInWindow.size.width < 1.0) {
            [[LGGlassBackdrop shared] invalidate];
        }
        _lastRectInWindow = rectInWindow;
    }

    [self lg_refreshBackdropForce:NO];
    [self lg_render];
}

- (void)lg_updateFallbackLayout {
    if (_metalReady) return;

    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    if (w < 1.0 || h < 1.0) return;

    CGFloat pad = h * kLGThumbPaddingRatio;
    CGFloat radius = h * 0.5 - pad;
    CGFloat p = MIN(MAX(_progress, 0.0), 1.0);
    CGFloat cx = h * 0.5 + (w - h) * p;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fallbackTrack.frame = self.bounds;
    _fallbackTrack.cornerRadius = h * 0.5;
    _fallbackThumb.frame = CGRectMake(cx - radius, h * 0.5 - radius, radius * 2.0, radius * 2.0);
    _fallbackThumb.cornerRadius = radius;
    [CATransaction commit];
}

- (void)lg_updateFallbackColors {
    if (_metalReady) return;

    UIColor *trackColor = _on
        ? ([self.hostSwitch.onTintColor copy] ?: [UIColor colorWithRed:0.204 green:0.780 blue:0.349 alpha:1.0])
        : [UIColor colorWithWhite:0.62 alpha:0.55];

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fallbackTrack.backgroundColor = trackColor.CGColor;
    [CATransaction commit];
}

#pragma mark - 背景

- (void)lg_refreshBackdropForce:(BOOL)force {
    if (_capturing || !_metalReady) return;
    if (!self.window) return;

    if (force) {
        [[LGGlassBackdrop shared] invalidate];
    }

    CGSize windowSize = CGSizeZero;
    id<MTLTexture> texture = [[LGGlassBackdrop shared] textureForWindow:self.window
                                                          outWindowSize:&windowSize];
    if (!texture) return;

    _backdropTexture = texture;
    _backdropWindowSize = windowSize;
}

#pragma mark - 状态同步

- (void)syncFromHostAnimated:(BOOL)animated {
    UISwitch *host = self.hostSwitch;
    if (!host) return;

    self.alpha = host.enabled ? 1.0 : kLGDisabledAlpha;
    self.userInteractionEnabled = host.enabled;

    BOOL on = host.on;
    if (on != _on) {
        _on = on;
        _targetProgress = on ? 1.0 : 0.0;

        if (animated && !_dragging) {
            [self lg_startAnimation];
        } else if (!_dragging) {
            _progress = _targetProgress;
            _velocity = 0.0;
            [self lg_updateFallbackLayout];
            [self lg_render];
        }
    }

    [self lg_updateFallbackColors];
    [self lg_render];
}

- (void)lg_commitOn:(BOOL)on notify:(BOOL)notify {
    if (_on == on && fabs(_progress - (on ? 1.0 : 0.0)) < 0.001) {
        return;
    }

    _on = on;
    _targetProgress = on ? 1.0 : 0.0;

    _updatingHost = YES;
    [self.hostSwitch setOn:on animated:NO];
    _updatingHost = NO;

    if (notify) {
        [self.hostSwitch sendActionsForControlEvents:UIControlEventValueChanged];
    }

    [self lg_updateFallbackColors];
    [self lg_startAnimation];
}

#pragma mark - 触摸

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UISwitch *host = self.hostSwitch;
    if (!host || !host.enabled) {
        return;
    }

    UITouch *touch = touches.anyObject;
    if (!touch) return;

    _dragging = YES;
    _dragMoved = NO;
    _didCrossMid = NO;
    _dragStartPoint = [touch locationInView:self];
    _dragStartProgress = _progress;
    _lastTouchTime = touch.timestamp;
    _velocity = 0.0;

    [_haptics prepare];
    [self sendActionsForControlEvents:UIControlEventTouchDown];
    [self lg_startAnimation];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_dragging) return;

    UITouch *touch = touches.anyObject;
    if (!touch) return;

    CGPoint point = [touch locationInView:self];
    CGFloat dx = point.x - _dragStartPoint.x;
    if (fabs(dx) > kLGDragThreshold) {
        _dragMoved = YES;
    }

    CGFloat travel = MAX(self.bounds.size.width - self.bounds.size.height, 1.0);
    CGFloat target = _dragStartProgress + dx / travel;

    // 拖出边界时施加阻尼，产生「拉不动」的拉扯感
    if (target < 0.0) {
        target *= kLGDragOvershoot;
    } else if (target > 1.0) {
        target = 1.0 + (target - 1.0) * kLGDragOvershoot;
    }

    CGFloat previous = _progress;
    _progress = target;

    CFTimeInterval dt = touch.timestamp - _lastTouchTime;
    _lastTouchTime = touch.timestamp;
    if (dt > 0.001) {
        _velocity = (target - previous) / dt;
    }

    // 跨过中点时给一次轻触感
    if (!_didCrossMid) {
        if ((_dragStartProgress <= 0.5 && target > 0.5) ||
            (_dragStartProgress >= 0.5 && target < 0.5)) {
            _didCrossMid = YES;
            [_haptics impactOccurred];
        }
    }

    // 渲染统一由 CADisplayLink 驱动，避免触摸事件频率高于屏幕刷新造成重复绘制
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_dragging) return;
    _dragging = NO;

    // 手指停住超过 120ms 再松手，不应再按甩动处理
    UITouch *touch = touches.anyObject;
    if (touch && (touch.timestamp - _lastTouchTime) > 0.12) {
        _velocity = 0.0;
    }

    BOOL newOn;
    if (_dragMoved) {
        // 先看位置，再看速度：甩动可以跨越位置阈值
        if (_progress > 0.58) {
            newOn = YES;
        } else if (_progress < 0.42) {
            newOn = NO;
        } else if (_velocity > 1.2) {
            newOn = YES;
        } else if (_velocity < -1.2) {
            newOn = NO;
        } else {
            newOn = _on;
        }
    } else {
        newOn = !_on;
    }

    [self lg_commitOn:newOn notify:YES];
    [self sendActionsForControlEvents:UIControlEventTouchUpInside];
    [self lg_startAnimation];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_dragging) return;
    _dragging = NO;

    _targetProgress = _on ? 1.0 : 0.0;
    [self lg_startAnimation];
}

#pragma mark - 动画

- (void)lg_startAnimation {
    if (_displayLink) {
        return;
    }

    _lastFrameTime = 0.0;
    LGDisplayLinkProxy *proxy = [LGDisplayLinkProxy proxyForTarget:self];
    _displayLink = [CADisplayLink displayLinkWithTarget:proxy selector:@selector(lg_tick:)];
    [_displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)lg_stopAnimation {
    [_displayLink invalidate];
    _displayLink = nil;
    _lastFrameTime = 0.0;
}

- (void)lg_step:(CADisplayLink *)link {
    CFTimeInterval now = link.timestamp;
    CGFloat dt = (_lastFrameTime > 0.0) ? (now - _lastFrameTime) : (1.0 / 60.0);
    _lastFrameTime = now;
    dt = MIN(MAX(dt, 1.0 / 240.0), 1.0 / 30.0);

    if (!_dragging) {
        // 弹簧积分
        CGFloat force = -kLGSpringStiffness * (_progress - _targetProgress)
                      - kLGSpringDamping * _velocity;
        _velocity += force * dt;
        _progress += _velocity * dt;

        if (_progress < -0.15) { _progress = -0.15; _velocity = 0.0; }
        if (_progress >  1.15) { _progress = 1.15;  _velocity = 0.0; }
    }

    // 抬起量平滑逼近
    CGFloat liftTarget = _dragging ? 1.0 : 0.0;
    _liftAmount += (liftTarget - _liftAmount) * MIN(dt * 16.0, 1.0);

    [self lg_updateFallbackLayout];
    [self lg_render];

    BOOL positionSettled = fabs(_progress - _targetProgress) < 0.0015 && fabs(_velocity) < 0.02;
    BOOL liftSettled = fabs(_liftAmount - liftTarget) < 0.008;

    if (!_dragging && positionSettled && liftSettled) {
        _progress = _targetProgress;
        _velocity = 0.0;
        _liftAmount = liftTarget;
        [self lg_updateFallbackLayout];
        [self lg_render];
        [self lg_stopAnimation];
    }
}

#pragma mark - 渲染

- (void)lg_render {
    if (!_metalReady) {
        [self lg_updateFallbackLayout];
        return;
    }
    if (self.bounds.size.width < 1.0 || self.bounds.size.height < 1.0) return;

    LGGlassUniforms uniforms = [self lg_buildUniforms];
    [[LGGlassRenderer sharedRenderer] renderLayer:(CAMetalLayer *)self.layer
                                        uniforms:&uniforms
                                      background:_backdropTexture];
}

- (LGGlassUniforms)lg_buildUniforms {
    LGGlassUniforms uniforms;
    memset(&uniforms, 0, sizeof(uniforms));

    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    if (w < 1.0 || h < 1.0) return uniforms;

    CGFloat scale = [self lg_screenScale];
    CGFloat pad = h * kLGThumbPaddingRatio;
    CGFloat thumbRadius = h * 0.5 - pad;
    CGFloat travel = MAX(w - h, 1.0);
    CGFloat thumbCX = h * 0.5 + travel * _progress;

    uniforms.viewport[0] = (float)w;
    uniforms.viewport[1] = (float)h;
    uniforms.viewport[2] = (float)(1.0 / w);
    uniforms.viewport[3] = (float)(1.0 / h);

    uniforms.track[0] = (float)(w * 0.5);
    uniforms.track[1] = (float)(h * 0.5);
    uniforms.track[2] = (float)(h * 0.5);
    uniforms.track[3] = (float)MIN(MAX(_progress, 0.0), 1.0);

    uniforms.thumb[0] = (float)thumbCX;
    uniforms.thumb[1] = (float)(h * 0.5);
    uniforms.thumb[2] = (float)thumbRadius;
    uniforms.thumb[3] = (float)_liftAmount;

    BOOL isDark = NO;
    if (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
        isDark = YES;
    }

    UIColor *onColor = [self.hostSwitch.onTintColor copy]
        ?: [UIColor colorWithRed:0.204 green:0.780 blue:0.349 alpha:1.0];
    UIColor *offColor = isDark
        ? [UIColor colorWithWhite:0.30 alpha:1.0]
        : [UIColor colorWithWhite:0.58 alpha:1.0];
    UIColor *thumbColor = [self.hostSwitch.thumbTintColor copy]
        ?: (isDark ? [UIColor colorWithWhite:0.92 alpha:1.0] : [UIColor whiteColor]);

    [self lg_fillColor:onColor into:uniforms.onTint];
    [self lg_fillColor:offColor into:uniforms.offTint];
    [self lg_fillColor:thumbColor into:uniforms.thumbTint];

    uniforms.optics[0] = kLGRefraction;
    uniforms.optics[1] = kLGAberration;
    uniforms.optics[2] = kLGFresnel;
    uniforms.optics[3] = kLGRim;

    uniforms.shadow[0] = kLGShadowOffset;
    uniforms.shadow[1] = kLGShadowBlur;
    uniforms.shadow[2] = kLGShadowOpacity;
    uniforms.shadow[3] = kLGShadowSpread;

    uniforms.misc[0] = _backdropTexture ? 1.0f : 0.0f;
    uniforms.misc[1] = kLGHighlightAmt;
    uniforms.misc[2] = kLGEdgeWidth;
    uniforms.misc[3] = (float)scale;

    if (_backdropTexture && _backdropWindowSize.width > 1.0 && self.window) {
        CGRect rect = [self convertRect:self.bounds toView:self.window];
        uniforms.bgMap[0] = (float)(rect.size.width / _backdropWindowSize.width);
        uniforms.bgMap[1] = (float)(rect.size.height / _backdropWindowSize.height);
        uniforms.bgMap[2] = (float)(rect.origin.x / _backdropWindowSize.width);
        uniforms.bgMap[3] = (float)(rect.origin.y / _backdropWindowSize.height);

        uniforms.bgScale[0] = (float)(1.0 / _backdropWindowSize.width);
        uniforms.bgScale[1] = (float)(1.0 / _backdropWindowSize.height);
    }

    return uniforms;
}

- (void)lg_fillColor:(UIColor *)color into:(float *)destination {
    CGFloat r = 0.0, g = 0.0, b = 0.0, a = 1.0;
    if ([color getRed:&r green:&g blue:&b alpha:&a]) {
        destination[0] = (float)r;
        destination[1] = (float)g;
        destination[2] = (float)b;
        destination[3] = (float)a;
    }
}

#pragma mark - 批量刷新

+ (void)refreshAllGlassViews {
    NSArray *views = nil;
    NSHashTable *table = LGGlassLiveViews();
    @synchronized (table) {
        views = [table allObjects];
    }
    if (views.count == 0) return;

    for (LGSwitchGlassView *view in views) {
        if (![view isKindOfClass:[LGSwitchGlassView class]]) continue;
        // 滚动过程中只重绘：复用旧纹理 + 新 UV，避免每帧全屏截图造成卡顿
        [view lg_render];
        [view lg_scheduleBackdropRefresh];
    }
}

// 滚动停下约 0.35s 后再重新取景，用令牌抵消连续的调度
- (void)lg_scheduleBackdropRefresh {
    _backdropRefreshToken += 1;
    NSInteger token = _backdropRefreshToken;

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (strongSelf->_backdropRefreshToken != token) return;
        if (!strongSelf.window) return;
        [strongSelf lg_refreshBackdropForce:YES];
        [strongSelf lg_render];
    });
}

@end
