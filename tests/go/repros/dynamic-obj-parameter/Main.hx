class Box<T> {
    public function new() {}
    function merge(a:T, b:T):T return b;
    public dynamic function load(parent:T, obj:T):T {
        return merge(parent, obj);
    }
}
class Main {
    static function main() {
        trace(new Box<Int>().load(1, 2));
    }
}
