interface Link {
    public var next:Link;
}
class Node implements Link {
    public var next:Link;
    public function new() {}
}
class Main {
    static function empty(n:Link) return n.next == null;
    static function main() trace(empty(new Node()));
}
