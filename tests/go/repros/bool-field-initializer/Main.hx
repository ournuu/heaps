typedef Profile = { var enabled:Bool; }
class Settings {
    public static var profile:Profile = { enabled: true };
}
class Box {
    public var enabled = Settings.profile.enabled;
    public function new() {}
}
class Main {
    static function main() trace(new Box().enabled);
}
