// يولّد كل أيقونات سند وشعاراتها من مصدر واحد: brand/mark.svg — للويب وتطبيق Flutter (أندرويد وiOS).
//   node frontend/scripts/export-brand.mjs          ← يكتب كل الملفات
//   node frontend/scripts/export-brand.mjs --check  ← يفشل إن عُدّل mark.svg (أو هذا الملف) دون إعادة التوليد (CI)
// لا تُرسم أيقونة يدوياً: غيّر mark.svg أو الألوان هنا ثم أعد التوليد.
import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname } from "node:path";
import { fileURLToPath } from "node:url";

const root = (p) => fileURLToPath(new URL(`../../${p}`, import.meta.url));
const markSvg = readFileSync(root("brand/mark.svg"), "utf8");
const stampFile = root("brand/generated.sha256");
// نهايات الأسطر تُوحَّد قبل البصمة: Windows (CRLF) وCI على Linux (LF) يعطيان البصمة نفسها
const lf = (text) => text.replace(/\r\n/g, "\n");
const stamp = createHash("sha256").update(lf(markSvg)).update(lf(readFileSync(fileURLToPath(import.meta.url), "utf8"))).digest("hex");

if (process.argv.includes("--check")) {
  let recorded = "";
  try {
    recorded = readFileSync(stampFile, "utf8").trim();
  } catch {
    /* لم يُولَّد بعد */
  }
  if (recorded !== stamp) {
    console.error("الأيقونات لا تطابق brand/mark.svg — شغّل: node frontend/scripts/export-brand.mjs");
    process.exit(1);
  }
  console.log("أيقونات سند مطابقة للشعار ✓");
  process.exit(0);
}

const { default: sharp } = await import("sharp");

// ألوان الهوية (palette.dart / index.css): ذهب الفجر على الليل
const NIGHT = "#0E1E24";
const GOLD = "#F2C675";

const viewBox = /viewBox="([\d.\s-]+)"/.exec(markSvg)[1].split(/\s+/).map(Number);
const inner = markSvg.slice(markSvg.indexOf(">", markSvg.indexOf("<svg")) + 1, markSvg.lastIndexOf("</svg>")).replace(/<!--[\s\S]*?-->/g, "").trim();
const [vx, vy, vw, vh] = viewBox;

/** الشعار مرسوماً في مربع size: عرضه scale من المربع، في المنتصف، بخلفية اختيارية وزوايا اختيارية. */
function svg({ size, scale, fg, bg, radius = 0 }) {
  const w = size * scale;
  const k = w / vw;
  const h = vh * k;
  const tx = (size - w) / 2 - vx * k;
  const ty = (size - h) / 2 - vy * k;
  const back = bg ? `<rect width="${size}" height="${size}" rx="${radius * size}" fill="${bg}"/>` : "";
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${size} ${size}" width="${size}" height="${size}">${back}<g transform="translate(${tx.toFixed(2)} ${ty.toFixed(2)}) scale(${k.toFixed(5)})" color="${fg}">${inner}</g></svg>`;
}

const written = [];
function write(path, data) {
  const full = root(path);
  mkdirSync(dirname(full), { recursive: true });
  writeFileSync(full, data);
  written.push(path);
}
async function png(path, opts, { flatten = false } = {}) {
  let img = sharp(Buffer.from(svg(opts)));
  if (flatten) img = img.flatten({ background: opts.bg ?? NIGHT });
  write(path, await img.png({ compressionLevel: 9 }).toBuffer());
}

// الأيقونة القياسية: مربع ليلي بزوايا مستديرة والشعار ذهبي بعرض ٦٢٪
const tile = (size) => ({ size, scale: 0.62, fg: GOLD, bg: NIGHT, radius: 0.22 });
// كاملة الحواف (iOS يقصّ الزوايا بنفسه، وأيقونات PWA القابلة للقص): الشعار أصغر ليبقى في المنطقة الآمنة
const bleed = (size, scale = 0.56) => ({ size, scale, fg: GOLD, bg: NIGHT });

// ── الويب ──
write("frontend/public/favicon.svg", svg(tile(64)));
write("frontend/public/icons/icon.svg", svg(tile(512)));
write("frontend/public/brand/mark.svg", markSvg); // للاستخدام قناعاً بلون النص (Logo.tsx)
await png("frontend/public/icons/icon-192.png", tile(192));
await png("frontend/public/icons/icon-512.png", tile(512));
await png("frontend/public/icons/maskable-512.png", bleed(512, 0.48));
await png("frontend/public/icons/apple-touch-icon.png", bleed(180), { flatten: true });

// ── Flutter: شعار داخل الواجهة ──
await png("mobile_flutter/assets/brand/logo.png", tile(512));
await png("mobile_flutter/assets/brand/mark.png", { size: 512, scale: 0.9, fg: "#FFFFFF" }); // يُلوَّن في Dart بلون النص

// ── أندرويد: أيقونة قديمة مستديرة + أيقونة متكيّفة (خلفية ليلية، مقدّمة شفافة، وطبقة أحادية للأيقونات الملوّنة بالسمة) ──
const densities = { mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 };
const res = "mobile_flutter/android/app/src/main/res";
for (const [d, f] of Object.entries(densities)) {
  await png(`${res}/mipmap-${d}/ic_launcher.png`, tile(Math.round(48 * f)));
  // المقدّمة 108dp، والمنطقة الآمنة 66dp: الشعار بعرض ~٤٦٪
  await png(`${res}/mipmap-${d}/ic_launcher_foreground.png`, { size: Math.round(108 * f), scale: 0.46, fg: GOLD });
  await png(`${res}/mipmap-${d}/ic_launcher_monochrome.png`, { size: Math.round(108 * f), scale: 0.46, fg: "#FFFFFF" });
}
write(
  `${res}/mipmap-anydpi-v26/ic_launcher.xml`,
  `<?xml version="1.0" encoding="utf-8"?>
<!-- مولَّد بـ frontend/scripts/export-brand.mjs من brand/mark.svg — لا يُعدَّل يدوياً -->
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
`,
);
write(
  `${res}/values/ic_launcher_background.xml`,
  `<?xml version="1.0" encoding="utf-8"?>
<!-- مولَّد بـ frontend/scripts/export-brand.mjs — لون خلفية أيقونة سند -->
<resources>
    <color name="ic_launcher_background">${NIGHT}</color>
</resources>
`,
);

// ── iOS: كل مقاسات AppIcon كاملة الحواف بلا شفافية (شرط App Store) ──
const appIcon = "mobile_flutter/ios/Runner/Assets.xcassets/AppIcon.appiconset";
const contents = JSON.parse(readFileSync(root(`${appIcon}/Contents.json`), "utf8"));
for (const file of new Set(contents.images.map((i) => i.filename).filter(Boolean))) {
  const img = contents.images.find((i) => i.filename === file);
  const px = Math.round(parseFloat(img.size) * parseFloat(img.scale));
  await png(`${appIcon}/${file}`, bleed(px), { flatten: true });
}

writeFileSync(stampFile, `${stamp}\n`);
console.log(`كُتب ${written.length} ملفاً من brand/mark.svg`);
