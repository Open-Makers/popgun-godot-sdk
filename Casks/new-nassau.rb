cask "new-nassau" do
  version "0.24.0"
  sha256 "270d6b8d12391371e5aedc53c730512ae7b958ff441d66737badc48ae243f682"

  url "https://github.com/Open-Makers/popgun-godot-sdk/releases/download/v#{version}/new-nassau-v#{version}-macos.zip"
  name "New Nassau"
  desc "18th-century Caribbean pirate voxel sandbox powered by PopGun (no Godot required)"
  homepage "https://github.com/Open-Makers/popgun-godot-sdk"

  depends_on :macos

  app "New Nassau.app"

  postflight_steps do
    run "/usr/bin/xattr",
        args:         ["-dr", "com.apple.quarantine", "{{appdir}}/New Nassau.app"],
        must_succeed: false
  end

  zap trash: "~/Library/Application Support/Godot/app_userdata/New Nassau"

  caveats <<~EOS
    New Nassau is currently ad-hoc signed. If macOS Gatekeeper blocks launch:
      xattr -cr "#{appdir}/New Nassau.app"
    or open System Settings -> Privacy & Security -> Open Anyway.
  EOS
end
