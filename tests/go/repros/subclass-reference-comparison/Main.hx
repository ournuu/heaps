class Base { public function new() {} }
class Child extends Base {}
typedef ChildAlias = Child;
class Main {
    static function main() {
        var child:ChildAlias = new Child();
        var base:Base = child;
        trace(child == base);
    }
}
