interface I {}
class Main {
    static function get():Null<I> {
        return null;
    }
    static function main() {
        trace(get() == null);
    }
}
