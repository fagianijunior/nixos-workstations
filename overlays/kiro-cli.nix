# Overlay para fixar o kiro-cli numa versão mais nova que a do nixpkgs.
#
# POR QUÊ: o nixpkgs (nixos-unstable) traz kiro-cli 3.5.0. Aqui sobrescrevemos
# apenas o `kiro-cli-unwrapped` (o binário upstream com autoPatchelf). O pacote
# `kiro-cli` do nixpkgs é um wrapper FHS que depende de `kiro-cli-unwrapped`,
# então ele passa a usar a nova versão automaticamente.
#
# COMO ATUALIZAR:
#   1. Troque 'version' abaixo.
#   2. Obtenha o hash (arquivo simples, sem --unpack):
#        nix store prefetch-file --json \
#          "https://desktop-release.q.us-east-1.amazonaws.com/<VERSION>/kirocli-x86_64-linux.tar.gz"
#   3. Cole o 'sha256-...' em 'hash'.
#   4. Verifique: nix build '.#nixosConfigurations.nobita.pkgs.kiro-cli'
#
# QUANDO REMOVER: assim que o nixpkgs alcançar esta versão (ou superior).
final: prev:
let
  version = "3.7.1";
in
{
  kiro-cli-unwrapped = prev.kiro-cli-unwrapped.overrideAttrs (old: {
    inherit version;
    src = final.fetchurl {
      url = "https://desktop-release.q.us-east-1.amazonaws.com/${version}/kirocli-x86_64-linux.tar.gz";
      hash = "sha256-vA3h8Xz8ocYjz6dpZ+axPkJI3CBAdLxrBLq6fQUDK9Q=";
    };
  });
}
