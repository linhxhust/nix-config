# tofu-ls as OpenTofu releases it, with the schemas of common providers such as aws. With those it
# suggests the arguments of a resource without `tofu init`, which needs access to the backend.
#
# nixpkgs builds it without `go generate`, so without the schemas. That step downloads them, so it
# does not work in the sandbox. This can go when nixpkgs includes them.
{ lib, stdenvNoCC, fetchurl, tofu-ls }:
let
  version = "0.5.3";
  releases = {
    aarch64-darwin = {
      name = "Darwin_arm64";
      hash = "sha256:391d2771a501ddc9a1f6575f57346f2653ff7df82d322a13c87147f38b8e0833";
    };
    x86_64-linux = {
      name = "Linux_x86_64";
      hash = "sha256:ccf8d85881f493483c9c20ac010d320bf455fdc9dcc39ba0af515206cb488460";
    };
  };
  release = releases.${stdenvNoCC.hostPlatform.system} or null;
in
if release == null then tofu-ls else stdenvNoCC.mkDerivation {
  pname = "tofu-ls-bin";
  inherit version;

  src = fetchurl {
    url = "https://github.com/opentofu/tofu-ls/releases/download/v${version}/tofu-ls_${release.name}.tar.gz";
    inherit (release) hash;
  };
  sourceRoot = ".";

  # Changing the binary would break its signature, without which macOS does not run it.
  dontFixup = true;
  installPhase = "install -Dm755 tofu-ls $out/bin/tofu-ls";

  meta = {
    inherit (tofu-ls.meta) description homepage license mainProgram;
    platforms = lib.attrNames releases;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
