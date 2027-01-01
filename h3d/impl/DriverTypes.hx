package h3d.impl;

#if (!macro && (js || (hl && hlsdl) || (go && heaps_go_webgpu)))
typedef NativeGPUBuffer = WebGPUDriver.WebGPUBufferData;
typedef NativeTexture = WebGPUDriver.WebGPUTextureData;
typedef NativeQuery = {};
typedef NativeDriverImpl = WebGPUDriver;
#else
typedef NativeGPUBuffer = {};
typedef NativeTexture = {};
typedef NativeQuery = {};
typedef NativeDriverImpl = Driver;
#end
