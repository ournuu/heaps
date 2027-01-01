import haxe.macro.Expr;

class Main {
    static macro function compressed():Expr {
        var bytes = haxe.io.Bytes.ofString("hello");
        var packed = haxe.zip.Compress.run(bytes, 9);
        var unpacked = haxe.zip.Uncompress.run(packed).toString();
        return macro $v{unpacked};
    }
    static function main() {
        trace(compressed());
    }
}
