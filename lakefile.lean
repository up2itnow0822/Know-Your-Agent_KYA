import Lake
open Lake DSL

package «webmcp-id» where
  version := v!"2.1.0"
  moreLinkArgs := #["-l:libsodium.so.23", "-l:libsqlite3.so.0", "-L" ++ (get_config? leanlib).getD "/usr/local/lib"]

lean_lib AgentId

extern_lib libagentio pkg := do
  let mut objs := #[]
  for name in ["crypto", "storage"] do
    let src ← inputTextFile (pkg.dir / "native" / (name ++ ".c"))
    let obj ← buildO (pkg.buildDir / "native" / (name ++ ".o")) src
      #["-isystem", (← getLeanIncludeDir).toString] #["-O2", "-fPIC", "-Wall", "-Wextra", "-Werror",
        "-fstack-protector-strong", "-D_FORTIFY_SOURCE=2"]
    objs := objs.push obj
  buildStaticLib (pkg.staticLibDir / nameToStaticLib "agentio") objs

@[default_target]
lean_exe «agent-id» where
  root := `Main

@[test_driver]
lean_exe acceptance where
  root := `Acceptance
