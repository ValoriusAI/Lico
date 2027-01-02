import { execFileSync, spawnSync } from "node:child_process";
import {
  chmodSync,
  copyFileSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  statSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import process from "node:process";

export const DMG_LAYOUT = Object.freeze({
  volumeName: "Lico",
  width: 660,
  height: 420,
  windowOriginX: 240,
  windowOriginY: 180,
  titleBarHeight: 32,
  iconSize: 112,
  textSize: 13,
  appPosition: Object.freeze({ x: 185, y: 190 }),
  applicationsPosition: Object.freeze({ x: 475, y: 190 }),
  backgroundRelativeDir: ".background",
  backgroundFileName: "background.tiff",
  volumeIconFileName: ".VolumeIcon.icns",
});

const ICONSET_ENTRIES = Object.freeze([
  ["app_icon_16.png", "icon_16x16.png"],
  ["app_icon_32.png", "icon_16x16@2x.png"],
  ["app_icon_32.png", "icon_32x32.png"],
  ["app_icon_64.png", "icon_32x32@2x.png"],
  ["app_icon_128.png", "icon_128x128.png"],
  ["app_icon_256.png", "icon_128x128@2x.png"],
  ["app_icon_256.png", "icon_256x256.png"],
  ["app_icon_512.png", "icon_256x256@2x.png"],
  ["app_icon_512.png", "icon_512x512.png"],
  ["app_icon_1024.png", "icon_512x512@2x.png"],
]);

const BACKGROUND_RENDER_SWIFT = String.raw`
import AppKit
import CoreGraphics
import Foundation

let args = CommandLine.arguments
guard args.count >= 3 else {
  fputs("Usage: render <out1x.png> <out2x.png>\n", stderr)
  exit(2)
}

let logicalW: CGFloat = 660
let logicalH: CGFloat = 420
let leftCenter = CGPoint(x: 185, y: logicalH - 190)
let rightCenter = CGPoint(x: 475, y: logicalH - 190)

func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat) -> CGColor {
  CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [r / 255.0, g / 255.0, b / 255.0, a])!
}

func drawRadialGlow(
  _ ctx: CGContext,
  center: CGPoint,
  radius: CGFloat,
  inner: CGColor,
  mid: CGColor,
  outer: CGColor
) {
  let colors = [inner, mid, outer] as CFArray
  let locations: [CGFloat] = [0.0, 0.45, 1.0]
  guard let gradient = CGGradient(
    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
    colors: colors,
    locations: locations
  ) else { return }
  ctx.saveGState()
  ctx.drawRadialGradient(
    gradient,
    startCenter: center,
    startRadius: 0,
    endCenter: center,
    endRadius: radius,
    options: [.drawsAfterEndLocation]
  )
  ctx.restoreGState()
}

func drawOrbitalPad(_ ctx: CGContext, center: CGPoint, accent: (CGFloat, CGFloat, CGFloat)) {
  let innerR: CGFloat = 67
  let outerR: CGFloat = 79

  // Subtle dark glass disc behind the icon.
  ctx.saveGState()
  ctx.setFillColor(rgba(255, 255, 255, 0.032))
  ctx.addEllipse(in: CGRect(x: center.x - innerR, y: center.y - innerR, width: innerR * 2, height: innerR * 2))
  ctx.fillPath()

  // Crisp inner orbital ring.
  ctx.setStrokeColor(rgba(accent.0, accent.1, accent.2, 0.34))
  ctx.setLineWidth(1.0)
  ctx.addEllipse(in: CGRect(x: center.x - innerR, y: center.y - innerR, width: innerR * 2, height: innerR * 2))
  ctx.strokePath()

  // Subtle outer halo ring.
  ctx.setStrokeColor(rgba(accent.0, accent.1, accent.2, 0.11))
  ctx.setLineWidth(0.75)
  ctx.addEllipse(in: CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2))
  ctx.strokePath()
  ctx.restoreGState()
}

func drawLabelPill(
  _ ctx: CGContext,
  centerX: CGFloat,
  centerY: CGFloat,
  width: CGFloat,
  height: CGFloat,
  accent: (CGFloat, CGFloat, CGFloat)
) {
  let rect = CGRect(x: centerX - width / 2.0, y: centerY - height / 2.0, width: width, height: height)
  let radius = height / 2.0
  let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

  ctx.saveGState()
  // Soft luminous starlight capsule so Finder's dark icon labels read crisply over the starry sky.
  ctx.setShadow(offset: CGSize(width: 0, height: 0), blur: 10.0, color: rgba(accent.0, accent.1, accent.2, 0.28))
  ctx.setFillColor(rgba(232, 236, 252, 0.88))
  ctx.addPath(path)
  ctx.fillPath()
  ctx.restoreGState()

  ctx.saveGState()
  ctx.setStrokeColor(rgba(255, 255, 255, 0.55))
  ctx.setLineWidth(0.75)
  ctx.addPath(path)
  ctx.strokePath()
  ctx.restoreGState()
}

func drawChevron(_ ctx: CGContext, tipX: CGFloat, centerY: CGFloat, size: CGFloat, color: CGColor, lineWidth: CGFloat) {
  ctx.saveGState()
  ctx.setStrokeColor(color)
  ctx.setLineWidth(lineWidth)
  ctx.setLineCap(.round)
  ctx.setLineJoin(.round)
  ctx.beginPath()
  ctx.move(to: CGPoint(x: tipX - size * 0.72, y: centerY + size))
  ctx.addLine(to: CGPoint(x: tipX, y: centerY))
  ctx.addLine(to: CGPoint(x: tipX - size * 0.72, y: centerY - size))
  ctx.strokePath()
  ctx.restoreGState()
}

func drawSparkle(_ ctx: CGContext, center: CGPoint, arm: CGFloat, alpha: CGFloat) {
  ctx.saveGState()
  ctx.setStrokeColor(rgba(232, 236, 255, alpha))
  ctx.setLineWidth(0.8)
  ctx.setLineCap(.round)
  ctx.beginPath()
  ctx.move(to: CGPoint(x: center.x - arm, y: center.y))
  ctx.addLine(to: CGPoint(x: center.x + arm, y: center.y))
  ctx.move(to: CGPoint(x: center.x, y: center.y - arm))
  ctx.addLine(to: CGPoint(x: center.x, y: center.y + arm))
  ctx.strokePath()
  ctx.restoreGState()
}

func render(scale: CGFloat, outputPath: String) throws {
  let pxW = Int(logicalW * scale)
  let pxH = Int(logicalH * scale)
  guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: pxW,
    pixelsHigh: pxH,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
  ) else {
    throw NSError(domain: "dmg-bg", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to allocate bitmap"])
  }
  rep.size = NSSize(width: logicalW, height: logicalH)

  NSGraphicsContext.saveGraphicsState()
  guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
    throw NSError(domain: "dmg-bg", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to create context"])
  }
  NSGraphicsContext.current = nsCtx
  let ctx = nsCtx.cgContext
  ctx.setAllowsAntialiasing(true)
  ctx.setShouldAntialias(true)

  // 1. Deep nocturnal obsidian-indigo vertical space gradient (#06060C -> #0D0B1A).
  let bgColors = [
    rgba(6, 6, 12, 1.0),
    rgba(9, 8, 19, 1.0),
    rgba(13, 11, 26, 1.0),
  ] as CFArray
  let bgLocations: [CGFloat] = [0.0, 0.56, 1.0]
  if let bgGradient = CGGradient(
    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
    colors: bgColors,
    locations: bgLocations
  ) {
    ctx.drawLinearGradient(
      bgGradient,
      start: CGPoint(x: logicalW * 0.5, y: logicalH),
      end: CGPoint(x: logicalW * 0.5, y: 0),
      options: []
    )
  }

  // 2. Refined radial nebulae behind Lico (violet), Applications (sky-cyan), and zenith.
  drawRadialGlow(
    ctx,
    center: CGPoint(x: logicalW * 0.5, y: logicalH - 36),
    radius: 260,
    inner: rgba(98, 92, 186, 0.085),
    mid: rgba(74, 70, 146, 0.03),
    outer: rgba(13, 11, 26, 0.0)
  )
  drawRadialGlow(
    ctx,
    center: leftCenter,
    radius: 205,
    inner: rgba(169, 140, 246, 0.165),
    mid: rgba(138, 108, 224, 0.055),
    outer: rgba(13, 11, 26, 0.0)
  )
  drawRadialGlow(
    ctx,
    center: rightCenter,
    radius: 205,
    inner: rgba(124, 196, 250, 0.145),
    mid: rgba(92, 166, 232, 0.048),
    outer: rgba(13, 11, 26, 0.0)
  )

  // 3. Delicate deterministic starfield across upper sky and outer corners.
  var seed: UInt64 = 0x51C0_57A2_D15C_0001
  func nextUnit() -> CGFloat {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return CGFloat((seed >> 33) & 0x7FFF_FFFF) / CGFloat(0x7FFF_FFFF)
  }
  for i in 0..<72 {
    let sx = 18 + nextUnit() * (logicalW - 36)
    let sy = 18 + nextUnit() * (logicalH - 36)
    // Keep title band and center arrow quiet.
    let inTopText = sy > logicalH - 72 && sx > 160 && sx < 500
    let inArrowLane = abs(sy - leftCenter.y) < 34 && sx > 265 && sx < 395
    if inTopText || inArrowLane { continue }
    let r: CGFloat = 0.5 + nextUnit() * 0.85
    let baseAlpha: CGFloat = (sy > logicalH * 0.52 ? 0.24 : 0.12) + nextUnit() * 0.36
    let tint: CGColor
    if i % 5 == 0 {
      tint = rgba(196, 178, 255, baseAlpha)
    } else if i % 7 == 0 {
      tint = rgba(170, 222, 255, baseAlpha)
    } else {
      tint = rgba(235, 238, 255, baseAlpha)
    }
    ctx.setFillColor(tint)
    ctx.addEllipse(in: CGRect(x: sx - r, y: sy - r, width: r * 2, height: r * 2))
    ctx.fillPath()
  }
  drawSparkle(ctx, center: CGPoint(x: 68, y: logicalH - 56), arm: 4.0, alpha: 0.38)
  drawSparkle(ctx, center: CGPoint(x: 592, y: logicalH - 68), arm: 3.6, alpha: 0.34)
  drawSparkle(ctx, center: CGPoint(x: 92, y: 74), arm: 3.0, alpha: 0.26)
  drawSparkle(ctx, center: CGPoint(x: 572, y: 82), arm: 3.2, alpha: 0.28)

  // 4. Subtle orbital landing pads centered under Lico (185, 190) and Applications (475, 190).
  drawOrbitalPad(ctx, center: leftCenter, accent: (169, 140, 246))
  drawOrbitalPad(ctx, center: rightCenter, accent: (124, 196, 250))

  // 4b. Frosted starlight pills behind Finder's dark icon labels ("Lico" / "Applications").
  let labelCenterY = logicalH - 266
  drawLabelPill(ctx, centerX: leftCenter.x, centerY: labelCenterY, width: 62, height: 22, accent: (169, 140, 246))
  drawLabelPill(ctx, centerX: rightCenter.x, centerY: labelCenterY, width: 108, height: 22, accent: (124, 196, 250))

  // 5. Sleek luminous center directional trail + 3 progressive chevrons (x = 278..382).
  let laneY = leftCenter.y
  let railRect = CGRect(x: 276, y: laneY - 0.75, width: 100, height: 1.5)
  let railColors = [
    rgba(169, 140, 246, 0.0),
    rgba(169, 140, 246, 0.45),
    rgba(124, 196, 250, 0.65),
    rgba(124, 196, 250, 0.0),
  ] as CFArray
  let railLocs: [CGFloat] = [0.0, 0.32, 0.78, 1.0]
  if let railGrad = CGGradient(
    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
    colors: railColors,
    locations: railLocs
  ) {
    ctx.saveGState()
    ctx.clip(to: railRect)
    ctx.drawLinearGradient(
      railGrad,
      start: CGPoint(x: railRect.minX, y: laneY),
      end: CGPoint(x: railRect.maxX, y: laneY),
      options: []
    )
    ctx.restoreGState()
  }

  drawChevron(ctx, tipX: 312, centerY: laneY, size: 9.0, color: rgba(169, 140, 246, 0.42), lineWidth: 2.0)
  drawChevron(ctx, tipX: 334, centerY: laneY, size: 9.5, color: rgba(146, 170, 248, 0.68), lineWidth: 2.15)
  drawChevron(ctx, tipX: 356, centerY: laneY, size: 10.0, color: rgba(124, 196, 250, 0.94), lineWidth: 2.3)

  // 6. Subtle top rim hairline for crisp framing.
  ctx.saveGState()
  ctx.setStrokeColor(rgba(255, 255, 255, 0.06))
  ctx.setLineWidth(1.0)
  ctx.beginPath()
  ctx.move(to: CGPoint(x: 0, y: logicalH - 0.5))
  ctx.addLine(to: CGPoint(x: logicalW, y: logicalH - 0.5))
  ctx.strokePath()
  ctx.restoreGState()

  // 7. Refined minimal typography (top instruction + quiet bottom English hint).
  let titleStyle = NSMutableParagraphStyle()
  titleStyle.alignment = .center
  let titleAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 14.0, weight: .medium),
    .foregroundColor: NSColor(calibratedRed: 224 / 255.0, green: 220 / 255.0, blue: 244 / 255.0, alpha: 0.88),
    .paragraphStyle: titleStyle,
    .kern: 0.35,
  ]
  let title = NSAttributedString(string: "拖动 Lico 到 Applications 完成安装", attributes: titleAttrs)
  title.draw(in: CGRect(x: 40, y: logicalH - 58, width: logicalW - 80, height: 24))

  let subtitleAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 11.0, weight: .regular),
    .foregroundColor: NSColor(calibratedRed: 170 / 255.0, green: 166 / 255.0, blue: 198 / 255.0, alpha: 0.48),
    .paragraphStyle: titleStyle,
    .kern: 0.2,
  ]
  let subtitle = NSAttributedString(string: "Drag Lico into Applications to install", attributes: subtitleAttrs)
  subtitle.draw(in: CGRect(x: 40, y: 26, width: logicalW - 80, height: 18))

  NSGraphicsContext.restoreGraphicsState()

  guard let png = rep.representation(using: .png, properties: [:]) else {
    throw NSError(domain: "dmg-bg", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
  }
  try png.write(to: URL(fileURLWithPath: outputPath))
}

do {
  try render(scale: 1.0, outputPath: args[1])
  try render(scale: 2.0, outputPath: args[2])
} catch {
  fputs("Render error: \(error)\n", stderr)
  exit(1)
}
`;

const BOOKMARK_AND_BPlist_SWIFT = String.raw`
import Foundation

let args = CommandLine.arguments
guard args.count >= 3 else {
  fputs("Usage: plist <bgFilePath> <outDir>\n", stderr)
  exit(2)
}

let bgPath = args[1]
let outDir = args[2]
let bgURL = URL(fileURLWithPath: bgPath)

let bookmark = (try? bgURL.bookmarkData(
  options: [.suitableForBookmarkFile],
  includingResourceValuesForKeys: nil,
  relativeTo: nil
)) ?? Data()

let bwspDict: [String: Any] = [
  "ContainerShowSidebar": false,
  "ShowPathbar": false,
  "ShowSidebar": false,
  "ShowStatusBar": false,
  "ShowTabView": false,
  "ShowToolbar": false,
  "WindowBounds": "{{240, 180}, {660, 420}}",
]

let icvpDict: [String: Any] = [
  "arrangeBy": "none",
  "backgroundColorBlue": 0.09,
  "backgroundColorGreen": 0.04,
  "backgroundColorRed": 0.05,
  "backgroundType": 2,
  "gridOffsetX": 0.0,
  "gridOffsetY": 0.0,
  "gridSpacing": 100.0,
  "iconSize": 112.0,
  "labelOnBottom": true,
  "showIconPreview": true,
  "showItemInfo": false,
  "textSize": 13.0,
  "viewOptionsVersion": 1,
]

let bwspData = try PropertyListSerialization.data(fromPropertyList: bwspDict, format: .binary, options: 0)
let icvpData = try PropertyListSerialization.data(fromPropertyList: icvpDict, format: .binary, options: 0)

try bwspData.write(to: URL(fileURLWithPath: outDir + "/bwsp.bplist"))
try icvpData.write(to: URL(fileURLWithPath: outDir + "/icvp.bplist"))
try bookmark.write(to: URL(fileURLWithPath: outDir + "/pBBk.bin"))
`;

function sleepMs(ms) {
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
}

/**
 * Generates the Retina HiDPI background TIFF (`660x420` @1x + `1320x840` @2x)
 * into `<destinationTiff>` using `/usr/bin/swift` + `/usr/bin/tiffutil`.
 */
export function renderStarryDmgBackground(destinationTiff, workDir) {
  mkdirSync(path.dirname(destinationTiff), { recursive: true });
  const scriptPath = path.join(workDir, "render-dmg-bg.swift");
  const png1x = path.join(workDir, "background-1x.png");
  const png2x = path.join(workDir, "background-2x.png");
  writeFileSync(scriptPath, BACKGROUND_RENDER_SWIFT, "utf8");
  execFileSync("/usr/bin/swift", [scriptPath, png1x, png2x], { stdio: "pipe" });
  execFileSync("/usr/bin/tiffutil", ["-cathidpicheck", png1x, png2x, "-out", destinationTiff], {
    stdio: "pipe",
  });
  return destinationTiff;
}

/**
 * Generates `.VolumeIcon.icns` from `AppIcon.appiconset` when available.
 * Returns `true` if the volume icon was created, `false` if skipped.
 */
export function buildVolumeIconIcns(repoRoot, destinationIcns, workDir) {
  const iconsetSrc = path.join(
    repoRoot,
    "apps",
    "desktop",
    "macos",
    "Runner",
    "Assets.xcassets",
    "AppIcon.appiconset",
  );
  if (!existsSync(path.join(iconsetSrc, "app_icon_512.png"))) {
    return false;
  }
  const iconsetDir = path.join(workDir, "VolumeIcon.iconset");
  mkdirSync(iconsetDir, { recursive: true });
  for (const [srcName, destName] of ICONSET_ENTRIES) {
    const srcPath = path.join(iconsetSrc, srcName);
    if (existsSync(srcPath)) {
      copyFileSync(srcPath, path.join(iconsetDir, destName));
    }
  }
  execFileSync("/usr/bin/iconutil", ["-c", "icns", iconsetDir, "-o", destinationIcns], {
    stdio: "pipe",
  });
  return existsSync(destinationIcns);
}

/**
 * Encodes a minimal valid macOS `Bud1` `.DS_Store` file headlessly with
 * `bwsp`, `icvp`, `pBBk`, and `Iloc` records for CI / test fallback.
 */
function encodeHeadlessDsStore(records) {
  // Sort records by (filename case-insensitive, recordType ASCII).
  const sorted = [...records].sort((a, b) => {
    const nameCmp = a.name.toLowerCase().localeCompare(b.name.toLowerCase());
    if (nameCmp !== 0) return nameCmp;
    return a.type.localeCompare(b.type);
  });

  const encodedRecords = sorted.map((rec) => {
    const nameBuf = Buffer.alloc(rec.name.length * 2);
    for (let i = 0; i < rec.name.length; i += 1) {
      nameBuf.writeUInt16BE(rec.name.charCodeAt(i), i * 2);
    }
    const header = Buffer.alloc(4);
    header.writeUInt32BE(rec.name.length, 0);
    const typeBuf = Buffer.from(rec.type, "ascii");
    const kindBuf = Buffer.from(rec.kind, "ascii");
    if (rec.kind === "blob") {
      const lenBuf = Buffer.alloc(4);
      lenBuf.writeUInt32BE(rec.data.length, 0);
      return Buffer.concat([header, nameBuf, typeBuf, kindBuf, lenBuf, rec.data]);
    }
    return Buffer.concat([header, nameBuf, typeBuf, kindBuf, rec.data]);
  });

  const leafHeader = Buffer.alloc(8);
  leafHeader.writeUInt32BE(0, 0); // P = 0 (leaf node)
  leafHeader.writeUInt32BE(encodedRecords.length, 4);
  const leafPayload = Buffer.concat([leafHeader, ...encodedRecords]);
  const leafBlockSize = Math.max(0x1000, 1 << Math.ceil(Math.log2(leafPayload.length + 1)));
  const leafBlock = Buffer.alloc(leafBlockSize);
  leafPayload.copy(leafBlock, 0);

  // DSDB superblock (block 1, 32 bytes payload padded to 256 bytes).
  const dsdb = Buffer.alloc(256);
  dsdb.writeUInt32BE(2, 0); // root node block id = 2
  dsdb.writeUInt32BE(0, 4); // tree height = 0 (single leaf)
  dsdb.writeUInt32BE(encodedRecords.length, 8); // record count
  dsdb.writeUInt32BE(1, 12); // node count
  dsdb.writeUInt32BE(0x1000, 16); // page size

  // Layout inside Bud1 file (offsets are relative to file byte 4, i.e., after 4-byte alignment prefix):
  // Block 0 (allocator header): offset 0x0800, size 0x0800 (2^11)
  // Block 1 (DSDB):             offset 0x0100, size 0x0100 (2^8)
  // Block 2 (B-tree leaf):      offset 0x1000, size leafBlockSize (2^leafExp)
  const leafExp = Math.round(Math.log2(leafBlockSize));
  const block0Offset = 0x0800;
  const block1Offset = 0x0100;
  const block2Offset = 0x1000;

  const allocBlock = Buffer.alloc(0x0800);
  let cursor = 0;
  allocBlock.writeUInt32BE(3, cursor); cursor += 4; // offset count = 3
  allocBlock.writeUInt32BE(0, cursor); cursor += 4; // unknown
  allocBlock.writeUInt32BE(block0Offset | 11, cursor); cursor += 4;
  allocBlock.writeUInt32BE(block1Offset | 8, cursor); cursor += 4;
  allocBlock.writeUInt32BE(block2Offset | leafExp, cursor); cursor += 4;
  cursor = 4 + 4 + 256 * 4; // pad offset table to 256 entries

  // Directory of named roots: 1 entry ("DSDB" -> block 1).
  allocBlock.writeUInt32BE(1, cursor); cursor += 4;
  allocBlock.writeUInt8(4, cursor); cursor += 1;
  allocBlock.write("DSDB", cursor, "ascii"); cursor += 4;
  allocBlock.writeUInt32BE(1, cursor); cursor += 4;

  // 32 free lists (all empty = 0).
  for (let i = 0; i < 32; i += 1) {
    allocBlock.writeUInt32BE(0, cursor); cursor += 4;
  }

  const totalBodySize = block2Offset + leafBlockSize;
  const fileBuf = Buffer.alloc(4 + totalBodySize);
  // 4-byte alignment prefix (0x00000001).
  fileBuf.writeUInt32BE(1, 0);
  // Bud1 32-byte header at offset 4.
  fileBuf.write("Bud1", 4, "ascii");
  fileBuf.writeUInt32BE(block0Offset, 8);
  fileBuf.writeUInt32BE(0x0800, 12);
  fileBuf.writeUInt32BE(block0Offset, 16);

  dsdb.copy(fileBuf, 4 + block1Offset);
  allocBlock.copy(fileBuf, 4 + block0Offset);
  leafBlock.copy(fileBuf, 4 + block2Offset);
  return fileBuf;
}

function makeIlocData(x, y) {
  const buf = Buffer.alloc(16);
  buf.writeUInt32BE(Math.round(x), 0);
  buf.writeUInt32BE(Math.round(y), 4);
  buf.writeUInt32BE(0xFFFFFFFF, 8);
  buf.writeUInt32BE(0xFFFF0000, 12);
  return buf;
}

function writeHeadlessDsStore(mountPoint, hiddenFileNames, workDir) {
  const bgPath = path.join(
    mountPoint,
    DMG_LAYOUT.backgroundRelativeDir,
    DMG_LAYOUT.backgroundFileName,
  );
  const plistScript = path.join(workDir, "make-dsstore-blobs.swift");
  const blobDir = path.join(workDir, "blobs");
  mkdirSync(blobDir, { recursive: true });
  writeFileSync(plistScript, BOOKMARK_AND_BPlist_SWIFT, "utf8");
  execFileSync("/usr/bin/swift", [plistScript, bgPath, blobDir], { stdio: "pipe" });

  const bwsp = readFileSync(path.join(blobDir, "bwsp.bplist"));
  const icvp = readFileSync(path.join(blobDir, "icvp.bplist"));
  const pBBk = readFileSync(path.join(blobDir, "pBBk.bin"));

  const records = [
    { name: ".", type: "bwsp", kind: "blob", data: bwsp },
    { name: ".", type: "icvp", kind: "blob", data: icvp },
    ...(pBBk.length > 0 ? [{ name: ".", type: "pBBk", kind: "blob", data: pBBk }] : []),
    {
      name: "Lico.app",
      type: "Iloc",
      kind: "blob",
      data: makeIlocData(DMG_LAYOUT.appPosition.x, DMG_LAYOUT.appPosition.y),
    },
    {
      name: "Applications",
      type: "Iloc",
      kind: "blob",
      data: makeIlocData(
        DMG_LAYOUT.applicationsPosition.x,
        DMG_LAYOUT.applicationsPosition.y,
      ),
    },
  ];
  const offCanvasItems = [
    DMG_LAYOUT.backgroundRelativeDir,
    ".fseventsd",
    DMG_LAYOUT.volumeIconFileName,
    ...hiddenFileNames,
  ];
  for (let i = 0; i < offCanvasItems.length; i += 1) {
    records.push({
      name: offCanvasItems[i],
      type: "Iloc",
      kind: "blob",
      data: makeIlocData(100 + i * 140, 660),
    });
  }

  writeFileSync(path.join(mountPoint, ".DS_Store"), encodeHeadlessDsStore(records));
}

function applyFinderDsStoreLayout(mountPoint, hiddenFileNames) {
  const {
    width,
    height,
    windowOriginX,
    windowOriginY,
    titleBarHeight,
    iconSize,
    textSize,
    appPosition,
    applicationsPosition,
    backgroundRelativeDir,
    backgroundFileName,
  } = DMG_LAYOUT;
  const right = windowOriginX + width;
  const bottom = windowOriginY + height + titleBarHeight;

  const offCanvasItems = [
    backgroundRelativeDir,
    ".fseventsd",
    DMG_LAYOUT.volumeIconFileName,
    ...hiddenFileNames,
  ];
  const hiddenMoves = offCanvasItems
    .map((fileName, idx) => {
      const escaped = fileName.replaceAll("\\", "\\\\").replaceAll('"', '\\"');
      return `try\n      set position of item "${escaped}" of cw to {${100 + idx * 140}, 660}\n    end try`;
    })
    .join("\n    ");

  const escapedMount = mountPoint.replaceAll("\\", "\\\\").replaceAll('"', '\\"');
  const script = `
set targetAlias to POSIX file "${escapedMount}" as alias
tell application "Finder"
  set targetDisk to disk of targetAlias
  tell targetDisk
    open
    set cw to container window
    set current view of cw to icon view
    set toolbar visible of cw to false
    set statusbar visible of cw to false
    set the bounds of cw to {${windowOriginX}, ${windowOriginY}, ${right}, ${bottom}}
    set viewOptions to the icon view options of cw
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to ${iconSize}
    set text size of viewOptions to ${textSize}
    set shows icon preview of viewOptions to true
    set label position of viewOptions to bottom
    set background picture of viewOptions to file "${backgroundRelativeDir}:${backgroundFileName}"
    set position of item "Lico.app" of cw to {${appPosition.x}, ${appPosition.y}}
    set position of item "Applications" of cw to {${applicationsPosition.x}, ${applicationsPosition.y}}
    ${hiddenMoves}
    update without registering applications
    delay 2
    close
    open
    delay 1
    close
  end tell
end tell
`;

  const result = spawnSync("/usr/bin/osascript", ["-e", script], {
    encoding: "utf8",
    timeout: 30_000,
  });
  if (result.status !== 0) {
    return { ok: false, error: (result.stderr || result.stdout || "").trim() };
  }
  const dsStorePath = path.join(mountPoint, ".DS_Store");
  const size = statSync(dsStorePath, { throwIfNoEntry: false })?.size ?? 0;
  if (size <= 0) {
    return { ok: false, error: "Finder did not write .DS_Store" };
  }
  const dsRaw = readFileSync(dsStorePath);
  const hasBgAlias =
    dsRaw.includes(Buffer.from("backgroundImageAlias", "ascii")) &&
    dsRaw.includes(Buffer.from(backgroundFileName, "ascii"));
  return {
    ok: hasBgAlias,
    error: hasBgAlias ? "" : ".DS_Store missing backgroundImageAlias record",
  };
}

function setFinderHidden(targetPath) {
  if (!existsSync(targetPath)) return;
  spawnSync("/usr/bin/SetFile", ["-a", "V", targetPath], { stdio: "ignore" });
}

function detachVolume(deviceOrMount) {
  for (let attempt = 0; attempt < 5; attempt += 1) {
    const res = spawnSync("/usr/bin/hdiutil", ["detach", deviceOrMount], {
      stdio: "ignore",
    });
    if (res.status === 0) return;
    sleepMs(400);
  }
  spawnSync("/usr/bin/hdiutil", ["detach", deviceOrMount, "-force"], { stdio: "ignore" });
}

function parseAttachInfo(plistXml) {
  const devMatch = /<key>dev-entry<\/key>\s*<string>([^<]+)<\/string>/u.exec(plistXml);
  const mntMatch = /<key>mount-point<\/key>\s*<string>([^<]+)<\/string>/u.exec(plistXml);
  return {
    device: devMatch ? devMatch[1].trim() : "",
    mountPoint: mntMatch ? mntMatch[1].trim() : "",
  };
}

/**
 * Builds a polished macOS drag-to-install UDZO `.dmg` from a staged volume
 * directory containing `Lico.app` (and optional legal materials).
 *
 * - Adds `/Applications` drag-install symlink (if not already present).
 * - Renders Retina HiDPI starry background `/.background/background.tiff`.
 * - Generates custom `/.VolumeIcon.icns` from `AppIcon.appiconset` (when found).
 * - Keeps legal materials readable on disk while hiding them from Finder stage.
 * - Bakes Finder `.DS_Store` (`660x420`, chromeless, 112pt icons, background
 *   picture bound) using Finder AppleScript in interactive macOS sessions,
 *   automatically falling back to pure headless `Bud1` `.DS_Store` in CI or
 *   `NODE_TEST_CONTEXT`.
 */
export function buildStyledMacosDmg({
  stageDir,
  outputDmg,
  repoRoot,
  volumeName = DMG_LAYOUT.volumeName,
  hiddenFileNames = [],
  headless = Boolean(process.env.NODE_TEST_CONTEXT) || process.env.CI === "true",
}) {
  const workDir = mkdtempSync(path.join(path.dirname(outputDmg), ".dmg-layout-"));
  const rwDmg = path.join(workDir, `${volumeName}-rw.dmg`);
  let attachedDevice = "";
  let attachedMount = "";
  try {
    // Ensure /Applications symlink exists on the drag stage.
    const appsLink = path.join(stageDir, "Applications");
    if (!existsSync(appsLink)) {
      symlinkSync("/Applications", appsLink);
    }

    // 1. Render HiDPI starry background TIFF into stageDir/.background/background.tiff.
    const bgDir = path.join(stageDir, DMG_LAYOUT.backgroundRelativeDir);
    const bgTiff = path.join(bgDir, DMG_LAYOUT.backgroundFileName);
    renderStarryDmgBackground(bgTiff, workDir);

    // 2. Build custom VolumeIcon.icns in workDir (copied onto the mounted RW
    // volume after Finder layout so hdiutil create -srcfolder never strips it).
    const stagedVolumeIconPath = path.join(workDir, DMG_LAYOUT.volumeIconFileName);
    const hasVolumeIcon = repoRoot
      ? buildVolumeIconIcns(repoRoot, stagedVolumeIconPath, workDir)
      : false;

    // 3. Create writable HFS+ UDRW DMG with extra room for .DS_Store & icon metadata.
    execFileSync("/usr/bin/hdiutil", [
      "create",
      "-volname",
      volumeName,
      "-srcfolder",
      stageDir,
      "-fs",
      "HFS+",
      "-fsargs",
      "-c c=64,a=16,e=16",
      "-format",
      "UDRW",
      "-ov",
      rwDmg,
    ], { stdio: "pipe" });

    // Grow RW image by 16 MiB so Finder has ample space for .DS_Store writes.
    execFileSync("/usr/bin/hdiutil", ["resize", "-sectors", "min", rwDmg], { stdio: "pipe" });
    const sizeInfo = execFileSync("/usr/bin/hdiutil", ["resize", "-limits", rwDmg], {
      encoding: "utf8",
    });
    const minSectors = Number.parseInt(sizeInfo.trim().split(/\s+/u)[0], 10);
    if (Number.isFinite(minSectors) && minSectors > 0) {
      execFileSync(
        "/usr/bin/hdiutil",
        ["resize", "-sectors", String(minSectors + 32768), rwDmg],
        { stdio: "pipe" },
      );
    }

    // 4. Attach writable DMG.
    const attachArgs = ["attach", "-readwrite", "-noverify", "-noautoopen", "-plist"];
    const headlessMount = path.join(workDir, "mnt");
    if (headless) {
      mkdirSync(headlessMount, { recursive: true });
      attachArgs.push("-nobrowse", "-mountpoint", headlessMount);
    }
    attachArgs.push(rwDmg);
    const attachPlist = execFileSync("/usr/bin/hdiutil", attachArgs, { encoding: "utf8" });
    const parsed = parseAttachInfo(attachPlist);
    attachedDevice = parsed.device;
    attachedMount = parsed.mountPoint || (headless ? headlessMount : "");
    if (!attachedMount || !existsSync(attachedMount)) {
      throw new Error("Failed to mount writable DMG for layout staging");
    }

    // 5. Place .VolumeIcon.icns and hide metadata/clutter files before Finder layout
    // so Finder also records off-canvas Iloc for every hidden item (even when AppleShowAllFiles=YES).
    const mountedIconPath = path.join(attachedMount, DMG_LAYOUT.volumeIconFileName);
    if (hasVolumeIcon) {
      copyFileSync(stagedVolumeIconPath, mountedIconPath);
      setFinderHidden(mountedIconPath);
    }
    setFinderHidden(path.join(attachedMount, DMG_LAYOUT.backgroundRelativeDir));
    for (const fileName of hiddenFileNames) {
      setFinderHidden(path.join(attachedMount, fileName));
    }

    // 6. Bake Finder .DS_Store (live Finder in interactive macOS, headless Bud1 fallback).
    let mode = "headless-bud1";
    if (!headless) {
      const finderResult = applyFinderDsStoreLayout(attachedMount, hiddenFileNames);
      if (finderResult.ok) {
        mode = "finder-osascript";
      } else {
        writeHeadlessDsStore(attachedMount, hiddenFileNames, workDir);
      }
    } else {
      writeHeadlessDsStore(attachedMount, hiddenFileNames, workDir);
    }

    // 6b. Ensure custom .VolumeIcon.icns and volume custom-icon bit persist after Finder closes.
    if (hasVolumeIcon) {
      if (!existsSync(mountedIconPath)) {
        copyFileSync(stagedVolumeIconPath, mountedIconPath);
      }
      setFinderHidden(mountedIconPath);
      spawnSync("/usr/bin/SetFile", ["-a", "C", attachedMount], { stdio: "ignore" });
    }

    const dsStorePath = path.join(attachedMount, ".DS_Store");
    if (existsSync(dsStorePath)) {
      chmodSync(dsStorePath, 0o644);
    }
    spawnSync("/bin/sync", [], { stdio: "ignore" });

    // 7. Detach writable DMG and convert to compressed UDZO final image.
    detachVolume(attachedDevice || attachedMount);
    attachedDevice = "";
    attachedMount = "";

    rmSync(outputDmg, { force: true });
    execFileSync("/usr/bin/hdiutil", [
      "convert",
      rwDmg,
      "-format",
      "UDZO",
      "-imagekey",
      "zlib-level=9",
      "-ov",
      "-o",
      outputDmg,
    ], { stdio: "pipe" });

    return {
      outputDmg,
      layoutMode: mode,
      hasVolumeIcon,
      windowBounds: { width: DMG_LAYOUT.width, height: DMG_LAYOUT.height },
    };
  } finally {
    if (attachedDevice || attachedMount) {
      detachVolume(attachedDevice || attachedMount);
    }
    rmSync(workDir, { recursive: true, force: true });
  }
}
