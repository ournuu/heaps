// Smoke tests the same flat native descriptor contract used by NativeGpuApi.
package main

import (
	"fmt"
	"heaps.local/bridge"
	"os"
	"time"
)

func main() {
	var window *bridge.Window
	if len(os.Args) > 1 && os.Args[1] == "window" {
		window = bridge.OpenWindow("Heaps Go WebGPU smoke", 160, 120, false)
		defer bridge.CloseWindow(window)
	}
	host := bridge.Open(window, false)
	defer bridge.Close(host)
	var screen *bridge.Handle
	if window != nil {
		sz := bridge.WindowSize(window)
		bridge.Configure(host, sz[0], sz[1], true)
		for i := 0; i < 120 && screen == nil; i++ {
			for bridge.WindowPoll(window) != 0 {
			}
			screen = bridge.Acquire(host)
			if screen == nil {
				time.Sleep(16 * time.Millisecond)
			}
		}
		if screen == nil {
			panic("SDL surface never acquired")
		}
	}
	shader := bridge.Shader(host, []byte(`
@vertex fn main(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
    let p = array<vec2f, 3>(vec2f(-0.8, -0.8), vec2f(0.8,-0.8),vec2f(0,0.8));
    return vec4f(p[i],0,1);
}
`))
	frag := bridge.Shader(host, []byte(`@fragment fn main() -> @location(0) vec4f {return vec4f(1,0,0,1);}`))
	layout := bridge.PipelineLayout(host, nil)
	format := int32(0x16)
	target := bridge.Texture(host, format, 2, 17, 16, 16, 1, 1)
	indices := bridge.Buffer(host, 8, 16|8, false)
	bridge.WriteBuffer(host, indices, 0, []byte{0, 0, 1, 0, 2, 0, 0, 0})
	settings := []int32{4, 1, 1, 0, 0, 0, 0, 0, 0, 8, 1, 1, 1, 8, 1, 1, 1}
	draw := func(t *bridge.Handle, f int32) {
		pipeline := bridge.RenderPipeline(host, layout, shader, frag, nil, []int32{f, 15, 0, 0, 0, 0, 0, 0}, settings, 0)
		view := bridge.View(t, 2, 1, 0, 1, 0, 1)
		encoder := bridge.Encoder(host)
		pass := bridge.RenderPass(encoder, []*bridge.Handle{view}, []int32{2, 1}, []float32{0, 0, 1, 1}, nil, nil, 1)
		bridge.SetPipeline(pass, pipeline)
		bridge.Index(pass, indices, 1)
		bridge.Draw(pass, 3, 1, 0, 0, 0)
		bridge.EndPass(pass)
		bridge.Submit(host, []*bridge.Handle{bridge.Finish(host, encoder)})
		bridge.Poll(host, true)
		bridge.Close(view)
		bridge.Close(pipeline)
	}
	draw(target, format)
	staging := bridge.Buffer(host, 4096, 1|8, false)
	enc := bridge.Encoder(host)
	bridge.CopyTextureBuffer(enc, target, staging, 16, 16, 256, 0, 0, 0, 0)
	bridge.Submit(host, []*bridge.Handle{bridge.Finish(host, enc)})
	data := make([]byte, 4096)
	if !bridge.ReadBuffer(host, staging, data) {
		panic("readback failed")
	}
	center := 8*256 + 8*4
	if data[center] != 255 || data[center+2] != 0 || data[0] != 0 || data[2] != 255 {
		panic(fmt.Sprintf("unexpected pixels %v %v", data[center:center+4], data[:4]))
	}
	fmt.Println("GO-BRIDGE-PIXEL-PASS", bridge.Backend(host))
	if screen != nil {
		draw(screen, bridge.Format(host))
		bridge.Present(host)
		bridge.Close(screen)
		fmt.Println("GO-BRIDGE-SDL-PRESENT-PASS")
	}
}
