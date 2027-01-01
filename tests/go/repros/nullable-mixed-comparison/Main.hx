class Main {
    static function main() {
        var values:Array<Null<Int>> = [4];
        var n = values[0];
        trace(n > Math.pow(2, 32) - 1);
    }
}
