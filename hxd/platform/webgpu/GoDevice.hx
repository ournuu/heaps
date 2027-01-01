package hxd.platform.webgpu;

#if (go && !macro)
import go.Pointer;
import go.github_com.go_webgpu.webgpu.Wgpu;
import go.github_com.go_webgpu.webgpu.wgpu.Adapter;
import go.github_com.go_webgpu.webgpu.wgpu.Device;
import go.github_com.go_webgpu.webgpu.wgpu.Instance;
import go.github_com.go_webgpu.webgpu.wgpu.BackendType;

/** The initial, headless Go device host. Uses hx2go-generated externs, not CGO or HDLLs. */
final class GoDevice {
    public final device:Pointer<Device>;
    public final backend:BackendType;

    final instance:Pointer<Instance>;
    final adapter:Pointer<Adapter>;
    var disposed = false;

    function new(instance:Pointer<Instance>, adapter:Pointer<Adapter>, device:Pointer<Device>, backend:BackendType) {
        this.instance = instance;
        this.adapter = adapter;
        this.device = device;
        this.backend = backend;
    }

    public static function open():GoDevice {
        Wgpu.init().sure();
        var instance = Wgpu.createInstance(null).sure();
        var adapter:Pointer<Adapter> = null;
        var device:Pointer<Device> = null;
        try {
            adapter = instance.requestAdapter(null).sure();
            var info = adapter.info().sure();
            device = adapter.requestDevice(null).sure();
            return new GoDevice(instance, adapter, device, info.backendType);
        } catch (error:Dynamic) {
            if (device != null) device.release();
            if (adapter != null) adapter.release();
            instance.release();
            throw error;
        }
    }

    public function dispose() {
        if (disposed) return;
        disposed = true;
        device.release();
        adapter.release();
        instance.release();
    }
}
#end
