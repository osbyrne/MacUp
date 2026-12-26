{
  lib,
  stdenvNoCC,
  fetchurl,
  _7zz,
}:
stdenvNoCC.mkDerivation rec {
  pname = "macup";
  version = "1.5.1";
  src = fetchurl {
    url = "https://github.com/osbyrne/MacUp/releases/download/v${version}/MacUp.dmg";
    sha256 = "dc8570ac85d209b33d98e9a86069ebc69a60f5484d5a4311a652e873debe3372";
  };

  # Release images use APFS. Extract only the signed app, skipping the Applications link.
  unpackPhase = ''
    ${_7zz}/bin/7zz x "$src" MacUp.app
  '';
  # Preserve the release signature and sealed resources.
  dontFixup = true;
  installPhase = ''
    mkdir -p "$out/Applications" "$out/bin"
    test -x MacUp.app/Contents/MacOS/MacUp
    test -x MacUp.app/Contents/MacOS/lidlock
    cp -R MacUp.app "$out/Applications/"
    ln -s ../Applications/MacUp.app/Contents/MacOS/MacUp "$out/bin/MacUp"
  '';

  meta = {
    description = "Keep your Mac awake with the lid closed";
    homepage = "https://github.com/osbyrne/MacUp";
    mainProgram = "MacUp";
    platforms = [ "aarch64-darwin" ];
  };
}
