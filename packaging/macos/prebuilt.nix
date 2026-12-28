{
  lib,
  stdenvNoCC,
  fetchurl,
  _7zz,
}:
stdenvNoCC.mkDerivation rec {
  pname = "macup";
  version = "1.6.0";
  src = fetchurl {
    url = "https://github.com/osbyrne/MacUp/releases/download/v${version}/MacUp.dmg";
    sha256 = "4a52d052291656ccde2706412536c8cc111eec763a4d29655ded966faddb2e6b";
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
    test -s MacUp.app/Contents/PlugIns/MacUpControls.appex/Contents/Resources/Metadata.appintents/extract.actionsdata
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
