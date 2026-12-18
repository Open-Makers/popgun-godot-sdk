cask "popgun-killhouse" do
  version "0.9.5"
  sha256 "4bf1e92472bf25961bcb63299992d3262787f24dd801aaa9588f01168806a5d3"

  url "https://github.com/Open-Makers/popgun-godot-sdk/releases/download/v#{version}/popgun-killhouse-v#{version}-macos.zip"
  name "PopGun Killhouse"
  desc "Standalone Arena FPS test game for the PopGun Multiplayer Engine (no Godot required)"
  homepage "https://github.com/Open-Makers/popgun-godot-sdk"

  depends_on :macos

  app "PopGun Killhouse.app"

  postflight_steps do
    run "/usr/bin/xattr",
        args:         ["-dr", "com.apple.quarantine", "{{appdir}}/PopGun Killhouse.app"],
        must_succeed: false
  end

  zap trash: "~/Library/Application Support/Godot/app_userdata/PopGun Killhouse"

  caveats <<~EOS
    PopGun Killhouse is currently ad-hoc signed. If macOS Gatekeeper blocks launch:
      xattr -cr "#{appdir}/PopGun Killhouse.app"
    or open System Settings -> Privacy & Security -> Open Anyway.
  EOS
end
