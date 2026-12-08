# DeepSeek Harness CLI (`dsh`): pnpm monorepo build of
# github:deepseek-ai/deepseek-harness, producing `bin/dsh`.
#
# Adapted from github:Samuka007/dsh-nix (pkgs/dsh.nix)
{
  lib,
  stdenv,
  fetchFromGitHub,
  nodejs_24,
  nodejs-slim_24,
  pnpm_11,
  fetchPnpmDeps,
  pnpmConfigHook,
  makeBinaryWrapper,
  python3,
  node-gyp,
}:
let
  nodejs = nodejs_24;
  pnpm = pnpm_11;

  # Runtime Node for dsh. Profile boot reaches Node's internal module loaders
  # through `node-addon-require-builtin`, whose prebuilt addon locates them by
  # decoding the machine code of `node::PrincipalRealm::builtin_module_require()`
  # and fails closed on anything unfamiliar. nixpkgs' default `zerocallusedregs`
  # hardening appends `xor %edi,%edi` to that getter, which the decoder rejects
  # ("x64 sysv getter is not a recognized this->field accessor"), so build a
  # Node without it. Node's own test suite is skipped to keep the rebuild short.
  runtimeNodejs = nodejs.override {
    nodejs-slim = nodejs-slim_24.overrideAttrs (old: {
      hardeningDisable = (old.hardeningDisable or [ ]) ++ [ "zerocallusedregs" ];
      doCheck = false;
    });
  };
in
stdenv.mkDerivation (finalAttrs: {
  pname = "dsh";
  version = "0.2.3-alpha.3";

  src = fetchFromGitHub {
    owner = "deepseek-ai";
    repo = "deepseek-harness";
    tag = "dsh-v${finalAttrs.version}";
    hash = "sha256-WNu1bNrifAeabphYwpQvRVq6VTvhKTXB86RzCY0DtTI=";
  };

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname version src;
    inherit pnpm;
    fetcherVersion = 5;
    hash = "sha256-pTAZhFtttSHOBtEriLeexPdNPp37j4hQc5wJyEo4n+0=";
  };

  nativeBuildInputs = [
    nodejs
    pnpm
    pnpmConfigHook
    makeBinaryWrapper
    python3
    node-gyp
  ];

  # The client build stamps the source commit into its metadata and would
  # otherwise shell out to `git rev-parse HEAD`. Keep in sync with `tag`.
  env.DSH_CLIENT_COMMIT_HASH = "841f76d";

  buildPhase = ''
    runHook preBuild
    # `build:artifacts` emits every artifact but skips the aggregate typecheck.
    pnpm run build:artifacts
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/lib/dsh $out/bin
    # The CLI resolves workspace packages through the pnpm node_modules layout
    # at runtime, so ship the built workspace together with node_modules,
    # minus repository-only tooling.
    cp -r . $out/lib/dsh
    rm -rf $out/lib/dsh/{.github,.agents,.claude,website} \
      $out/lib/dsh/node_modules/.pnpm/node_modules/@deepseek-ai/website \
      $out/lib/dsh/node_modules/.cache
    makeBinaryWrapper ${lib.getExe runtimeNodejs} $out/bin/dsh \
      --add-flags "--expose-internals" \
      --add-flags "$out/lib/dsh/apps/cli/lib/bin.js"
    runHook postInstall
  '';

  meta = {
    description = "DeepSeek Harness CLI (dsh)";
    homepage = "https://github.com/deepseek-ai/deepseek-harness";
    license = lib.licenses.mit;
    mainProgram = "dsh";
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
})
