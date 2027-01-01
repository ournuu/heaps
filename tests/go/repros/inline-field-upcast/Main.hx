class Base {
    public var parent:Base;
    public function new(?parent:Base) this.parent = parent;
    public function removeChild(child:Base) trace(child != null);
    public inline function remove() {
        if (this != null && parent != null) parent.removeChild(this);
    }
}
class Child extends Base {}
class Owner {
    var child:Child;
    public function new() child = new Child(new Base());
    public function clear() {
        if (child != null) {
            child.remove();
            child = null;
        }
    }
}
class Main {
    static function main() new Owner().clear();
}
