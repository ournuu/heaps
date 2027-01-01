interface Enabled {
    public var enabled:Bool;
}
class Parent {
    public var enabled = true;
    public function new() {}
}
class Child extends Parent implements Enabled {}
class Main {
    static function main() trace(new Child().enabled);
}
