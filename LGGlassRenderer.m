//
//  LGGlassRenderer.m
//  LiquidSwitch 标准版 —— Metal 玻璃渲染器实现
//

#import "LGGlassRenderer.h"
#import "LGGlassShaders.h"
#import <dlfcn.h>

@implementation LGGlassRenderer {
    id<MTLDevice> _device;
    id<MTLCommandQueue> _queue;
    id<MTLRenderPipelineState> _pipeline;
    id<MTLSamplerState> _sampler;

    BOOL _preparing;
    BOOL _built;
    NSMutableArray *_completions;
}

+ (instancetype)sharedRenderer {
    static LGGlassRenderer *renderer = nil;
    static NSLock *lock = nil;
    if (!lock) {
        lock = [[NSLock alloc] init];
    }
    [lock lock];
    if (!renderer) {
        renderer = [[LGGlassRenderer alloc] init];
    }
    [lock unlock];
    return renderer;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _completions = [NSMutableArray array];
        _preparing = NO;
        _built = NO;
        [self lg_bootstrap];
    }
    return self;
}

// 确保 Metal.framework 已被 dyld 加载。
// 某些精简进程里 UIKit 可能尚未触发 Metal 初始化，
// 此时直接引用 MTLCreateSystemDefaultDevice 会解析失败。
- (void)lg_bootstrap {
    static BOOL opened = NO;
    if (opened) return;
    opened = YES;
    dlopen("/System/Library/Frameworks/Metal.framework/Metal", RTLD_LAZY | RTLD_GLOBAL);
    dlopen("/System/Library/Frameworks/QuartzCore.framework/QuartzCore", RTLD_LAZY | RTLD_GLOBAL);
}

- (BOOL)deviceAvailable {
    return _device != nil;
}

- (BOOL)ready {
    return _built && _pipeline != nil;
}

- (void)prepareWithCompletion:(void (^)(BOOL))completion {
    if (self.ready) {
        if (completion) completion(YES);
        return;
    }

    if (completion) {
        @synchronized (_completions) {
            [_completions addObject:[completion copy]];
        }
    }

    if (_preparing) return;
    _preparing = YES;

    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        [self lg_buildPipeline];

        dispatch_async(dispatch_get_main_queue(), ^{
            self->_preparing = NO;
            self->_built = YES;

            NSArray *callbacks = nil;
            @synchronized (self->_completions) {
                callbacks = [self->_completions copy];
                [self->_completions removeAllObjects];
            }

            BOOL ok = (self->_pipeline != nil);
            for (void (^cb)(BOOL) in callbacks) {
                cb(ok);
            }
        });
    });
}

- (void)lg_buildPipeline {
    @autoreleasepool {
        if (!_device) {
            _device = MTLCreateSystemDefaultDevice();
        }
        if (!_device) {
            NSLog(@"[LiquidSwitch] 无可用的 Metal 设备");
            return;
        }
        if (!_queue) {
            _queue = [_device newCommandQueue];
        }

        NSError *error = nil;
        NSString *source = [NSString stringWithUTF8String:kLGGlassShaderSource];
        id<MTLLibrary> library = [_device newLibraryWithSource:source
                                                       options:nil
                                                         error:&error];
        if (!library) {
            NSLog(@"[LiquidSwitch] 着色器编译失败: %@", error);
            return;
        }

        id<MTLFunction> vertexFn = [library newFunctionWithName:@"lg_vertex"];
        id<MTLFunction> fragmentFn = [library newFunctionWithName:@"lg_fragment"];
        if (!vertexFn || !fragmentFn) {
            NSLog(@"[LiquidSwitch] 着色器入口缺失");
            return;
        }

        MTLRenderPipelineDescriptor *desc = [[MTLRenderPipelineDescriptor alloc] init];
        desc.label = @"LGSwitchGlass";
        desc.vertexFunction = vertexFn;
        desc.fragmentFunction = fragmentFn;

        MTLRenderPipelineColorAttachmentDescriptor *attachment = desc.colorAttachments[0];
        attachment.pixelFormat = MTLPixelFormatBGRA8Unorm;
        attachment.blendingEnabled = YES;
        attachment.sourceRGBBlendFactor = MTLBlendFactorOne;
        attachment.destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
        attachment.sourceAlphaBlendFactor = MTLBlendFactorOne;
        attachment.destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;

        error = nil;
        _pipeline = [_device newRenderPipelineStateWithDescriptor:desc error:&error];
        if (!_pipeline) {
            NSLog(@"[LiquidSwitch] 管线创建失败: %@", error);
            return;
        }

        MTLSamplerDescriptor *samplerDesc = [[MTLSamplerDescriptor alloc] init];
        samplerDesc.minFilter = MTLSamplerMinMagFilterLinear;
        samplerDesc.magFilter = MTLSamplerMinMagFilterLinear;
        samplerDesc.sAddressMode = MTLSamplerAddressModeClampToEdge;
        samplerDesc.tAddressMode = MTLSamplerAddressModeClampToEdge;
        _sampler = [_device newSamplerStateWithDescriptor:samplerDesc];
    }
}

- (void)configureLayer:(CAMetalLayer *)layer pointSize:(CGSize)pointSize scale:(CGFloat)scale {
    if (!layer || !_device) return;

    if (layer.device != _device) {
        layer.device = _device;
    }
    layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    layer.opaque = NO;
    layer.framebufferOnly = YES;
    layer.contentsScale = scale;
    layer.allowsNextDrawableTimeout = YES;

    CGSize targetSize = CGSizeMake(MAX(pointSize.width * scale, 1.0),
                                   MAX(pointSize.height * scale, 1.0));
    if (!CGSizeEqualToSize(layer.drawableSize, targetSize)) {
        layer.drawableSize = targetSize;
    }
}

- (id<MTLTexture>)textureFromImage:(CGImageRef)image {
    if (!image || !_device) return nil;

    size_t width = CGImageGetWidth(image);
    size_t height = CGImageGetHeight(image);
    if (width == 0 || height == 0) return nil;

    // 纹理尺寸上限保护（超大窗口降采样）
    const size_t kMaxSide = 1024;
    size_t texW = width;
    size_t texH = height;
    if (texW > kMaxSide || texH > kMaxSide) {
        CGFloat ratio = MIN((CGFloat)kMaxSide / texW, (CGFloat)kMaxSide / texH);
        texW = MAX((size_t)1, (size_t)(texW * ratio));
        texH = MAX((size_t)1, (size_t)(texH * ratio));
    }

    size_t bytesPerRow = texW * 4;
    void *buffer = calloc(texH, bytesPerRow);
    if (!buffer) return nil;

    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(buffer, texW, texH, 8, bytesPerRow, cs,
                                             kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) {
        free(buffer);
        return nil;
    }

    // 翻转 Y：CoreGraphics 原点在左下，Metal 纹理原点在左上
    CGContextTranslateCTM(ctx, 0, texH);
    CGContextScaleCTM(ctx, 1.0, -1.0);
    CGContextSetInterpolationQuality(ctx, kCGInterpolationMedium);
    CGContextDrawImage(ctx, CGRectMake(0, 0, texW, texH), image);
    CGContextRelease(ctx);

    MTLTextureDescriptor *desc =
        [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
                                                           width:texW
                                                          height:texH
                                                       mipmapped:NO];
    desc.usage = MTLTextureUsageShaderRead;
    id<MTLTexture> texture = [_device newTextureWithDescriptor:desc];

    if (texture) {
        MTLRegion region;
        region.origin.x = 0;
        region.origin.y = 0;
        region.origin.z = 0;
        region.size.width = texW;
        region.size.height = texH;
        region.size.depth = 1;
        [texture replaceRegion:region
                   mipmapLevel:0
                     withBytes:buffer
                   bytesPerRow:bytesPerRow];
    }

    free(buffer);
    return texture;
}

- (void)renderLayer:(CAMetalLayer *)layer
           uniforms:(const LGGlassUniforms *)uniforms
         background:(id<MTLTexture>)background {
    if (!layer || !uniforms || !_pipeline || !_queue) return;

    id<CAMetalDrawable> drawable = [layer nextDrawable];
    if (!drawable) return;

    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    MTLRenderPassColorAttachmentDescriptor *ca = pass.colorAttachments[0];
    ca.texture = drawable.texture;
    ca.loadAction = MTLLoadActionClear;
    ca.storeAction = MTLStoreActionStore;
    ca.clearColor = (MTLClearColor){ 0.0, 0.0, 0.0, 0.0 };

    id<MTLCommandBuffer> commandBuffer = [_queue commandBuffer];
    commandBuffer.label = @"LGSwitchGlassFrame";

    id<MTLRenderCommandEncoder> encoder =
        [commandBuffer renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:_pipeline];
    [encoder setVertexBytes:uniforms length:sizeof(LGGlassUniforms) atIndex:0];
    [encoder setFragmentBytes:uniforms length:sizeof(LGGlassUniforms) atIndex:0];
    [encoder setFragmentTexture:background atIndex:0];
    [encoder setFragmentSamplerState:_sampler atIndex:0];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];

    [commandBuffer presentDrawable:drawable];
    [commandBuffer commit];
}

@end
