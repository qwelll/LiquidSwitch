#import "LGSwitchGlassView.h"
#import <QuartzCore/QuartzCore.h>

// ============================================================
// 可调参数（轻量版全部集中在这里，改完重新编译即可）
// ============================================================
static const CGFloat kLGThumbInset         = 2.0;    // thumb 与轨道边缘间距
static const CGFloat kLGThumbExpandedScale = 1.10;   // 拖动时 thumb 放大倍数
static const NSTimeInterval kLGAnimDuration = 0.28;  // 主动画时长
static const CGFloat kLGTrackOffWhite      = 0.60;   // off 状态轨道灰度
static const CGFloat kLGTrackOffAlpha      = 0.52;   // off 状态轨道透明度
static const CGFloat kLGBorderAlpha        = 0.55;   // 描边透明度
static const CGFloat kLGHighlightAlpha     = 0.50;   // 顶部高光强度
static const CGFloat kLGDisabledAlpha      = 0.45;   // 禁用态透明度

@interface LGSwitchGlassView () <UIGestureRecognizerDelegate>

@property (nonatomic, weak, readwrite, nullable) UISwitch *hostSwitch;

@property (nonatomic, strong) UIVisualEffectView *glassView;
@property (nonatomic, strong) CAGradientLayer *tintLayer;
@property (nonatomic, strong) CAGradientLayer *highlightLayer;
@property (nonatomic, strong) CAShapeLayer *borderLayer;
@property (nonatomic, strong) UIView *thumbView;
@property (nonatomic, strong) CAGradientLayer *thumbSheen;

@property (nonatomic, strong) UIPanGestureRecognizer *panGesture;
@property (nonatomic, strong) UITapGestureRecognizer *tapGesture;

@property (nonatomic, assign) BOOL dragging;
@property (nonatomic, assign) BOOL suppressKVO;
@property (nonatomic, assign) CGFloat dragStartThumbCenterX;
@property (nonatomic, assign) NSInteger lastHapticSide; // 0=未定 1=左 2=右

@property (nonatomic, strong) UIImpactFeedbackGenerator *impactFeedback;
@property (nonatomic, strong) UISelectionFeedbackGenerator *selectionFeedback;

@end

@implementation LGSwitchGlassView

#pragma mark - 生命周期

- (instancetype)initWithHostSwitch:(UISwitch *)hostSwitch {
    self = [super initWithFrame:hostSwitch.bounds];
    if (self) {
        _hostSwitch = hostSwitch;
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.userInteractionEnabled = YES;
        self.clipsToBounds = NO;

        _impactFeedback = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        _selectionFeedback = [[UISelectionFeedbackGenerator alloc] init];

        [self lg_setupViews];
        [self lg_setupGestures];
        [self lg_setupObservers];
        [self lg_applyStateAnimated:NO];
        [self setNeedsLayout];
        [self layoutIfNeeded];
    }
    return self;
}

- (void)dealloc {
    UISwitch *host = _hostSwitch;
    if (host) {
        [self lg_safeRemoveObserver:host keyPath:@"on"];
        [self lg_safeRemoveObserver:host keyPath:@"enabled"];
        [self lg_safeRemoveObserver:host keyPath:@"onTintColor"];
    }
}

- (void)lg_safeRemoveObserver:(NSObject *)object keyPath:(NSString *)keyPath {
    @try {
        [object removeObserver:self forKeyPath:keyPath];
    } @catch (NSException *exception) {
        (void)exception; // 未注册或已移除，忽略
    }
}

#pragma mark - 视图搭建

- (void)lg_setupViews {
    // 1. 毛玻璃底：直接捕获开关背后的内容做模糊
    UIBlurEffect *effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
    _glassView = [[UIVisualEffectView alloc] initWithEffect:effect];
    _glassView.userInteractionEnabled = NO;
    _glassView.clipsToBounds = YES;
    _glassView.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_glassView];

    // 2. 轨道色调层（on = 宿主 onTintColor，off = 中性灰）
    _tintLayer = [CAGradientLayer layer];
    _tintLayer.startPoint = CGPointMake(0.0, 0.0);
    _tintLayer.endPoint = CGPointMake(0.0, 1.0);
    [_glassView.contentView.layer addSublayer:_tintLayer];

    // 3. 顶部高光（模拟玻璃上缘受光）
    _highlightLayer = [CAGradientLayer layer];
    _highlightLayer.colors = @[
        (id)[UIColor colorWithWhite:1.0 alpha:kLGHighlightAlpha].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:kLGHighlightAlpha * 0.22].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor
    ];
    _highlightLayer.locations = @[@0.0, @0.52, @1.0];
    _highlightLayer.startPoint = CGPointMake(0.0, 0.0);
    _highlightLayer.endPoint = CGPointMake(0.0, 1.0);
    [_glassView.contentView.layer addSublayer:_highlightLayer];

    // 4. 玻璃描边
    _borderLayer = [CAShapeLayer layer];
    _borderLayer.fillColor = [UIColor clearColor].CGColor;
    _borderLayer.strokeColor = [UIColor colorWithWhite:1.0 alpha:kLGBorderAlpha].CGColor;
    _borderLayer.lineWidth = 1.0;
    [self.layer addSublayer:_borderLayer];

    // 5. thumb：白色圆形 + 投影 + 内部渐变
    _thumbView = [[UIView alloc] initWithFrame:CGRectZero];
    _thumbView.userInteractionEnabled = NO;
    _thumbView.backgroundColor = [UIColor whiteColor];
    _thumbView.layer.shadowColor = [UIColor blackColor].CGColor;
    _thumbView.layer.shadowOpacity = 0.22;
    _thumbView.layer.shadowRadius = 3.0;
    _thumbView.layer.shadowOffset = CGSizeMake(0.0, 1.5);
    [self addSubview:_thumbView];

    _thumbSheen = [CAGradientLayer layer];
    _thumbSheen.masksToBounds = YES;
    _thumbSheen.colors = @[
        (id)[UIColor colorWithWhite:1.0 alpha:0.95].CGColor,
        (id)[UIColor colorWithWhite:0.94 alpha:1.0].CGColor
    ];
    _thumbSheen.startPoint = CGPointMake(0.5, 0.0);
    _thumbSheen.endPoint = CGPointMake(0.5, 1.0);
    [_thumbView.layer addSublayer:_thumbSheen];
}

- (void)lg_setupGestures {
    _panGesture = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(lg_handlePan:)];
    _panGesture.delegate = self;
    _panGesture.cancelsTouchesInView = YES;
    [self addGestureRecognizer:_panGesture];

    _tapGesture = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(lg_handleTap:)];
    _tapGesture.delegate = self;
    [self addGestureRecognizer:_tapGesture];
}

- (void)lg_setupObservers {
    UISwitch *host = self.hostSwitch;
    if (!host) {
        return;
    }
    [host addObserver:self forKeyPath:@"on" options:NSKeyValueObservingOptionNew context:NULL];
    [host addObserver:self forKeyPath:@"enabled" options:NSKeyValueObservingOptionNew context:NULL];
    [host addObserver:self forKeyPath:@"onTintColor" options:NSKeyValueObservingOptionNew context:NULL];
}

#pragma mark - 布局

- (void)layoutSubviews {
    [super layoutSubviews];

    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat height = CGRectGetHeight(self.bounds);
    if (width < 1.0 || height < 1.0) {
        return;
    }

    CGFloat radius = height / 2.0;

    _glassView.frame = self.bounds;
    _glassView.layer.cornerRadius = radius;

    _tintLayer.frame = _glassView.bounds;
    _highlightLayer.frame = CGRectMake(0.0, 0.0, width, height);

    UIBezierPath *borderPath = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(self.bounds, 0.5, 0.5)
                                                             cornerRadius:radius - 0.5];
    _borderLayer.path = borderPath.CGPath;

    CGFloat thumbDiameter = [self lg_thumbDiameter];
    _thumbView.bounds = CGRectMake(0.0, 0.0, thumbDiameter, thumbDiameter);
    _thumbView.layer.cornerRadius = thumbDiameter / 2.0;
    _thumbSheen.frame = _thumbView.bounds;
    _thumbSheen.cornerRadius = thumbDiameter / 2.0;

    if (!self.dragging) {
        [self lg_applyStateAnimated:NO];
    }
}

- (CGFloat)lg_thumbDiameter {
    return MAX(0.0, CGRectGetHeight(self.bounds) - kLGThumbInset * 2.0);
}

- (CGFloat)lg_thumbMinCenterX {
    return kLGThumbInset + [self lg_thumbDiameter] / 2.0;
}

- (CGFloat)lg_thumbMaxCenterX {
    return CGRectGetWidth(self.bounds) - kLGThumbInset - [self lg_thumbDiameter] / 2.0;
}

#pragma mark - 状态同步

- (void)syncFromHostAnimated:(BOOL)animated {
    [self lg_applyStateAnimated:animated];
}

- (void)lg_applyStateAnimated:(BOOL)animated {
    UISwitch *host = self.hostSwitch;
    if (!host) {
        return;
    }

    BOOL isOn = host.isOn;
    UIColor *onColor = host.onTintColor ?: [UIColor systemGreenColor];

    NSArray *targetColors = isOn
        ? @[
            (id)[onColor colorWithAlphaComponent:0.96].CGColor,
            (id)[onColor colorWithAlphaComponent:0.74].CGColor
          ]
        : @[
            (id)[UIColor colorWithWhite:kLGTrackOffWhite alpha:kLGTrackOffAlpha].CGColor,
            (id)[UIColor colorWithWhite:kLGTrackOffWhite - 0.12 alpha:kLGTrackOffAlpha].CGColor
          ];

    if (animated && _tintLayer.colors) {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"colors"];
        animation.fromValue = _tintLayer.colors;
        animation.toValue = targetColors;
        animation.duration = kLGAnimDuration;
        animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [_tintLayer addAnimation:animation forKey:@"lg.tint"];
    }
    _tintLayer.colors = targetColors;

    self.alpha = host.isEnabled ? 1.0 : kLGDisabledAlpha;

    if (!self.dragging) {
        [self lg_moveThumbToOn:isOn animated:animated];
    }
}

- (void)lg_moveThumbToOn:(BOOL)isOn animated:(BOOL)animated {
    CGFloat targetX = isOn ? [self lg_thumbMaxCenterX] : [self lg_thumbMinCenterX];
    CGFloat centerY = CGRectGetMidY(self.bounds);

    void (^applyBlock)(void) = ^{
        self.thumbView.center = CGPointMake(targetX, centerY);
    };

    if (animated) {
        [UIView animateWithDuration:kLGAnimDuration
                              delay:0.0
             usingSpringWithDamping:0.78
              initialSpringVelocity:0.6
                            options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                         animations:applyBlock
                         completion:nil];
    } else {
        applyBlock();
    }
}

#pragma mark - KVO

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary<NSKeyValueChangeKey, id> *)change
                       context:(void *)context {
    if (self.suppressKVO) {
        return;
    }
    if ([keyPath isEqualToString:@"on"] || [keyPath isEqualToString:@"onTintColor"]) {
        [self lg_applyStateAnimated:YES];
    } else if ([keyPath isEqualToString:@"enabled"]) {
        self.alpha = self.hostSwitch.isEnabled ? 1.0 : kLGDisabledAlpha;
    }
}

#pragma mark - 交互

- (void)lg_handlePan:(UIPanGestureRecognizer *)gesture {
    UISwitch *host = self.hostSwitch;
    if (!host || !host.isEnabled) {
        return;
    }

    CGPoint translation = [gesture translationInView:self];

    switch (gesture.state) {
        case UIGestureRecognizerStateBegan: {
            self.dragging = YES;
            self.dragStartThumbCenterX = self.thumbView.center.x;
            self.lastHapticSide = (self.thumbView.center.x >= CGRectGetWidth(self.bounds) / 2.0) ? 2 : 1;
            [self.impactFeedback prepare];
            [UIView animateWithDuration:0.18
                                  delay:0.0
                                options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                             animations:^{
                self.thumbView.transform = CGAffineTransformMakeScale(kLGThumbExpandedScale, kLGThumbExpandedScale);
            } completion:nil];
            break;
        }
        case UIGestureRecognizerStateChanged: {
            CGFloat targetX = self.dragStartThumbCenterX + translation.x;
            targetX = MAX([self lg_thumbMinCenterX], MIN([self lg_thumbMaxCenterX], targetX));
            self.thumbView.center = CGPointMake(targetX, CGRectGetMidY(self.bounds));
            [self lg_updateHapticForThumbCenterX:targetX];
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled: {
            self.dragging = NO;
            CGFloat midX = CGRectGetWidth(self.bounds) / 2.0;
            BOOL shouldBeOn = self.thumbView.center.x >= midX;

            if (shouldBeOn != host.isOn) {
                [self lg_commitState:shouldBeOn];
            }

            [UIView animateWithDuration:0.22
                                  delay:0.0
                                options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                             animations:^{
                self.thumbView.transform = CGAffineTransformIdentity;
            } completion:nil];

            [self lg_applyStateAnimated:YES];
            break;
        }
        default:
            break;
    }
}

- (void)lg_handleTap:(UITapGestureRecognizer *)gesture {
    UISwitch *host = self.hostSwitch;
    if (!host || !host.isEnabled) {
        return;
    }
    if (gesture.state != UIGestureRecognizerStateEnded) {
        return;
    }

    [self lg_commitState:!host.isOn];

    [UIView animateWithDuration:0.12
                          delay:0.0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.thumbView.transform = CGAffineTransformMakeScale(0.94, 0.94);
    } completion:^(BOOL finished) {
        [UIView animateWithDuration:0.24
                              delay:0.0
             usingSpringWithDamping:0.62
              initialSpringVelocity:1.0
                            options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{
            self.thumbView.transform = CGAffineTransformIdentity;
        } completion:nil];
    }];

    [self lg_applyStateAnimated:YES];
}

/// 把状态写回宿主 UISwitch，并补发 valueChanged
- (void)lg_commitState:(BOOL)isOn {
    UISwitch *host = self.hostSwitch;
    if (!host) {
        return;
    }

    self.suppressKVO = YES;
    [host setOn:isOn animated:YES];
    [host sendActionsForControlEvents:UIControlEventValueChanged];
    self.suppressKVO = NO;

    [self.impactFeedback impactOccurred];
}

- (void)lg_updateHapticForThumbCenterX:(CGFloat)centerX {
    CGFloat midX = CGRectGetWidth(self.bounds) / 2.0;
    NSInteger side = (centerX >= midX) ? 2 : 1;
    if (side != self.lastHapticSide) {
        self.lastHapticSide = side;
        [self.selectionFeedback selectionChanged];
    }
}

#pragma mark - UIGestureRecognizerDelegate

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    // 避免与父视图（如 Cell 的滑动手势）打架
    return NO;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    UISwitch *host = self.hostSwitch;
    if (!host || !host.isEnabled) {
        return NO;
    }
    if (gestureRecognizer == self.panGesture) {
        // 用累积位移判断方向：水平拖动才接管，垂直滑动交还给列表/滚动视图
        CGPoint translation = [self.panGesture translationInView:self];
        if (fabs(translation.x) < 1.0 && fabs(translation.y) < 1.0) {
            return YES;
        }
        return fabs(translation.x) > fabs(translation.y);
    }
    return YES;
}

#pragma mark - 命中区域

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    // 略微扩大触摸范围，方便小尺寸开关操作
    return CGRectContainsPoint(CGRectInset(self.bounds, -4.0, -4.0), point);
}

@end
