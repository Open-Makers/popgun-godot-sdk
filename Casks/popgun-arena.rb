cask "popgun-arena" do
  version "0.7.5"
  sha256 "72462c87caeac58ab87758bfcc377b12d150654972579e14e105713dfbe0093f"

  url "https://github.com/Open-Makers/popgun-godot-sdk/releases/download/v#{version}/popgun-arena-v#{version}-macos.zip"
  name "PopGun Arena"
  desc "Standalone test game for the PopGun Multiplayer Engine (no Godot required)"
  homepage "https://github.com/Open-Makers/popgun-godot-sdk"

  app "PopGun Arena.app"

  postflight do
    system_command "/usr/bin/xattr",
                   args: ["-dr", "com.apple.quarantine", "#{appdir}/PopGun Arena.app"],
                   must_succeed: false
  end

  zap trash: [
    "~/Library/Application Support/Godot/app_userdata/PopGun Arena",
  ]

  caveats <<~EOS
    PopGun Arena is currently ad-hoc signed. If macOS Gatekeeper blocks launch:
      xattr -cr "#{appdir}/PopGun Arena.app"
    or open System Settings -> Privacy & Security -> Open Anyway.
  EOS
end
