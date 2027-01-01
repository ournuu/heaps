import hxsl.Ast;

/** HXSL affine Mat3x4 multiply must work both as an expression and as *=,
    including indexed and swizzled destinations. */
class WgslAffineAssignTest {
    static function v(id:Int,name:String,type:hxsl.Ast.Type):TExpr {
        return {e:TVar({id:id,name:name,type:type,kind:Local}),t:type,p:null};
    }
    static function assign(a:TExpr,b:TExpr):String {
        var out=new hxsl.WgslOut(0);
        return @:privateAccess out.stmt({e:TBinop(OpAssignOp(OpMult),a,b),t:a.t,p:null});
    }
    static function main() {
        var vec=v(1,"pos",TVec(3,VFloat));
        var mat=v(2,"matrix",TMat3x4);
        var plain=assign(vec,mat);
        if(plain.indexOf("vec4f((*_lhs0),1.0) * v2_matrix")<0 || plain.indexOf("*=")>=0)
            throw plain;
        var arr=v(3,"points",TArray(TVec(3,VFloat),SConst(8)));
        var idx=v(4,"index",TInt);
        var element:TExpr={e:TArray(arr,idx),t:vec.t,p:null};
        var indexed=assign(element,mat);
        if(indexed.split("v4_index").length!=2) throw indexed;
        var vec4=v(5,"value",TVec(4,VFloat));
        var swizzle:TExpr={e:TSwiz(vec4,[Z,Y,X]),t:vec.t,p:null};
        var swizzled=assign(swizzle,mat);
        if(swizzled.indexOf("vec4f((*_lhs0).zyx,1.0)")<0 ||
            swizzled.indexOf("(*_lhs0).z = _rhs1.x;")<0 ||
            swizzled.indexOf("(*_lhs0).x = _rhs1.z;")<0) throw swizzled;
        Sys.println("WGSL-AFFINE-ASSIGN-PASS");
    }
}
