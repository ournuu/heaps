# Heaps
_High Performance Game Framework_

[![Build Status](https://travis-ci.org/HeapsIO/heaps.svg?branch=master)](https://travis-ci.org/HeapsIO/heaps)
[![](https://img.shields.io/discord/162395145352904705.svg?logo=discord)](https://discordapp.com/invite/sWCGm33)

[![Heaps.io logo](https://raw.githubusercontent.com/HeapsIO/heaps.io/master/assets/logo/logo-heaps-color.png)](http://heaps.io)

**Heaps** is a cross platform graphics engine designed for high performance games. It's designed to leverage modern GPUs that are commonly available on desktop, mobile and consoles.

This experimental fork uses **WebGPU as its only graphics API**. The platform-independent scene and shader layers above the driver are unchanged. HashLink desktop builds use SDL3 and wgpu-native, while JavaScript uses the browser's WebGPU API. See [WebGPU build and compatibility notes](WEBGPU.md).

Community
---------

Ask questions or discuss on <https://community.heaps.io>

Chat on Discord <https://discord.gg/sWCGm33> or Gitter <https://gitter.im/heapsio/Lobby>

Samples
-------

In order to compile the samples, go to the `samples` directory and run `haxe gen.hxml`, this will generate a `build` directory containing project files for all samples.

To compile:
- JavaScript: run `haxe [sample]_js.hxml` and serve the directory over localhost or HTTPS in a WebGPU-capable browser.
- HashLink: build the native module as described in [WEBGPU.md](WEBGPU.md), then run `haxe [sample]_hl.hxml` and `hl <sample>.hl`.
- No OpenGL/DirectX/Vulkan driver flags or native backend-specific rendering code are required.

Project files for [Visual Studio Code](https://code.visualstudio.com/) are also generated.

Get started!
------------
* [Installation](https://heaps.io/documentation/installation.html)
* [Live samples with source code](https://heaps.io/samples/)
* [Documentation](https://heaps.io/documentation/home.html)
* [API documentation](https://heaps.io/api/)
