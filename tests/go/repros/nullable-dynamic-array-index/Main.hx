class Main {
    static function value(prop:Dynamic, idx:Int):Null<Float> {
        return prop != null ? (prop[idx] : Float) : null;
    }
    static function main() trace(value([1.5, 2.5], 1));
}
