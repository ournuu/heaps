package hxd.impl;

class AnyProps {

	public var props(default, set) : Any;

	function set_props(p) {
		this.props = p;
		refreshProps();
		return p;
	}

	public function setDefaultProps( kind : String ) {
		props = getDefaultProps(kind);
	}

	public function getDefaultProps( ?kind : String ) : Any {
		return {};
	}

	public function loadProps( v : Dynamic ) : Any {
		return v;
	}

	public function refreshProps() {
	}

	#if editor
	public function editProps() return hxd.platform.EditorProps.defaultProps();
	#end

}
