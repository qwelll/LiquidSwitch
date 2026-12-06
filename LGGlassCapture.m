//
//  LGGlassCapture.m
//  LiquidSwitch 标准版 —— 背景快照捕获实现
//

#import "LGGlassCapture.h"

@implementation LGGlassCapture

+ (CGImageRef)captureWindow:(UIWindow *)window downscale:(CGFloat)downscale {
    if (!window) return NULL;

    CGRect bounds = window.bounds;
    if (bounds.size.width < 1.0 || bounds.size.height < 1.0) return NULL;

    CGImageRef result = [self lg_renderWindow:window bounds:bounds downscale:downscale];
    return result;
}

+ (CGImageRef)captureWindowExcludingView:(UIView *)view downscale:(CGFloat)downscale {
    if (!view) return NULL;

    UIWindow *window = view.window;
    if (!window) return NULL;

    CGFloat oldAlpha = view.alpha;
    view.alpha = 0.0;

    CGImageRef result = NULL;
    @try {
        result = [self lg_renderWindow:window bounds:window.bounds downscale:downscale];
    } @finally {
        view.alpha = oldAlpha;
    }
    return result;
}

+ (CGImageRef)lg_renderWindow:(UIWindow *)window
                       bounds:(CGRect)bounds
                    downscale:(CGFloat)downscale {
    // 目标像素密度：屏幕的 1/downscale
    CGFloat screenScale = 3.0;
    UIScreen *screen = window.screen;
    if (screen && screen.scale > 0.1) {
        screenScale = screen.scale;
    }
    CGFloat targetScale = screenScale / MAX(downscale, 1.0);
    targetScale = MAX(targetScale, 0.2);

    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = targetScale;
    format.opaque = NO;

    UIGraphicsImageRenderer *renderer =
        [[UIGraphicsImageRenderer alloc] initWithSize:bounds.size format:format];

    __block UIImage *snapshot = nil;
    @try {
        snapshot = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
            [window drawViewHierarchyInRect:bounds afterScreenUpdates:NO];
        }];
    } @catch (__unused NSException *exception) {
        snapshot = nil;
    }

    if (!snapshot) return NULL;

    CGImageRef image = snapshot.CGImage;
    if (!image) return NULL;

    return CGImageRetain(image);
}

@end
