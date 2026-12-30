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
		var webgl = #if (js && !dx12) true #else false #end;
		return {
			cpuBlendshapes: webgl,
			fixedInstanceBufferCapacity: webgl,
			storageBuffers: !webgl,
			gpuMeshBatch: #if ((js || hldx) && !dx12 && !hlvk) false #else true #end,
			fullSkinUniformBuffer: #if (hldx || dx12) false #else true #end,
			tightShadowSamplers: webgl,
			clearNonTargetTextures: #if ((usegl || hlsdl || js) && !dx12) true #else false #end,
			checkPbrShaderModel: #if js true #else false #end,
			glslES: #if js true #else false #end,
			dynamicCascadeLoops: #if (hldx || dx12) true #else false #end,
			nativeTextureFormat: defaultNativeFormat(),
		};
	}

	static function defaultDriver(antiAlias:Int) : h3d.impl.Driver {
		#if macro
		return new h3d.impl.NullDriver();
		#elseif (js && dx12)
		return h3d.impl.DX12Driver.inst ?? new h3d.impl.DX12Driver();
		#elseif hlvk
		return new h3d.impl.VulkanDriver();
		#elseif (js || hlsdl || usegl)
		#if js
		return js.Browser.supported ? new h3d.impl.GlDriver(antiAlias) : new h3d.impl.NullDriver();
		#else
		return new h3d.impl.GlDriver(antiAlias);
		#end
		#elseif (hldx && dx12)
		return new h3d.impl.DX12Driver();
		#elseif hldx
		return new h3d.impl.DirectXDriver();
		#elseif usesys
		return new haxe.GraphicsDriver(antiAlias);
		#else
		#if sys Sys.println #else trace #end("No output driver available." #if hl + " Compile with -lib hlsdl or -lib hldx" #end);
		return null;
		#end
	}

	static function defaultRequestFeature(feature:h3d.impl.Driver.Feature) : Bool {
		return @:privateAccess h3d.impl.Driver.DriverImpl.onFeatureRequested(feature);
	}

	static function defaultIndirectCount() : Bool {
		#if (hlsdl && !hlvk && !macro)
		return h3d.impl.GlDriver.hasMultiIndirectCount;
		#else
		return true;
		#end
	}

	static function defaultNativeFormat() : h3d.mat.Data.TextureFormat {
		#if (usesys && !hlvk && !hldx && !hlsdl && !usegl && !macro)
		return haxe.GraphicsDriver.nativeFormat;
		#else
		return RGBA;
		#end
	}
}
