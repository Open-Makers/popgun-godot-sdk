cask "popgun-arena" do
  version "0.7.7"
  sha256 "c5e6e84aae9f8cbf1958829e32c01dc204b70f21ffcabc980af157cfe0dea9df"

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
