import hxd.platform.Memory;

/** Exercises platform-neutral Heaps data paths with hx2go, without a graphics device. */
class GoMemoryTest {
    static function main() {
        var src = new hxd.FloatBuffer();
        src.push(2.5);
        src.push(-7.0);
        var dst = new hxd.FloatBuffer(4);
        Memory.blitFloats(dst, 1, src, 0, 2);
        if (dst[1] != 2.5 || dst[2] != -7.0) throw "FloatBuffer copy";
        var bytes = Memory.floatsToBytes(src);
        var decoded = Memory.floatsFromBytes(bytes, 2);
        if (bytes.length != 8 || decoded[0] != 2.5 || decoded[1] != -7.0)
            throw "FloatBuffer encoding";
        var rgba = haxe.io.Bytes.alloc(8);
        Memory.fillPixels(rgba, 0, 2, 0xFF123456, 0);
        Memory.fillPixels(rgba, 0, 2, 0x00010203, 0xFF000000);
        if (rgba.getInt32(0) != 0xFF010203 || rgba.getInt32(4) != 0xFF010203)
            throw "Masked pixel fill";
        Sys.println("HEAPS-GO-MEMORY-PASS");
    }
}
