//
//  LGGlassCapture.h
//  LiquidSwitch 标准版 —— 背景快照捕获
//
//  玻璃折射必须有「背后真实内容」作为采样源。iOS 没有公开 API 能让
//  普通视图直接读取背后图层的合成结果，可行且稳定的做法是截取窗口快照。
//
//  策略：
//  - 整窗截取后降采样到约 1/3，既省内存，又天然获得柔和模糊
//  - 截图时临时隐藏所有玻璃层，避免把自身画面采进去形成反馈
//  - 只在主线程调用
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface LGGlassCapture : NSObject

/// 截取整个窗口。
/// @param window    目标窗口
/// @param downscale 相对屏幕像素密度的缩小倍数，建议 2 ~ 4
/// @return 已 retained 的 CGImage，调用方负责 CGImageRelease；失败返回 NULL
+ (nullable CGImageRef)captureWindow:(UIWindow *)window
                           downscale:(CGFloat)downscale CF_RETURNS_RETAINED;

/// 截取整个窗口，并在画面中排除指定视图。
+ (nullable CGImageRef)captureWindowExcludingView:(UIView *)view
                                        downscale:(CGFloat)downscale CF_RETURNS_RETAINED;

@end

NS_ASSUME_NONNULL_END
