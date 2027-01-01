package bridge

import (
	"encoding/binary"
	"math"
	"testing"
)

func TestDecodeKeyboardMouse(t *testing.T) {
	var raw [128]byte
	put := func(i int, v uint32) { binary.LittleEndian.PutUint32(raw[i:], v) }
	put(0, 0x300)
	put(24, 4)
	put(28, 'a')
	e := decodeWindowEvent(&raw)
	if e.Kind != 0x300 || e.Scan != 4 || e.Key != 'a' {
		t.Fatalf("bad key: %+v", e)
	}
	put(0, 0x401)
	raw[24] = 3
	put(28, math.Float32bits(20.5))
	put(32, math.Float32bits(50.25))
	e = decodeWindowEvent(&raw)
	if e.Button != 3 || e.X != 20.5 || e.Y != 50.25 {
		t.Fatalf("bad mouse: %+v", e)
	}
	put(0, 0x403)
	put(28, math.Float32bits(2.5))
	put(32, 1)
	put(36, math.Float32bits(1))
	put(40, math.Float32bits(2))
	e = decodeWindowEvent(&raw)
	if e.Wheel != 2.5 || e.X != 1 || e.Y != 2 {
		t.Fatalf("bad wheel: %+v", e)
	}
}
