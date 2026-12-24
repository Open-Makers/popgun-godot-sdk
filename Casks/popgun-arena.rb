cask "popgun-arena" do
  version "0.19.0"
  sha256 "a1de6758ea7e761830d13f4f3e40a5ab4804d43fafcaf026727c1ee6d8442b85"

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
