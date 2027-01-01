class Box {
    public var life:Float = 2.0;
    public var time:Float = 0.5;
    public function new() {}
    public function value(t:Float):Float return (t + this.time) % this.life;
}
class Main {
    static function main() trace(new Box().value(3.0));
}
