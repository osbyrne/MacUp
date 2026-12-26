{
  lib,
  stdenvNoCC,
  fetchurl,
  _7zz,
}:
stdenvNoCC.mkDerivation rec {
  pname = "macup";
  version = "1.5.0";
  src = fetchurl {
    url = "https://github.com/osbyrne/MacUp/releases/download/v${version}/MacUp.dmg";
    sha256 = "25def33e3e8eb9add204c2c69985481b96b8f4de8933f95dddbf73f80ef88074";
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
