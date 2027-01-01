class Box {
    public function new() {}
    public dynamic function log(?id:Int) trace(id == null ? "empty" : Std.string(id));
}
class Main {
    static function main() {
        var b = new Box();
        b.log();
        b.log(7);
    }
}
