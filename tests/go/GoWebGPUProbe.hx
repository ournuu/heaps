import go.github_com.go_webgpu.webgpu.Wgpu;
import go.github_com.go_webgpu.webgpu.wgpu.*;
import go.github_com.gogpu.gputypes.Extent3D;
import go.github_com.gogpu.gputypes.Origin3D;
import go.Syntax;
import hxd.platform.webgpu.GoDevice;

/** Verifies generated Go externs, an offscreen render pass and exact GPU readback. */
class GoWebGPUProbe {
    static function main() {
        var host = GoDevice.open();
        var device = host.device;

        var shader = device.createShaderModuleWGSL("
            @vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
                let p = array<vec2f, 3>(vec2f(-0.8, -0.8), vec2f(0.8, -0.8), vec2f(0.0, 0.8));
                return vec4f(p[i], 0.0, 1.0);
            }
            @fragment fn fs() -> @location(0) vec4f { return vec4f(1.0, 0.0, 0.0, 1.0); }
        ").sure();
        var format = Wgpu.textureFormatRGBA8Unorm;
        var pipeline = device.createRenderPipelineSimple(null, shader, "vs", shader, "fs", format).sure();
        var size = new Extent3D(16, 16, 1);
        var td = new TextureDescriptor("", Syntax.code("{0} | {1}", Wgpu.textureUsageRenderAttachment, Wgpu.textureUsageCopySrc),
            Wgpu.textureDimension2D, size, format, 1, 1);
        var target = device.createTexture(td).sure();
        var view = target.createView(null).sure();
        var bd = new BufferDescriptor("", Syntax.code("{0} | {1}", Wgpu.bufferUsageCopyDst, Wgpu.bufferUsageMapRead), 4096);
        var staging = device.createBuffer(bd).sure();
        var encoder = device.createCommandEncoder(null).sure();
        var attachment = new RenderPassColorAttachment(view, null, Wgpu.loadOpClear, Wgpu.storeOpStore, new Color(0.0, 0.0, 1.0, 1.0));
        var desc = new RenderPassDescriptor("", [attachment]);
        var pass = encoder.beginRenderPass(desc).sure();
        pass.setPipeline(pipeline);
        pass.draw(3, 1, 0, 0);
        pass.end();
        pass.release();
        var region = new BufferTextureCopy(new ImageDataLayout(0, 256, 16),
            new ImageCopyTexture(target, 0, new Origin3D(), Wgpu.textureAspectAll), size);
        encoder.copyTextureToBuffer(target, staging, [region]);
        var cmd = encoder.finish().sure();
        device.queue().submit(cmd).sure();
        staging.mapAsyncBlocking(device, Wgpu.mapModeRead, 0, 4096).sure();
        var mapped = staging.mappedRange(0, 4096).sure();
        var data:haxe.io.Bytes = mapped.bytes();
        var center = 8 * 256 + 8 * 4;
        if (data.get(center) != 255 || data.get(center + 2) != 0 || data.get(0) != 0 || data.get(2) != 255)
            throw "Unexpected triangle/background pixels";
        staging.unmap().sure();
        cmd.release();
        encoder.release();
        staging.release();
        view.release();
        target.release();
        pipeline.release();
        shader.release();
        Sys.println("HEAPS-GO-WEBGPU-PIXEL-PASS: backend=" + host.backend);
        host.dispose();
        host.dispose();
    }
}
