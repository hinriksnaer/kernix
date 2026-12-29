# mcp-nixos -- skip one fastmcp test that fails on nixos-unstable 2026-12-28.
#
# nixpkgs builds mcp-nixos against its own Python set (mcp pinned to v1,
# because mcp v2 breaks fastmcp-slim). That makes a fastmcp nobody else
# uses, so it is not in cache.nixos.org and is built, and tested, here.
# fastmcp 3.4.7's snapshot test `test_storage_data_structure` then fails:
# the stored OAuth client record has an `issuer` field the snapshot does
# not list. It covers fastmcp's OAuth proxy, which mcp-nixos (a local
# stdio server) never uses, so only that test is skipped and the other
# ~5800 still run.
#
# Remove this file, and its line in default.nix, once nixpkgs bumps fastmcp
# or fixes the test: delete it, run `kernix check`, and keep it deleted if
# the build passes.
_final: prev: {
  mcp-nixos = prev.mcp-nixos.override {
    python3Packages = prev.python3Packages.overrideScope (_pyFinal: pyPrev: {
      fastmcp = pyPrev.fastmcp.overridePythonAttrs (old: {
        disabledTests = (old.disabledTests or []) ++ ["test_storage_data_structure"];
      });
    });
  };
}
