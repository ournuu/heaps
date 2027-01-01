class Base {
    public var parent:Base;
    public function new(?parent:Base) this.parent = parent;
    public function removeChild(child:Base) trace(child != null);
    public inline function remove() {
        if (this != null && parent != null) parent.removeChild(this);
    }
}
class Child extends Base {}
class Main {
    static function main() {
        var child = new Child(new Base());
        child.remove();
    }
}
