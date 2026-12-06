//
//  LGGlassBackdrop.h
//  LiquidSwitch 标准版 —— 共享背景纹理
//
//  一个窗口上可能同时存在十几个开关。如果每个开关各自截屏，
//  单次页面打开会产生数百毫秒的卡顿，内存也会成倍增长。
//
//  这里做全局共享：同一窗口在短时间内只截一次，所有开关复用同一张
//  纹理，各自通过 UV 偏移取出自己位置的那一小块。
//

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <UIKit/UIKit.h>

#import "LGGlassRenderer.h"

NS_ASSUME_NONNULL_BEGIN

@interface LGGlassBackdrop : NSObject

+ (instancetype)shared;

/// 注册玻璃层。截图期间会临时隐藏，避免把自身画面采进背景形成反馈。
/// 内部为弱引用，视图释放后自动移除。
- (void)registerGlassView:(UIView *)view;
- (void)unregisterGlassView:(UIView *)view;

/// 取当前窗口的共享背景纹理。缓存有效期很短（约 0.2 秒），
/// 过期或窗口尺寸变化时会重新截屏。
/// @param outWindowSize 输出截屏时的窗口尺寸（点），供 UV 映射使用
- (nullable id<MTLTexture>)textureForWindow:(UIWindow *)window
                               outWindowSize:(nullable CGSize *)outWindowSize;

/// 使缓存立即失效（滚动、旋转、页面切换时调用）
- (void)invalidate;

/// 当前缓存是否可用
@property (nonatomic, readonly) BOOL hasValidTexture;

@end

NS_ASSUME_NONNULL_END
