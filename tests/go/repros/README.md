# Upstream hx2go reproductions

Each subdirectory contains a standalone Main.hx. Use an unmodified hx2go
checkout, not the Heaps compatibility patch. From the case directory (or
with its path passed in `-cp`):

```sh
haxe -main Main --interp
haxe -main Main -L hx2go --custom-target go=out -D go-run
```

Or run `python3 tools/go/check.py repros` at the Heaps root; it sets up a clean
scope and records both logs. To retest a new upstream revision, use
`--hx2go-rev FULL_COMMIT_SHA`. Do not add the workaround define.

Verified on unmodified hx2go
`c1c55834d1ca46c94823c098ce49abad40262b6b`, macOS arm64,
Haxe 5.0.0-preview.1+9873b03 with Go 1.27.5 and Haxe
5.0.0-preview.1+981c97c with Go 1.27.4.

| Case | Eval output | Go result |
| --- | --- | --- |
| macro-zlib | hello | macro Slice.hx: Recursive implicit cast; Array<go.Byte> should be haxe.io.BytesData |
| dynamic-obj-parameter | 2 | this.VTable undefined (type any has no field or method VTable) |
| inherited-closure | 2 | cannot use this (*Hx_Obj_child) as *Hx_Obj_base in variable declaration |
| null-upcast | true | use of untyped nil in assignment |
| float-field-mod | 1.5 | nil pointer panic in RewriteMethodAssign.hx:24, FloatMod.hx:36 |
| inline-field-upcast | true | cannot use _this (*Hx_Obj_child) as *Hx_Obj_base in removeChild argument |
| nullable-mixed-comparison | false | int32 and float64 mismatched |
| optional-skip | Write | Cannot skip non-nullable argument n (ask whether intentional) |
| try-loop-return | 0 | missing return |

Additional sample matrix repros, verified on unmodified c1c55834,
Haxe 9873b03 and Go 1.27.5:

| Case | Eval output | Go result |
| --- | --- | --- |
| float-mod-compound-field | 1.5 | this.life undefined |
| bool-field-initializer | true | dynamic field used as bool without conversion |
| subclass-reference-comparison | true | mismatched ChildAlias and Base comparison |
| rtti-cache-cycle | 7 | initialization cycle for Box RTTI |
| dynamic-optional-parameter | empty, 7 | undefined: id |
| interface-field-null-comparison | true | nil.VTable undefined |
| interface-inherited-field | true | ambiguous selector Hx_Field_enabled |
| nullable-dynamic-array-index | 2.5 | any has no field or method Len / Get |

Controls: hello, float-mod-assign, inline-upcast and null-interface pass
on both targets. They are not bugs. See tools/go/README.md for the matching
temporary engine workarounds.
