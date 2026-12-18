cask "popgun-killhouse" do
  version "0.9.1"
  sha256 "1529ba9409558788109512d239587e19b2ebe05e1e3259fc7c1883ff40d308ba"

  url "https://github.com/Open-Makers/popgun-godot-sdk/releases/download/v#{version}/popgun-killhouse-v#{version}-macos.zip"
  name "PopGun Killhouse"
  desc "Multiplayer arena FPS game powered by the PopGun engine"
  homepage "https://github.com/Open-Makers/popgun-godot-sdk"

  app "PopGun Killhouse.app"

  postflight do
    system_command "/usr/bin/xattr",
                   args: ["-dr", "com.apple.quarantine", "#{appdir}/PopGun Killhouse.app"],
                   must_succeed: false
  end

  zap trash: [
    "~/Library/Application Support/Godot/app_userdata/PopGun Killhouse",
  ]

  caveats <<~EOS
    PopGun Killhouse is currently ad-hoc signed. If macOS Gatekeeper blocks launch:
      xattr -cr "#{appdir}/PopGun Killhouse.app"
    or open System Settings -> Privacy & Security -> Open Anyway.
  EOS
end
