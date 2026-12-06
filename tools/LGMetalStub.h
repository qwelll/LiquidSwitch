// LGMetalStub.h — 离线编译用的 Metal 最小声明子集
// 仅用于在 Linux 上交叉编译本 tweak，不参与真机运行。
// 真机编译时由 <Metal/Metal.h> 提供真实声明。
#pragma once

#import "LGStub.h"

// ---------------- 枚举 ----------------
typedef NSUInteger MTLPixelFormat;
enum {
    MTLPixelFormatRGBA8Unorm = 70,
    MTLPixelFormatBGRA8Unorm = 80
};

typedef NSUInteger MTLBlendFactor;
enum {
    MTLBlendFactorZero = 0,
    MTLBlendFactorOne = 1,
    MTLBlendFactorSourceAlpha = 4,
    MTLBlendFactorOneMinusSourceAlpha = 6
};

typedef NSUInteger MTLPrimitiveType;
enum {
    MTLPrimitiveTypePoint = 0,
    MTLPrimitiveTypeLine = 1,
    MTLPrimitiveTypeTriangle = 3
};

typedef NSUInteger MTLLoadAction;
enum {
    MTLLoadActionDontCare = 0,
    MTLLoadActionLoad = 1,
    MTLLoadActionClear = 2
};

typedef NSUInteger MTLStoreAction;
enum {
    MTLStoreActionDontCare = 0,
    MTLStoreActionStore = 1
};

typedef NSUInteger MTLTextureUsage;
enum {
    MTLTextureUsageUnknown = 0,
    MTLTextureUsageShaderRead = 1
};

typedef NSUInteger MTLSamplerMinMagFilter;
enum {
    MTLSamplerMinMagFilterNearest = 0,
    MTLSamplerMinMagFilterLinear = 1
};

typedef NSUInteger MTLSamplerAddressMode;
enum {
    MTLSamplerAddressModeClampToEdge = 0,
    MTLSamplerAddressModeRepeat = 2
};

// ---------------- 结构体 ----------------
typedef struct { double red, green, blue, alpha; } MTLClearColor;
typedef struct { NSUInteger x, y, z; } MTLOrigin;
typedef struct { NSUInteger width, height, depth; } MTLSize;
typedef struct { MTLOrigin origin; MTLSize size; } MTLRegion;

// ---------------- 协议与类 ----------------
@class MTLRenderPipelineDescriptor;
@class MTLTextureDescriptor;
@class MTLSamplerDescriptor;
@class MTLRenderPassDescriptor;

@protocol MTLDevice;
@protocol MTLCommandQueue;
@protocol MTLCommandBuffer;
@protocol MTLRenderCommandEncoder;
@protocol MTLLibrary;
@protocol MTLFunction;
@protocol MTLRenderPipelineState;
@protocol MTLTexture;
@protocol MTLSamplerState;
@protocol CAMetalDrawable;

@protocol MTLTexture <NSObject>
- (void)replaceRegion:(MTLRegion)region
          mipmapLevel:(NSUInteger)level
            withBytes:(const void *)bytes
          bytesPerRow:(NSUInteger)bytesPerRow;
@end

@protocol MTLFunction <NSObject>
@end

@protocol MTLLibrary <NSObject>
- (nullable id<MTLFunction>)newFunctionWithName:(NSString *)name;
@end

@protocol MTLRenderPipelineState <NSObject>
@end

@protocol MTLSamplerState <NSObject>
@end

@protocol CAMetalDrawable <NSObject>
@property (nonatomic, readonly) id<MTLTexture> texture;
@end

@protocol MTLCommandBuffer <NSObject>
@property (nonatomic, copy, nullable) NSString *label;
- (id<MTLRenderCommandEncoder>)renderCommandEncoderWithDescriptor:(MTLRenderPassDescriptor *)desc;
- (void)presentDrawable:(id<CAMetalDrawable>)drawable;
- (void)commit;
@end

@protocol MTLCommandQueue <NSObject>
- (id<MTLCommandBuffer>)commandBuffer;
@end

@protocol MTLRenderCommandEncoder <NSObject>
- (void)setRenderPipelineState:(id<MTLRenderPipelineState>)state;
- (void)setVertexBytes:(const void *)bytes length:(NSUInteger)length atIndex:(NSUInteger)index;
- (void)setFragmentBytes:(const void *)bytes length:(NSUInteger)length atIndex:(NSUInteger)index;
- (void)setFragmentTexture:(nullable id<MTLTexture>)texture atIndex:(NSUInteger)index;
- (void)setFragmentSamplerState:(nullable id<MTLSamplerState>)sampler atIndex:(NSUInteger)index;
- (void)drawPrimitives:(MTLPrimitiveType)type
           vertexStart:(NSUInteger)start
           vertexCount:(NSUInteger)count;
- (void)endEncoding;
@end

@protocol MTLDevice <NSObject>
- (id<MTLCommandQueue>)newCommandQueue;
- (nullable id<MTLLibrary>)newLibraryWithSource:(NSString *)source
                                       options:(nullable id)options
                                         error:(NSError **)error;
- (nullable id<MTLRenderPipelineState>)newRenderPipelineStateWithDescriptor:(MTLRenderPipelineDescriptor *)desc
                                                                      error:(NSError **)error;
- (nullable id<MTLTexture>)newTextureWithDescriptor:(MTLTextureDescriptor *)desc;
- (nullable id<MTLSamplerState>)newSamplerStateWithDescriptor:(MTLSamplerDescriptor *)desc;
@end

@interface MTLRenderPipelineColorAttachmentDescriptor : NSObject
@property (nonatomic) MTLPixelFormat pixelFormat;
@property (nonatomic, getter=isBlendingEnabled) BOOL blendingEnabled;
@property (nonatomic) MTLBlendFactor sourceRGBBlendFactor;
@property (nonatomic) MTLBlendFactor destinationRGBBlendFactor;
@property (nonatomic) MTLBlendFactor sourceAlphaBlendFactor;
@property (nonatomic) MTLBlendFactor destinationAlphaBlendFactor;
@end

@interface MTLRenderPipelineColorAttachmentDescriptorArray : NSObject
- (MTLRenderPipelineColorAttachmentDescriptor *)objectAtIndexedSubscript:(NSUInteger)index;
@end

@interface MTLRenderPipelineDescriptor : NSObject
@property (nonatomic, copy, nullable) NSString *label;
@property (nonatomic, strong, nullable) id<MTLFunction> vertexFunction;
@property (nonatomic, strong, nullable) id<MTLFunction> fragmentFunction;
@property (nonatomic, readonly) MTLRenderPipelineColorAttachmentDescriptorArray *colorAttachments;
@end

@interface MTLTextureDescriptor : NSObject
+ (instancetype)texture2DDescriptorWithPixelFormat:(MTLPixelFormat)pixelFormat
                                             width:(NSUInteger)width
                                            height:(NSUInteger)height
                                         mipmapped:(BOOL)mipmapped;
@property (nonatomic) MTLTextureUsage usage;
@end

@interface MTLSamplerDescriptor : NSObject
@property (nonatomic) MTLSamplerMinMagFilter minFilter;
@property (nonatomic) MTLSamplerMinMagFilter magFilter;
@property (nonatomic) MTLSamplerAddressMode sAddressMode;
@property (nonatomic) MTLSamplerAddressMode tAddressMode;
@end

@interface MTLRenderPassColorAttachmentDescriptor : NSObject
@property (nonatomic, strong, nullable) id<MTLTexture> texture;
@property (nonatomic) MTLLoadAction loadAction;
@property (nonatomic) MTLStoreAction storeAction;
@property (nonatomic) MTLClearColor clearColor;
@end

@interface MTLRenderPassColorAttachmentDescriptorArray : NSObject
- (MTLRenderPassColorAttachmentDescriptor *)objectAtIndexedSubscript:(NSUInteger)index;
@end

@interface MTLRenderPassDescriptor : NSObject
+ (instancetype)renderPassDescriptor;
@property (nonatomic, readonly) MTLRenderPassColorAttachmentDescriptorArray *colorAttachments;
@end

@interface CAMetalLayer : CALayer
@property (nonatomic, strong, nullable) id<MTLDevice> device;
@property (nonatomic) MTLPixelFormat pixelFormat;
@property (nonatomic) BOOL framebufferOnly;
@property (nonatomic) BOOL allowsNextDrawableTimeout;
@property (nonatomic) CGSize drawableSize;
@property (nonatomic) CGFloat contentsScale;
@property (nonatomic) BOOL allowsGroupOpacity;
- (nullable id<CAMetalDrawable>)nextDrawable;
@end

// 唯一需要的 Metal C 函数
id<MTLDevice> MTLCreateSystemDefaultDevice(void);
