## Keep literal validation out of the client's compile-time evaluation cache.
{.feature: "staticContracts".}
import plugins, std/unicode

proc expand(key: NifCursor): NifBuilder =
  result = createTree()
  if key.kind == StrLit:
    result.addIntLit validateUtf8(key.stringValue)
  else:
    # Wait for the template argument. A named constant still takes the checked path.
    var arg = key
    skip arg
    let witness = arg.firstChild
    let decl = findDecl(loadTypeDefinitions(), witness.symId)
    if not decl.hasMore: return needTypes(witness.symId)
    if isTypevarDecl(decl): return deferExpansion()
    result.addIntLit 0

saveTree expand(callArgs(loadPluginInput()))
