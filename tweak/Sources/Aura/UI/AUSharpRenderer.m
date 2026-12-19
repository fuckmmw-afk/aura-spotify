#import "AUSharpRenderer.h"
#import "Aura/Core/AUCore.h"
#import <Metal/Metal.h>
#import <UIKit/UIKit.h>

// G is AUSharp.m's AUGaussian. One instance a Gaussian, four vertices a quad (a triangle strip).
static NSString *const kShader = @"\
#include <metal_stdlib>\n\
using namespace metal;\n\
struct G { float4 p; float4 ca; float2 cb; half4 col; };\n\
struct U { float4 r0; float4 r1; float4 r2; float2 f; float2 c; float2 size; float eps; float pad; };\n\
struct VO { float4 pos [[position]]; float2 d; float3 conic; half4 col; };\n\
vertex VO gs_vert(uint vid [[vertex_id]], uint iid [[instance_id]], const device G *gs [[buffer(0)]], constant U &u [[buffer(1)]]) {\n\
    VO o;\n\
    o.pos = float4(0, 0, 2, 1);\n\
    o.d = float2(0); o.conic = float3(0); o.col = half4(0);\n\
    G g = gs[iid];\n\
    float3 p = g.p.xyz;\n\
    float3 t = float3(dot(u.r0.xyz, p) + u.r0.w, dot(u.r1.xyz, p) + u.r1.w, dot(u.r2.xyz, p) + u.r2.w);\n\
    if (t.z < 0.01) return o;\n\
    float iz = 1.0 / t.z;\n\
    float3 t0 = (u.f.x * iz) * u.r0.xyz - (u.f.x * t.x * iz * iz) * u.r2.xyz;\n\
    float3 t1 = (u.f.y * iz) * u.r1.xyz - (u.f.y * t.y * iz * iz) * u.r2.xyz;\n\
    float3 s0 = float3(g.ca.x, g.ca.y, g.ca.z), s1 = float3(g.ca.y, g.ca.w, g.cb.x), s2 = float3(g.ca.z, g.cb.x, g.cb.y);\n\
    float3 st0 = float3(dot(s0, t0), dot(s1, t0), dot(s2, t0));\n\
    float3 st1 = float3(dot(s0, t1), dot(s1, t1), dot(s2, t1));\n\
    float a = dot(t0, st0), b = dot(t0, st1), c = dot(t1, st1);\n\
    float det0 = a * c - b * b;\n\
    a += u.eps; c += u.eps;\n\
    float det = a * c - b * b;\n\
    if (det <= 1e-12) return o;\n\
    float alpha = g.p.w * (u.eps > 0 ? sqrt(max(det0, 0.0) / det) : 1.0);\n\
    if (alpha < 1.0 / 255.0) return o;\n\
    float mid = 0.5 * (a + c);\n\
    float r = ceil(3.0 * sqrt(mid + sqrt(max(0.1, mid * mid - det))));\n\
    float2 center = float2(u.f.x * t.x * iz + u.c.x, u.f.y * t.y * iz + u.c.y);\n\
    if (center.x + r < 0 || center.x - r > u.size.x || center.y + r < 0 || center.y - r > u.size.y) return o;\n\
    float2 corner = float2((vid & 1) ? r : -r, (vid & 2) ? r : -r);\n\
    float2 px = center + corner;\n\
    o.pos = float4(px.x / u.size.x * 2 - 1, 1 - px.y / u.size.y * 2, 0, 1);\n\
    o.d = corner;\n\
    o.conic = float3(c / det, -b / det, a / det);\n\
    o.col = half4(g.col.rgb, half(alpha));\n\
    return o;\n\
}\n\
fragment half4 gs_frag(VO in [[stage_in]]) {\n\
    float2 d = in.d;\n\
    float power = -0.5 * (in.conic.x * d.x * d.x + in.conic.z * d.y * d.y) - in.conic.y * d.x * d.y;\n\
    if (power > 0) discard_fragment();\n\
    float al = min(0.99, float(in.col.a) * exp(power));\n\
    if (al < 1.0 / 255.0) discard_fragment();\n\
    return half4(in.col.rgb * half(al), half(al));\n\
}\n";

typedef struct {
    float r0[4], r1[4], r2[4];
    float f[2], c[2], size[2];
    float eps, pad;
} AUSharpUniforms;

@implementation AUSharpRenderer {
    id<MTLCommandQueue> _queue;
    NSUInteger _frames;
}

+ (id<MTLRenderPipelineState>)pipeline {
    static id<MTLRenderPipelineState> pipeline;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        double started = AUNowMs();
        id<MTLDevice> device = [AUSharp device];
        NSError *error = nil;
        id<MTLLibrary> library = [device newLibraryWithSource:kShader options:nil error:&error];
        if (!library) {
            AULog(@"sharp shader: %@", error.localizedDescription);
            return;
        }
        MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
        d.vertexFunction = [library newFunctionWithName:@"gs_vert"];
        d.fragmentFunction = [library newFunctionWithName:@"gs_frag"];
        MTLRenderPipelineColorAttachmentDescriptor *color = d.colorAttachments[0];
        // sRGB target: the Gaussians blend in linear light, as SHARP's renderer does, and land as sRGB.
        color.pixelFormat = MTLPixelFormatBGRA8Unorm_sRGB;
        color.blendingEnabled = YES;
        color.sourceRGBBlendFactor = color.sourceAlphaBlendFactor = MTLBlendFactorOne;
        color.destinationRGBBlendFactor = color.destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
        pipeline = [device newRenderPipelineStateWithDescriptor:d error:&error];
        if (!pipeline) AULog(@"sharp pipeline: %@", error.localizedDescription);
        else AULog(@"sharp shader compiled in %.0f ms", AUNowMs() - started);
    });
    return pipeline;
}

+ (BOOL)swaying {
    return AUEnabled(AUKeySharpSway) && AUNumber(AUKeySharpSwayAmount, 0.5) > 0.01;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    id<MTLDevice> device = [AUSharp device];
    _queue = [device newCommandQueue];
    _layer = [CAMetalLayer layer];
    _layer.device = device;
    _layer.pixelFormat = MTLPixelFormatBGRA8Unorm_sRGB;
    _layer.framebufferOnly = YES;
    _layer.opaque = YES;
    _layer.maximumDrawableCount = 3;
    _layer.contentsGravity = kCAGravityResize;
    _layer.hidden = YES;
    _layer.actions = @{@"bounds": NSNull.null, @"position": NSNull.null, @"frame": NSNull.null, @"contents": NSNull.null,
                       @"opacity": NSNull.null, @"transform": NSNull.null, @"hidden": NSNull.null};
    _strength = 1;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ [AUSharpRenderer pipeline]; });
    return self;
}

- (void)setScene:(AUSharpScene *)scene {
    if (scene == _scene) return;
    _scene = scene;
    // A new scene: nothing of the last one is shown until it is drawn.
    _layer.hidden = YES;
}

- (void)layoutForScale:(CGFloat)scale {
    CGSize size = _layer.bounds.size;
    if (size.width < 1 || size.height < 1) return;
    CGFloat pixels = MIN(scale, 2048 / MAX(size.width, size.height));
    _layer.contentsScale = pixels;
    CGSize drawable = CGSizeMake(round(size.width * pixels), round(size.height * pixels));
    if (!CGSizeEqualToSize(_layer.drawableSize, drawable)) _layer.drawableSize = drawable;
}

static void cross3(const double a[3], const double b[3], double out[3]) {
    out[0] = a[1] * b[2] - a[2] * b[1];
    out[1] = a[2] * b[0] - a[0] * b[2];
    out[2] = a[0] * b[1] - a[1] * b[0];
}

static void normalize3(double v[3]) {
    double n = sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
    if (n > 1e-12) { v[0] /= n; v[1] /= n; v[2] /= n; }
}

// SHARP's camera (sharp/utils/camera.py): the eye in the plane z = 0, looking at a point at the focus depth (2 m at
// least), the picture's up being -y.
- (void)uniforms:(AUSharpUniforms *)u size:(CGSize)size {
    AUSharpScene *s = _scene;
    double diag = sqrt(pow(s.width / s.focal, 2) + pow(s.height / s.focal, 2));
    double reach = 0.04 * AUNumber(AUKeySharpSwing, 1.0) * diag * s.zNear * _strength;
    double ex = _tilt.x, ey = _tilt.y;
    if ([AUSharpRenderer swaying] && _strength > 0) {
        double period = MAX(2.0, AUNumber(AUKeySharpSwayPeriod, 8.0)), amount = AUNumber(AUKeySharpSwayAmount, 0.5);
        double phase = fmod(CACurrentMediaTime(), period) / period * 2 * M_PI;
        ex += sin(phase) * amount;
        ey += cos(phase) * amount * 0.6;
    }
    double eye[3] = {ex * reach, ey * reach, 0};
    double look[3] = {0, 0, MAX(2.0, s.zFocus)};
    double up[3] = {0, -1, 0};
    double f[3] = {look[0] - eye[0], look[1] - eye[1], look[2] - eye[2]};
    normalize3(f);
    double r[3], d[3];
    cross3(f, up, r);
    normalize3(r);
    cross3(f, r, d);
    double *rows[3] = {r, d, f};
    float *out[3] = {u->r0, u->r1, u->r2};
    for (int k = 0; k < 3; k++) {
        out[k][0] = (float)rows[k][0];
        out[k][1] = (float)rows[k][1];
        out[k][2] = (float)rows[k][2];
        out[k][3] = (float)-(rows[k][0] * eye[0] + rows[k][1] * eye[1] + rows[k][2] * eye[2]);
    }
    double zoom = MAX(1.0, AUNumber(AUKeySharpZoom, 1.06));
    u->f[0] = (float)(s.focal * size.width / s.width * zoom);
    u->f[1] = (float)(s.focal * size.height / s.height * zoom);
    u->c[0] = (float)(size.width / 2);
    u->c[1] = (float)(size.height / 2);
    u->size[0] = (float)size.width;
    u->size[1] = (float)size.height;
    u->eps = (float)MAX(0, AUNumber(AUKeySharpSmooth, 0.3));
    u->pad = 0;
}

- (void)render {
    AUSharpScene *scene = _scene;
    id<MTLRenderPipelineState> pipeline = [AUSharpRenderer pipeline];
    CGSize size = _layer.drawableSize;
    if (!scene.buffer || !pipeline || size.width < 1) return;
    id<CAMetalDrawable> drawable = [_layer nextDrawable];
    if (!drawable) return;
    AUSharpUniforms u;
    [self uniforms:&u size:size];
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = drawable.texture;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
    id<MTLCommandBuffer> buffer = [_queue commandBuffer];
    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:pipeline];
    [encoder setVertexBuffer:scene.buffer offset:0 atIndex:0];
    [encoder setVertexBytes:&u length:sizeof u atIndex:1];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:scene.count];
    [encoder endEncoding];
    [buffer presentDrawable:drawable];
    if (++_frames % 300 == 1) {
        [buffer addCompletedHandler:^(id<MTLCommandBuffer> done) {
            AUStatRecord(@"sharp.frame", (done.GPUEndTime - done.GPUStartTime) * 1000);
        }];
    }
    [buffer commit];
    if (_layer.hidden) {
        // Shown once the first frame is in, so the still cover under it never blinks black.
        __weak CAMetalLayer *layer = _layer;
        __weak AUSharpScene *drawn = scene;
        __weak AUSharpRenderer *weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (drawn && weakSelf.scene == drawn) layer.hidden = NO;
        });
    }
    AUCountFrame();
}

@end
