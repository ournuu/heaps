package hxd.platform;

/** Compile-time defaults for the selected backend, not the target language of scene code. */
typedef GraphicsProfile = {
	var cpuBlendshapes : Bool;
	var fixedInstanceBufferCapacity : Bool;
	var storageBuffers : Bool;
	var gpuMeshBatch : Bool;
	var fullSkinUniformBuffer : Bool;
	var tightShadowSamplers : Bool;
	var clearNonTargetTextures : Bool;
	var checkPbrShaderModel : Bool;
	var glslES : Bool;
	var dynamicCascadeLoops : Bool;
	var nativeTextureFormat : h3d.mat.Data.TextureFormat;
}

/** Factory and capabilities of the graphics implementation selected by the host. */
class Graphics {
	public static var profile(default, null) : GraphicsProfile = defaultProfile();
	public static var createDriver(default, null) : Int -> h3d.impl.Driver = defaultDriver;
	public static var supportsIndirectCount(default, null) : Void -> Bool = defaultIndirectCount;
	public static var requestFeature(default, null) : h3d.impl.Driver.Feature -> Bool = defaultRequestFeature;

	/** Install a compatible driver and its capabilities before creating the engine. */
	public static function configure(factory:Int -> h3d.impl.Driver, capabilities:GraphicsProfile, ?indirectCount:Void -> Bool, ?featureRequest:h3d.impl.Driver.Feature -> Bool) {
		if( h3d.Engine.getCurrent() != null ) throw "Configure the graphics backend before creating an engine";
		createDriver = factory;
		profile = capabilities;
		supportsIndirectCount = indirectCount == null ? () -> true : indirectCount;
		requestFeature = featureRequest == null ? _ -> false : featureRequest;
	}

    public static function defaultProfile() : GraphicsProfile {
        return {
            cpuBlendshapes: true,
            fixedInstanceBufferCapacity: true,
            storageBuffers: false,
            gpuMeshBatch: false,
            fullSkinUniformBuffer: true,
            tightShadowSamplers: false,
            clearNonTargetTextures: false,
            checkPbrShaderModel: false,
            glslES: false,
            dynamicCascadeLoops: false,
            nativeTextureFormat: RGBA,
        };
    }

    static function defaultDriver(antiAlias:Int) : h3d.impl.Driver {
        #if macro
        return new h3d.impl.NullDriver();
        #elseif (hldx || hlvk || usegl || usesys || dx12)
        #error "This branch uses WebGPU exclusively; native rendering requires HashLink + SDL3 (-lib hlsdl)."
        #elseif js
        return js.Browser.supported ? new h3d.impl.WebGPUDriver() : new h3d.impl.NullDriver();
        #elseif ((hl && hlsdl) || (go && heaps_go_webgpu))
        return new h3d.impl.WebGPUDriver(#if heaps_go_headless true #else false #end);
        #else
        return new h3d.impl.NullDriver();
        #end
    }

    static function defaultRequestFeature(feature:h3d.impl.Driver.Feature) : Bool {
        return @:privateAccess h3d.impl.Driver.DriverImpl.onFeatureRequested(feature);
    }

    static function defaultIndirectCount() : Bool return false;
}
