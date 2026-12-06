//
//  LGGlassRenderer.h
//  LiquidSwitch 标准版 —— Metal 玻璃渲染器
//
//  全局单例，负责：
//  - 持有 MTLDevice / MTLCommandQueue / MTLRenderPipelineState / MTLSamplerState
//  - 首次使用时异步编译着色器，避免阻塞主线程
//  - 把 CGImage 背景上传为 MTLTexture
//  - 按需渲染一帧到指定的 CAMetalLayer
//
//  所有 UISwitch 实例共享同一个 device 与 pipeline，只有 CAMetalLayer 和纹理是各自持有。
//

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <QuartzCore/QuartzCore.h>

#if __has_include(<Metal/Metal.h>)
#import <Metal/Metal.h>
#else
#import "LGMetalStub.h"
#endif

NS_ASSUME_NONNULL_BEGIN

// 与 LGGlassShaders.h 中的 struct LGUniforms 布局严格一致
typedef struct {
    float viewport[4];   // 宽, 高, 1/宽, 1/高
    float track[4];      // 半宽, 半高, 圆角, 进度
    float thumb[4];      // 中心x, 中心y, 半径, 抬起量
    float onTint[4];
    float offTint[4];
    float thumbTint[4];
    float optics[4];     // 折射, 色散, 菲涅尔, 描边
    float shadow[4];     // 下偏移, 模糊, 不透明度, 扩散
    float bgMap[4];      // 缩放x, 缩放y, 偏移x, 偏移y
    float bgScale[4];    // 1/窗口宽, 1/窗口高（把点偏移换算成纹理 UV）
    float misc[4];       // 背景有效, 高光, 边缘宽度, 像素密度
} LGGlassUniforms;

@interface LGGlassRenderer : NSObject

+ (instancetype)sharedRenderer;

/// 设备是否可用（老设备或模拟器可能拿不到 Metal 设备）
@property (nonatomic, readonly) BOOL deviceAvailable;
/// 管线是否已就绪（着色器编译完成）
@property (nonatomic, readonly) BOOL ready;

/// 异步准备管线。ready 变为 YES 后回调（主线程）。重复调用只会生效一次。
- (void)prepareWithCompletion:(void (^ _Nullable)(BOOL success))completion;

/// 配置一个 CAMetalLayer（device / 像素格式 / 不透明 / 尺寸）
- (void)configureLayer:(CAMetalLayer *)layer pointSize:(CGSize)pointSize scale:(CGFloat)scale;

/// 把 CGImage 上传为 Metal 纹理（RGBA8）
- (nullable id<MTLTexture>)textureFromImage:(CGImageRef)image;

/// 渲染一帧。background 可为 nil，此时着色器走渐变兜底。
- (void)renderLayer:(CAMetalLayer *)layer
           uniforms:(const LGGlassUniforms *)uniforms
         background:(nullable id<MTLTexture>)background;

@end

NS_ASSUME_NONNULL_END
