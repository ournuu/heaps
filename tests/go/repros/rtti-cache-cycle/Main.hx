class Box {
    static var cache = new Map<{}, Int>();
    public function new() {
        cache.set(Box, 7);
    }
    public function value() return cache.get(Box);
}
class Main {
    static function main() trace(new Box().value());
}
