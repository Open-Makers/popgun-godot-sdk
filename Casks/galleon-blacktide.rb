cask "galleon-blacktide" do
  version "0.27.3"
  sha256 "30b78a4490c6639aa31f73d57b77809d8b7dfd16d82b1bbd67ef6ae6c33421fa"

  url "https://github.com/Open-Makers/popgun-godot-sdk/releases/download/v#{version}/galleon-blacktide-v#{version}-macos.zip"
  name "Galleon Blacktide"
  desc "18th-century 3-deck pirate ship Arena FPS powered by PopGun (no Godot required)"
  homepage "https://github.com/Open-Makers/popgun-godot-sdk"

  depends_on :macos

  app "Galleon Blacktide.app"

  postflight_steps do
    run "/usr/bin/xattr",
        args:         ["-dr", "com.apple.quarantine", "{{appdir}}/Galleon Blacktide.app"],
        must_succeed: false
  end

  zap trash: "~/Library/Application Support/Godot/app_userdata/Galleon Blacktide"

  caveats <<~EOS
    Galleon Blacktide is currently ad-hoc signed. If macOS Gatekeeper blocks launch:
      xattr -cr "#{appdir}/Galleon Blacktide.app"
    or open System Settings -> Privacy & Security -> Open Anyway.
  EOS
end
