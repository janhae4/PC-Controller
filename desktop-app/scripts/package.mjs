import path from 'node:path';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const asar = require('@electron/asar');

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const rootDir = path.resolve(__dirname, '..');
const releaseDir = path.resolve(rootDir, 'release');
const stagingDir = path.resolve(releaseDir, 'staging');
const appOutDir = path.resolve(releaseDir, 'win-unpacked');
const electronDistDir = path.resolve(rootDir, 'node_modules', 'electron', 'dist');

console.log('🚀 Starting PC Controller Desktop Packaging...');

// 1. Clean release directory
if (fs.existsSync(stagingDir)) {
  fs.rmSync(stagingDir, { recursive: true, force: true });
}
try {
  if (fs.existsSync(releaseDir)) {
    console.log('🧹 Cleaning old release files...');
    fs.rmSync(releaseDir, { recursive: true, force: true });
  }
} catch (e) {
  console.warn('⚠️ Could not remove entire release dir (locked by OS), continuing with in-place overwrite...');
}
fs.mkdirSync(stagingDir, { recursive: true });
fs.mkdirSync(appOutDir, { recursive: true });

// 2. Prepare staging directory
console.log('📦 Staging files for ASAR archive...');

// Copy package.json
const pkg = JSON.parse(fs.readFileSync(path.join(rootDir, 'package.json'), 'utf8'));
const minimalPkg = {
  name: pkg.name,
  version: pkg.version,
  main: 'dist-electron/index.js',
  type: 'module',
  dependencies: {
    koffi: pkg.dependencies?.koffi || '^2.9.2'
  }
};
fs.writeFileSync(path.join(stagingDir, 'package.json'), JSON.stringify(minimalPkg, null, 2));

// Copy dist, renderer, public and dist-electron
fs.cpSync(path.join(rootDir, 'dist'), path.join(stagingDir, 'dist'), { recursive: true });
fs.cpSync(path.join(rootDir, 'dist'), path.join(stagingDir, 'renderer'), { recursive: true });
if (fs.existsSync(path.join(rootDir, 'public'))) {
  fs.cpSync(path.join(rootDir, 'public'), path.join(stagingDir, 'public'), { recursive: true });
}
fs.cpSync(path.join(rootDir, 'dist-electron'), path.join(stagingDir, 'dist-electron'), { recursive: true });

// Copy native node modules
const modulesToCopy = ['koffi', 'bufferutil', 'utf-8-validate'];
const stagingNodeModules = path.join(stagingDir, 'node_modules');
fs.mkdirSync(stagingNodeModules, { recursive: true });

for (const mod of modulesToCopy) {
  const modPath = path.join(rootDir, 'node_modules', mod);
  if (fs.existsSync(modPath)) {
    const realModPath = fs.realpathSync(modPath);
    fs.cpSync(realModPath, path.join(stagingNodeModules, mod), { recursive: true, dereference: true });
  }
}

// 3. Copy Electron binaries
console.log('⚡ Copying Electron runtime binaries...');
fs.cpSync(electronDistDir, appOutDir, { recursive: true });

// Rename electron.exe -> PC Controller.exe
const defaultExe = path.join(appOutDir, 'electron.exe');
const targetExe = path.join(appOutDir, 'PC Controller.exe');
if (fs.existsSync(defaultExe)) {
  fs.renameSync(defaultExe, targetExe);
}

// 4. Create ASAR package with native modules unpacked
console.log('🔒 Packaging into ASAR with unpacked native C-FFI modules...');
const asarTarget = path.join(appOutDir, 'resources', 'app.asar');
const defaultAppAsar = path.join(appOutDir, 'resources', 'default_app.asar');
try {
  if (fs.existsSync(defaultAppAsar)) {
    fs.rmSync(defaultAppAsar, { force: true });
  }
} catch {}

await asar.createPackageWithOptions(stagingDir, asarTarget, {
  unpack: '**/node_modules/{koffi,bufferutil,utf-8-validate}/**/*'
});

// Also copy native koffi binaries to resources/build/koffi for additional fallback
const koffiSource = path.join(rootDir, 'node_modules', 'koffi');
if (fs.existsSync(koffiSource)) {
  const sourceKoffi = fs.realpathSync(koffiSource);
  const resourcesBuildKoffi = path.join(appOutDir, 'resources', 'build', 'koffi');
  fs.mkdirSync(resourcesBuildKoffi, { recursive: true });
  if (fs.existsSync(path.join(sourceKoffi, 'build', 'koffi'))) {
    fs.cpSync(path.join(sourceKoffi, 'build', 'koffi'), resourcesBuildKoffi, { recursive: true });
  }
}

// Clean staging
fs.rmSync(stagingDir, { recursive: true, force: true });

console.log('✅ Packaging complete!');
console.log(`📁 Binary Output Directory: ${appOutDir}`);
console.log(`🎯 Executable: ${targetExe}`);
