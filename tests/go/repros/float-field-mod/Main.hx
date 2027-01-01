class Box {
    public var x:Float = 5.5;
    public function new() {}
    public function mod(y:Float):Float {
        x %= y;
        return x;
    }
}
class Main {
    static function main() {
        trace(new Box().mod(2.0));
    }
}
