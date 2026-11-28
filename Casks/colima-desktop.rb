cask "colima-desktop" do
  arch arm: "arm64", intel: "x86_64"

  version "1.1.1"
  sha256 :no_check

  url "https://github.com/Codek365/colima-desktop/releases/download/v#{version}/Colima-Desktop-Native-#{version}-macos-#{arch}.dmg"
  name "Colima Desktop"
  desc "OrbStack-style desktop UI and MCP server powered by Colima and Docker"
  homepage "https://codek365.github.io/colima-desktop/"

  depends_on macos: ">= :sonoma"

  app "Colima Desktop.app"

  postflight do
    system_command "/usr/bin/xattr", args: ["-cr", "#{appdir}/Colima Desktop.app"]
  end

  zap trash: [
    "~/Library/Preferences/com.colimadesktop.app.plist",
    "~/Library/Saved Application State/com.colimadesktop.app.savedState",
  ]
end
