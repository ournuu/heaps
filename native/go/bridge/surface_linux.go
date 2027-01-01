package bridge

import "github.com/go-webgpu/webgpu/wgpu"

func makeSurface(i *wgpu.Instance, w *Window) *wgpu.Surface {
	p := w.properties()
	if d := w.pointerProperty(p, "SDL.window.wayland.display"); d != 0 {
		return must(i.CreateSurfaceFromWaylandSurface(d, w.pointerProperty(p, "SDL.window.wayland.surface")))
	}
	return must(i.CreateSurfaceFromXlibWindow(w.pointerProperty(p, "SDL.window.x11.display"), w.numberProperty(p, "SDL.window.x11.window")))
}
