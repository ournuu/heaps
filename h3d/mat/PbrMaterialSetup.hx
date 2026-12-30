package h3d.mat;

class PbrMaterialSetup extends MaterialSetup {

	public function new(?name="PBR") {
		super(name);
	}

	override function createRenderer() : h3d.scene.Renderer {
		if( hxd.platform.Graphics.profile.checkPbrShaderModel && !h3d.Engine.getCurrent().driver.hasFeature(ShaderModel3) ) {
			hxd.platform.Runtime.print("Could not initialize PBR Driver: advanced shader support required");
			return super.createRenderer();
		}
		return new h3d.scene.pbr.Renderer(h3d.scene.pbr.Environment.getDefault());
	}

	override function createLightSystem() {
		return new h3d.scene.pbr.LightSystem();
	}

	override function createMaterial() : Material {
		return @:privateAccess new PbrMaterial();
	}

	public function gloss() {
		return true;
	}

	public static function set() {
		MaterialSetup.current = new PbrMaterialSetup();
	}

}