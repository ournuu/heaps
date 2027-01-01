package bridge

import "github.com/go-webgpu/webgpu/wgpu"

func makeSurface(i *wgpu.Instance, w *Window) *wgpu.Surface {
	p := w.properties()
	return must(i.CreateSurfaceFromWindowsHWND(w.pointerProperty(p, "SDL.window.win32.instance"), w.pointerProperty(p, "SDL.window.win32.hwnd")))
}
