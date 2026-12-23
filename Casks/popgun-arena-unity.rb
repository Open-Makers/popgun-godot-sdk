cask "popgun-arena-unity" do
  version "0.17.5"
  sha256 "c4286567a27008d8fd125bb1e65e886fea9815977193b02d8ca2c7628220984d"

  url "https://github.com/Open-Makers/popgun-godot-sdk/releases/download/v#{version}/popgun-arena-unity-v#{version}-macos.zip"
  name "PopGun Arena Unity"
  desc "Standalone Unity 6 Space Arena multiplayer game powered by PopGun"
  homepage "https://github.com/Open-Makers/popgun-godot-sdk"

  depends_on :macos

  app "PopGun Arena Unity.app"

  postflight_steps do
    run "/usr/bin/xattr",
        args:         ["-dr", "com.apple.quarantine", "{{appdir}}/PopGun Arena Unity.app"],
        must_succeed: false
  end

  zap trash: [
    "~/Library/Application Support/Open-Makers/PopGun Arena Unity",
    "~/Library/Logs/Open-Makers/PopGun Arena Unity",
    "~/Library/Preferences/gg.maxc.popgun.arena.unity.plist",
    "~/Library/Saved Application State/gg.maxc.popgun.arena.unity.savedState",
  ]

  caveats <<~EOS
    PopGun Arena Unity is currently ad-hoc signed. If macOS Gatekeeper blocks launch:
      xattr -cr "#{appdir}/PopGun Arena Unity.app"
    or open System Settings -> Privacy & Security -> Open Anyway.
  EOS
end
