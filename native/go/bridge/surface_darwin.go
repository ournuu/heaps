package bridge

import (
	t "github.com/go-webgpu/goffi/types"
	"github.com/go-webgpu/webgpu/wgpu"
	"unsafe"
)

func makeSurface(i *wgpu.Instance, w *Window) *wgpu.Surface {
	w.call("SDL_Metal_CreateView", ptr, unsafe.Pointer(&w.metal), []*t.TypeDescriptor{ptr}, unsafe.Pointer(&w.ptr))
	if w.metal == nil {
		panic("SDL_Metal_CreateView failed")
	}
	var layer unsafe.Pointer
	w.call("SDL_Metal_GetLayer", ptr, unsafe.Pointer(&layer), []*t.TypeDescriptor{ptr}, unsafe.Pointer(&w.metal))
	return must(i.CreateSurfaceFromMetalLayer(uintptr(layer)))
}
