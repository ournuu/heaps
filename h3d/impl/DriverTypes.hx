package h3d.impl;

import h3d.impl.Driver.QueryKind;

#if macro
typedef NativeGPUBuffer = {};
typedef NativeTexture = {};
typedef NativeQuery = {};
typedef NativeDriverImpl = Driver;
#elseif (js && dx12)
typedef NativeGPUBuffer = DX12Driver.BufferData;
typedef NativeTexture = h3d.impl.DX12Driver.TextureData;
typedef NativeQuery = h3d.impl.DX12Driver.QueryData;
typedef NativeDriverImpl = DX12Driver;
#elseif hlvk
typedef NativeGPUBuffer = VulkanDriver.BufferData;
typedef NativeTexture = VulkanDriver.TextureData;
typedef NativeQuery = VulkanDriver.QueryData;
typedef NativeDriverImpl = VulkanDriver;
#elseif js
typedef NativeGPUBuffer = js.html.webgl.Buffer;
typedef NativeTexture = { t : js.html.webgl.Texture, width : Int, height : Int, internalFmt : Int, pixelFmt : Int, bits : Int, bind : Int #if multidriver, driver : Driver #end };
typedef NativeQuery = {};
typedef NativeDriverImpl = GlDriver;
#elseif hlsdl
typedef NativeGPUBuffer = sdl.GL.Buffer;
typedef NativeTexture = { t : sdl.GL.Texture, width : Int, height : Int, internalFmt : Int, pixelFmt : Int, bits : Int, bind : Int #if multidriver, driver : Driver #end };
typedef NativeQuery = { q : sdl.GL.Query, kind : QueryKind };
typedef NativeDriverImpl = GlDriver;
#elseif usegl
typedef NativeGPUBuffer = haxe.GLTypes.Buffer;
typedef NativeTexture = { t : haxe.GLTypes.Texture, width : Int, height : Int, internalFmt : Int, pixelFmt : Int, bits : Int, bind : Int };
typedef NativeQuery = { q : haxe.GLTypes.Query, kind : QueryKind };
typedef NativeDriverImpl = GlDriver;
#elseif (hldx && dx12)
typedef NativeGPUBuffer = DX12Driver.BufferData;
typedef NativeTexture = h3d.impl.DX12Driver.TextureData;
typedef NativeQuery = h3d.impl.DX12Driver.QueryData;
typedef NativeDriverImpl = DX12Driver;
#elseif hldx
typedef NativeGPUBuffer = dx.Resource;
typedef NativeTexture = { res : dx.Resource, view : dx.Driver.ShaderResourceView, ?depthView : dx.Driver.DepthStencilView, ?readOnlyDepthView : dx.Driver.DepthStencilView, ?writableStencilView : dx.Driver.DepthStencilView, rt : Array<dx.Driver.RenderTargetView>, ?views : Array<dx.Driver.ShaderResourceView> };
typedef NativeQuery = {};
typedef NativeDriverImpl = Driver;
#elseif usesys
typedef NativeGPUBuffer = haxe.GraphicsDriver.GPUBuffer;
typedef NativeTexture = haxe.GraphicsDriver.Texture;
typedef NativeQuery = haxe.GraphicsDriver.Query;
typedef NativeDriverImpl = Driver;
#else
typedef NativeGPUBuffer = {};
typedef NativeTexture = {};
typedef NativeQuery = {};
typedef NativeDriverImpl = Driver;
#end
