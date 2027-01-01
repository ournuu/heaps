package bridge

import (
	"runtime"
	"sync/atomic"
	"testing"
	"time"
)

type fakeResource struct{ calls *atomic.Int32 }

func (f *fakeResource) Release() { f.calls.Add(1) }

func TestExplicitRelease(t *testing.T) {
	h := &gpuHost{resources: make(map[*resourceState]struct{})}
	var calls atomic.Int32
	r := res(h, &fakeResource{&calls})
	Close(r)
	Close(r)
	h.drain()
	if calls.Load() != 1 || len(h.resources) != 0 {
		t.Fatalf("release=%d resources=%d", calls.Load(), len(h.resources))
	}
}

func TestDroppedResourceQueued(t *testing.T) {
	h := &gpuHost{resources: make(map[*resourceState]struct{})}
	var calls atomic.Int32
	func() { r := res(h, &fakeResource{&calls}); runtime.KeepAlive(r) }()
	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		runtime.GC()
		// Only the host thread may call Release.
		if calls.Load() != 0 {
			t.Fatal("unexpected GC-thread release")
		}
		h.cleanupMu.Lock()
		n := len(h.pending)
		h.cleanupMu.Unlock()
		if n > 0 {
			h.drain()
			break
		}
		time.Sleep(time.Millisecond * 10)
	}
	if calls.Load() != 1 {
		t.Fatalf("cleanup not released: %d", calls.Load())
	}
	h.drain()
	if calls.Load() != 1 || len(h.resources) != 0 {
		t.Fatal("duplicate release")
	}
}
