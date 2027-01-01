package bridge

import (
	"encoding/binary"
	"fmt"
	"github.com/go-webgpu/goffi/ffi"
	t "github.com/go-webgpu/goffi/types"
	"os"
	"runtime"
	"unsafe"
)

type Window struct {
	ptr    unsafe.Pointer
	metal  unsafe.Pointer
	lib    unsafe.Pointer
	calls  map[string]*sdlProc
	closed bool
}
type sdlProc struct {
	ptr unsafe.Pointer
	cif t.CallInterface
}

func (w *Window) call(name string, ret *t.TypeDescriptor, result unsafe.Pointer, args []*t.TypeDescriptor, values ...unsafe.Pointer) {
	p := w.calls[name]
	if p == nil {
		p = &sdlProc{ptr: must(ffi.GetSymbol(w.lib, name))}
		check(ffi.PrepareCallInterface(&p.cif, t.DefaultCall, ret, args))
		w.calls[name] = p
	}
	_, err := ffi.CallFunction(&p.cif, p.ptr, result, values)
	check(err)
	runtime.KeepAlive(values)
}

var ptr = t.PointerTypeDescriptor
var i32 = t.SInt32TypeDescriptor
var u32 = t.UInt32TypeDescriptor
var u64 = t.UInt64TypeDescriptor
var b8 = t.UInt8TypeDescriptor
var void = t.VoidTypeDescriptor

func OpenWindow(title string, width, height int32, hidden bool) *Window {
	// SDL video and Metal surface calls must remain on the thread that owns the window.
	runtime.LockOSThread()
	w := &Window{calls: make(map[string]*sdlProc)}
	defer func() {
		if e := recover(); e != nil {
			w.close()
			panic(e)
		}
	}()
	names := []string{os.Getenv("HEAPS_SDL3_PATH")}
	switch runtime.GOOS {
	case "darwin":
		names = append(names, besideExecutable("libSDL3.dylib"), "libSDL3.dylib", "/opt/homebrew/lib/libSDL3.dylib", "/usr/local/lib/libSDL3.dylib")
	case "windows":
		names = append(names, besideExecutable("SDL3.dll"), "SDL3.dll")
	default:
		names = append(names, besideExecutable("libSDL3.so.0"), besideExecutable("libSDL3.so"), "libSDL3.so.0", "libSDL3.so")
	}
	var err error
	for _, n := range names {
		if n != "" {
			w.lib, err = ffi.LoadLibrary(n)
			if err == nil {
				break
			}
		}
	}
	if w.lib == nil {
		panic(fmt.Errorf("SDL3 load failed: %w (set HEAPS_SDL3_PATH)", err))
	}
	initFlag := uint32(0x20)
	var ok uint8
	w.call("SDL_Init", b8, unsafe.Pointer(&ok), []*t.TypeDescriptor{u32}, unsafe.Pointer(&initFlag))
	if ok == 0 {
		panic("SDL_Init video failed")
	}
	flags := uint64(0x20)
	if hidden {
		flags |= 0x8
	}
	if runtime.GOOS == "darwin" {
		flags |= 0x20000000
	}
	name := append([]byte(title), 0)
	cname := unsafe.Pointer(&name[0])
	w.call("SDL_CreateWindow", ptr, unsafe.Pointer(&w.ptr), []*t.TypeDescriptor{ptr, i32, i32, u64}, unsafe.Pointer(&cname), unsafe.Pointer(&width), unsafe.Pointer(&height), unsafe.Pointer(&flags))
	runtime.KeepAlive(name)
	if w.ptr == nil {
		panic("SDL_CreateWindow failed")
	}
	return w
}
func (w *Window) close() {
	if w.closed {
		return
	}
	w.closed = true
	if w.metal != nil {
		w.call("SDL_Metal_DestroyView", void, nil, []*t.TypeDescriptor{ptr}, unsafe.Pointer(&w.metal))
		w.metal = nil
	}
	if w.ptr != nil {
		w.call("SDL_DestroyWindow", void, nil, []*t.TypeDescriptor{ptr}, unsafe.Pointer(&w.ptr))
		w.ptr = nil
	}
	if w.lib != nil {
		w.call("SDL_Quit", void, nil, nil)
		check(ffi.FreeLibrary(w.lib))
		w.lib = nil
	}
	runtime.UnlockOSThread()
}
func CloseWindow(w *Window) {
	if w != nil {
		w.close()
	}
}
func WindowSize(w *Window) []int32 {
	var x, y int32
	px, py := unsafe.Pointer(&x), unsafe.Pointer(&y)
	var ok uint8
	w.call("SDL_GetWindowSizeInPixels", b8, unsafe.Pointer(&ok), []*t.TypeDescriptor{ptr, ptr, ptr}, unsafe.Pointer(&w.ptr), unsafe.Pointer(&px), unsafe.Pointer(&py))
	if ok == 0 {
		panic("SDL_GetWindowSizeInPixels failed")
	}
	return []int32{x, y}
}
func WindowResize(w *Window, width, height int32) {
	var ok uint8
	w.call("SDL_SetWindowSize", b8, unsafe.Pointer(&ok), []*t.TypeDescriptor{ptr, i32, i32}, unsafe.Pointer(&w.ptr), unsafe.Pointer(&width), unsafe.Pointer(&height))
	if ok == 0 {
		panic("SDL_SetWindowSize failed")
	}
}
func WindowTitle(w *Window, title string) {
	s := append([]byte(title), 0)
	p := unsafe.Pointer(&s[0])
	var ok uint8
	w.call("SDL_SetWindowTitle", b8, unsafe.Pointer(&ok), []*t.TypeDescriptor{ptr, ptr}, unsafe.Pointer(&w.ptr), unsafe.Pointer(&p))
	runtime.KeepAlive(s)
	if ok == 0 {
		panic("SDL_SetWindowTitle failed")
	}
}
func WindowPoll(w *Window) int32 {
	var event [128]byte
	p := unsafe.Pointer(&event[0])
	var ok uint8
	w.call("SDL_PollEvent", b8, unsafe.Pointer(&ok), []*t.TypeDescriptor{ptr}, unsafe.Pointer(&p))
	if ok == 0 {
		return 0
	}
	return int32(binary.LittleEndian.Uint32(event[:4]))
}
func (w *Window) properties() uint32 {
	var p uint32
	w.call("SDL_GetWindowProperties", u32, unsafe.Pointer(&p), []*t.TypeDescriptor{ptr}, unsafe.Pointer(&w.ptr))
	return p
}
func (w *Window) pointerProperty(props uint32, key string) uintptr {
	b := append([]byte(key), 0)
	p := unsafe.Pointer(&b[0])
	var fallback, result unsafe.Pointer
	w.call("SDL_GetPointerProperty", ptr, unsafe.Pointer(&result), []*t.TypeDescriptor{u32, ptr, ptr}, unsafe.Pointer(&props), unsafe.Pointer(&p), unsafe.Pointer(&fallback))
	runtime.KeepAlive(b)
	return uintptr(result)
}
func (w *Window) numberProperty(props uint32, key string) uint64 {
	b := append([]byte(key), 0)
	p := unsafe.Pointer(&b[0])
	var fallback, result uint64
	w.call("SDL_GetNumberProperty", u64, unsafe.Pointer(&result), []*t.TypeDescriptor{u32, ptr, u64}, unsafe.Pointer(&props), unsafe.Pointer(&p), unsafe.Pointer(&fallback))
	runtime.KeepAlive(b)
	return result
}
