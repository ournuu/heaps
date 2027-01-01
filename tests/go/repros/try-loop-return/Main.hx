class Main {
    static function read(i:haxe.io.Input):Int {
        try {
            while (true) {
                if (i.readByte() == 255) return 1;
            }
            return 0;
        } catch (e:haxe.io.Eof) {
            return 0;
        }
    }
    static function main() {
        trace(read(new haxe.io.BytesInput(haxe.io.Bytes.ofString("a"))));
    }
}
