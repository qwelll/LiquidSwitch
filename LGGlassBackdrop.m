//
//  LGGlassBackdrop.m
//  LiquidSwitch 标准版 —— 共享背景纹理实现
//

#import "LGGlassBackdrop.h"
#import "LGGlassCapture.h"

static const CGFloat kLGBackdropDownscale = 3.0;
static const CFTimeInterval kLGBackdropTTL = 0.20;

// 截图进行中标志：drawViewHierarchy 可能间接触发布局，
// 布局又会请求背景，这里做全局防重入。
static BOOL gLGBackdropCapturing = NO;

@implementation LGGlassBackdrop {
    NSHashTable *_registry;
    id<MTLTexture> _texture;
    CGSize _windowSize;
    CFTimeInterval _lastCapture;
}

+ (instancetype)shared {
    static LGGlassBackdrop *instance = nil;
    static NSLock *lock = nil;
    if (!lock) lock = [[NSLock alloc] init];
    [lock lock];
    if (!instance) {
        instance = [[LGGlassBackdrop alloc] init];
    }
    [lock unlock];
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _registry = [NSHashTable weakObjectsHashTable];
        _lastCapture = 0;
        _windowSize = CGSizeZero;
    }
    return self;
}

- (void)registerGlassView:(UIView *)view {
    if (!view) return;
    @synchronized (_registry) {
        [_registry addObject:view];
    }
}

- (void)unregisterGlassView:(UIView *)view {
    if (!view) return;
    @synchronized (_registry) {
        [_registry removeObject:view];
    }
}

- (void)invalidate {
    _lastCapture = 0;
}

- (BOOL)hasValidTexture {
    return _texture != nil;
}

- (id<MTLTexture>)textureForWindow:(UIWindow *)window outWindowSize:(CGSize *)outWindowSize {
    if (!window) return nil;
    if (gLGBackdropCapturing) {
        if (outWindowSize) *outWindowSize = _windowSize;
        return _texture;
    }

    LGGlassRenderer *renderer = [LGGlassRenderer sharedRenderer];
    if (!renderer.ready) return nil;

    CGSize size = window.bounds.size;
    if (size.width < 1.0 || size.height < 1.0) return nil;

    CFTimeInterval now = CACurrentMediaTime();
    BOOL valid = (_texture != nil)
              && (now - _lastCapture < kLGBackdropTTL)
              && CGSizeEqualToSize(_windowSize, size);

    if (!valid) {
        [self lg_captureWindow:window];
    }

    if (outWindowSize) {
        *outWindowSize = _windowSize;
    }
    return _texture;
}

- (void)lg_captureWindow:(UIWindow *)window {
    if (gLGBackdropCapturing) return;
    gLGBackdropCapturing = YES;

    // 隐藏所有玻璃层，避免自我采样
    NSArray *views = nil;
    @synchronized (_registry) {
        views = [_registry allObjects];
    }

    NSMutableArray *hiddenFlags = [NSMutableArray arrayWithCapacity:views.count];
    for (UIView *view in views) {
        [hiddenFlags addObject:@(view.hidden)];
        view.hidden = YES;
    }

    CGImageRef image = NULL;
    @try {
        image = [LGGlassCapture captureWindow:window downscale:kLGBackdropDownscale];
    } @finally {
        for (NSUInteger i = 0; i < views.count; i++) {
            UIView *view = views[i];
            view.hidden = [hiddenFlags[i] boolValue];
        }
        gLGBackdropCapturing = NO;
    }

    if (!image) return;

    id<MTLTexture> texture = [[LGGlassRenderer sharedRenderer] textureFromImage:image];
    CGImageRelease(image);

    if (!texture) return;

    _texture = texture;
    _windowSize = window.bounds.size;
    _lastCapture = CACurrentMediaTime();
}

@end
