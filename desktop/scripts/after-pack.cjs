const { execFileSync } = require("node:child_process");
const fs = require("node:fs");
const path = require("node:path");

function exists(targetPath) {
  return fs.existsSync(targetPath);
}

function signTarget(targetPath) {
  execFileSync("/usr/bin/codesign", ["--force", "--sign", "-", targetPath], {
    stdio: "inherit"
  });
}

function listEntries(dirPath) {
  if (!exists(dirPath)) return [];
  return fs.readdirSync(dirPath, { withFileTypes: true });
}

exports.default = async function afterPack(context) {
  if (context.electronPlatformName !== "darwin" || process.platform !== "darwin") {
    return;
  }

  const appName = `${context.packager.appInfo.productFilename}.app`;
  const appPath = path.join(context.appOutDir, appName);
  if (!exists(appPath)) {
    throw new Error(`afterPack expected bundle at ${appPath}`);
  }

  console.log(`[afterPack] Stripping extended attributes and signing ${appPath}`);
  execFileSync("/usr/bin/xattr", ["-cr", appPath], { stdio: "inherit" });

  const frameworksDir = path.join(appPath, "Contents", "Frameworks");
  const frameworkEntries = listEntries(frameworksDir);

  // 1. Sign nested libraries, helpers, and ShipIt inside frameworks first
  for (const entry of frameworkEntries) {
    if (!entry.name.endsWith(".framework")) continue;
    const versionsDir = path.join(frameworksDir, entry.name, "Versions");
    for (const versionEntry of listEntries(versionsDir)) {
      if (versionEntry.name === "Current") continue;
      const verPath = path.join(versionsDir, versionEntry.name);
      for (const subDirName of ["Libraries", "Helpers"]) {
        const subDir = path.join(verPath, subDirName);
        for (const item of listEntries(subDir)) {
          if (item.isFile()) {
            signTarget(path.join(subDir, item.name));
          }
        }
      }
      const shipIt = path.join(verPath, "Resources", "ShipIt");
      if (exists(shipIt)) {
        signTarget(shipIt);
      }
    }
  }

  // 2. Sign every .framework bundle
  for (const entry of frameworkEntries) {
    if (entry.name.endsWith(".framework")) {
      signTarget(path.join(frameworksDir, entry.name));
    }
  }

  // 3. Sign every helper .app bundle
  for (const entry of frameworkEntries) {
    if (entry.name.endsWith(".app")) {
      signTarget(path.join(frameworksDir, entry.name));
    }
  }

  // 4. Sign top-level .app bundle
  signTarget(appPath);

  // 5. Verify full bundle integrity strictly
  execFileSync("/usr/bin/codesign", ["--verify", "--deep", "--strict", "--verbose=2", appPath], {
    stdio: "inherit"
  });
};
