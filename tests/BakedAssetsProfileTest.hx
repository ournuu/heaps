import hxd.fs.Convert;
import hxd.fs.FileConverter;

private class TestConverter extends Convert {
    public function new() { super("input","testbaked"); }
}

/** The opt-in baked-assets profile removes only builtin runtime converters.
    Explicit custom registration and normal local filesystem rules survive. */
class BakedAssetsProfileTest {
    static function main() {
        var registry = @:privateAccess Convert.converts;
        #if heaps_prebaked_assets
        if(registry.exists("hmd") || registry.exists("bfnt"))
            throw "Builtin runtime converters unexpectedly retained";
        #else
        if(!registry.exists("hmd") || !registry.exists("bfnt"))
            throw "Builtin converters missing from default profile";
        #end
        Convert.register(new TestConverter());
        FileConverter.addConfig({"fs.convert":{"input":"testbaked"}});
        var converter = new FileConverter(".","test");
        if(!registry.exists("testbaked")) throw "Custom converter not retained";
        Sys.println("BAKED-ASSETS-PROFILE-PASS");
    }
}
