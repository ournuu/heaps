package h3d.impl;

#if (!macro && (js || (hl && hlsdl) || (go && heaps_go_webgpu)))
typedef NativeGPUBuffer = WebGPUDriver.WebGPUBufferData;
typedef NativeTexture = WebGPUDriver.WebGPUTextureData;
#if (hl && heaps_webgpu_timestamps)
typedef NativeQuery = WebGPUDriver.WebGPUTimestampQuery;
#else
typedef NativeQuery = {};
#end
typedef NativeDriverImpl = WebGPUDriver;
#else
typedef NativeGPUBuffer = {};
typedef NativeTexture = {};
typedef NativeQuery = {};
typedef NativeDriverImpl = Driver;
#end
