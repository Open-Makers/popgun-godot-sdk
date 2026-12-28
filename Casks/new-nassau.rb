cask "new-nassau" do
  version "0.24.1"
  sha256 "1fdccf41d84e33020e2b5cc2613f2fa451cabefce2d141598a6b3ed3870526d5"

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
