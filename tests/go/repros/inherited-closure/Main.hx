class Base {
    public var x:Int = 2;
    public function new() {}
    public dynamic function calc() {
        var f = () -> x;
        return f();
    }
    public function draw() return calc();
}
class Child extends Base {
    override public function draw() {
        return super.draw();
    }
}
class Main {
    static function main() {
        trace(new Child().draw());
    }
}
