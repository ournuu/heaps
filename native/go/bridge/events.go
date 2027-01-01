package bridge

import (
	"encoding/binary"
	t "github.com/go-webgpu/goffi/types"
	"math"
	"unsafe"
)

// SDL3's 64-bit event layout (SDL 3.2+); copy the scalar fields of
// the 128-byte ABI union before polling again.
type WindowEvent struct {
	Kind, Key, Scan, Button int32
	X, Y, Wheel             float64
}

func decodeWindowEvent(event *[128]byte) *WindowEvent {
	u32 := func(i int) uint32 { return binary.LittleEndian.Uint32(event[i : i+4]) }
	f32 := func(i int) float64 { return float64(math.Float32frombits(u32(i))) }
	e := &WindowEvent{Kind: int32(u32(0))}
	switch e.Kind {
	case 0x300, 0x301:
		e.Scan = int32(u32(24))
		e.Key = int32(u32(28))
	case 0x400:
		e.X = f32(28)
		e.Y = f32(32)
	case 0x401, 0x402:
		e.Button = int32(event[24])
		e.X = f32(28)
		e.Y = f32(32)
	case 0x403:
		e.Wheel = -f32(28)
		if u32(32) == 1 {
			e.Wheel = -e.Wheel
		}
		e.X = f32(36)
		e.Y = f32(40)
	}
	return e
}
func NextWindowEvent(w *Window) *WindowEvent {
	var raw [128]byte
	p := unsafe.Pointer(&raw[0])
	var ok uint8
	w.call("SDL_PollEvent", b8, unsafe.Pointer(&ok), []*t.TypeDescriptor{ptr}, unsafe.Pointer(&p))
	if ok == 0 {
		return nil
	}
	return decodeWindowEvent(&raw)
}
func WindowFullscreen(w *Window, enabled bool) bool {
	var b, ok uint8
	if enabled {
		b = 1
	}
	w.call("SDL_SetWindowFullscreen", b8, unsafe.Pointer(&ok), []*t.TypeDescriptor{ptr, b8}, unsafe.Pointer(&w.ptr), unsafe.Pointer(&b))
	return ok != 0
}
