cask "popgun-arena" do
  version "0.25.0"
  sha256 "906793978500f267a99dd47f1cd256925a81a2830a79b0cdbe308003658b4c31"

  url "https://github.com/Open-Makers/popgun-godot-sdk/releases/download/v#{version}/popgun-arena-v#{version}-macos.zip"
  name "PopGun Arena"
  desc "Standalone test game for the PopGun Multiplayer Engine (no Godot required)"
  homepage "https://github.com/Open-Makers/popgun-godot-sdk"

  depends_on :macos

  app "PopGun Arena.app"

  postflight_steps do
    run "/usr/bin/xattr",
        args:         ["-dr", "com.apple.quarantine", "{{appdir}}/PopGun Arena.app"],
        must_succeed: false
  end

  zap trash: "~/Library/Application Support/Godot/app_userdata/PopGun Arena"

  caveats <<~EOS
    PopGun Arena is currently ad-hoc signed. If macOS Gatekeeper blocks launch:
      xattr -cr "#{appdir}/PopGun Arena.app"
    or open System Settings -> Privacy & Security -> Open Anyway.
  EOS
end
