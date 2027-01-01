enum Mode { Read; Write; }
class Main {
    static function f(n = 0, m = 0, mode:Mode = Read) {
        trace(mode);
    }
    static function main() {
        f(Write);
    }
}
