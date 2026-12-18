cask "popgun-arena" do
  version "0.9.0"
  sha256 "55ba20cd620ce756e87b9a2c385a92daf46f4d7d851796fe254a93d78b42f051"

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
