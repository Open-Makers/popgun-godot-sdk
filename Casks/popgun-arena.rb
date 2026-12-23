cask "popgun-arena" do
  version "0.18.1"
  sha256 "3af3dd99765846afa26fd902f7c180cc16cc59aadd7f1f6d1cd00c204f1cd3ac"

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
