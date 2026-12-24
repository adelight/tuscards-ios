// GitHub'daki TestFlight akışı kullanır (.github/workflows/testflight.yml). Anahtarları ortamdan okur, hiçbirini yazdırmaz.
//   kontrol       anahtarlar ve uygulama kaydı doğru mu; Dynamic Island eklentisinin kimliği yoksa açar
//   anahtar <yol> .p8 dosyasını xcodebuild için yazar
//   cokme         testçilerin gönderdiği çökme kayıtlarını yazar
//   davet <no>    build işlenene kadar bekler, iç test grubunu kurar, hesap sahibini ekler
import { createPrivateKey, sign } from "node:crypto";
import { writeFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const PAKET = "com.adelight.tuscards", EKLENTI = `${PAKET}.canli`, GRUP = "Ben";
const b64 = (v) => Buffer.from(v).toString("base64url");
const bekle = (sn) => new Promise((r) => setTimeout(r, sn * 1000));

// Yapıştırırken BEGIN/END satırları unutulmuş ya da satırlar birleşmiş olabilir; ortadaki kod yeterlidir
function anahtarCoz(p8) {
  const govde = p8.replace(/-+\s*(BEGIN|END)[A-Z\s]*-+/g, "").replace(/\\n|[\s"']/g, "");
  return createPrivateKey({ key: Buffer.from(govde, "base64"), format: "der", type: "pkcs8" });
}

export function ortamOku(o) {
  const d = Object.fromEntries(["TEAM_ID", "ASC_ISSUER_ID", "ASC_KEY_ID", "ASC_KEY_P8"].map((a) => [a, (o[a] ?? "").trim()]));
  const hatalar = [];
  if (!/^[A-Z0-9]{10}$/.test(d.TEAM_ID)) hatalar.push("TEAM_ID 10 haneli olmalı");
  if (!/^[A-Z0-9]{10}$/.test(d.ASC_KEY_ID)) hatalar.push("ASC_KEY_ID 10 haneli olmalı");
  if (!/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(d.ASC_ISSUER_ID)) hatalar.push("ASC_ISSUER_ID tireli uzun kod olmalı");
  if (d.TEAM_ID && d.TEAM_ID === d.ASC_KEY_ID) hatalar.push("TEAM_ID ile ASC_KEY_ID aynı girilmiş");
  try { d.anahtar = anahtarCoz(d.ASC_KEY_P8); } catch {
    const p = d.ASC_KEY_P8, var_ = (x) => (p.includes(x) ? "var" : "yok");
    hatalar.push(`ASC_KEY_P8 okunamadı (${p.length} karakter, BEGIN ${var_("BEGIN")}, END ${var_("END")}); .p8 dosyasının tamamı yapıştırılmalı`);
  }
  if (hatalar.length) throw new Error(hatalar.join("; "));
  return d;
}

export function jeton(d, simdi = Math.floor(Date.now() / 1000)) {
  const govde = `${b64(JSON.stringify({ alg: "ES256", kid: d.ASC_KEY_ID, typ: "JWT" }))}.${b64(JSON.stringify({
    iss: d.ASC_ISSUER_ID, iat: simdi, exp: simdi + 600, aud: "appstoreconnect-v1" }))}`;
  return `${govde}.${sign("sha256", Buffer.from(govde), { key: d.anahtar, dsaEncoding: "ieee-p1363" }).toString("base64url")}`;
}

async function api(d, yol, veri) {
  const r = await fetch(`https://api.appstoreconnect.apple.com/v1/${yol}`, {
    method: veri ? "POST" : "GET",
    headers: { authorization: `Bearer ${jeton(d)}`, ...(veri && { "content-type": "application/json" }) },
    body: veri && JSON.stringify({ data: veri }),
  });
  const m = await r.text();
  if (!r.ok) {
    let e; try { e = JSON.parse(m).errors.map((x) => `${x.code}: ${x.detail}`).join("; "); } catch { e = m.slice(0, 200); }
    throw Object.assign(new Error(`Apple ${r.status} ${e}`), { kod: r.status });
  }
  return m ? JSON.parse(m).data : null;
}

async function uygulamaBul(d) {
  const u = (await api(d, `apps?filter[bundleId]=${PAKET}&limit=50`)).find((x) => x.attributes.bundleId === PAKET);
  if (!u) throw new Error(`App Store Connect'te ${PAKET} kimlikli uygulama yok`);
  return u.id;
}

/** Uygulama kimliğinde kapalı olan yetkileri açar: bildirim ve Apple ile giriş */
async function yetkiler(d) {
  const b = (await api(d, `bundleIds?filter[identifier]=${PAKET}&limit=50`)).find((x) => x.attributes.identifier === PAKET);
  if (!b) throw new Error(`Apple hesabında ${PAKET} kimliği yok`);
  const acik = (await api(d, `bundleIds/${b.id}/bundleIdCapabilities`)).map((x) => x.attributes.capabilityType);
  for (const attributes of [
    { capabilityType: "PUSH_NOTIFICATIONS" },
    { capabilityType: "APPLE_ID_AUTH", settings: [{ key: "APPLE_ID_AUTH_APP_CONSENT", options: [{ key: "PRIMARY_APP_CONSENT", enabled: true }] }] },
  ]) {
    if (acik.includes(attributes.capabilityType)) continue;
    await api(d, "bundleIdCapabilities", { type: "bundleIdCapabilities", attributes, relationships: { bundleId: { data: { type: "bundleIds", id: b.id } } } });
    // stdout tek satır kalmalı: testflight.yml onu GITHUB_OUTPUT'a yazar
    console.error(`Yetki açıldı: ${attributes.capabilityType}`);
  }
}

async function eklentiKimligi(d) {
  const v = await api(d, `bundleIds?filter[identifier]=${EKLENTI}&limit=50`);
  if (v.some((x) => x.attributes.identifier === EKLENTI)) return;
  await api(d, "bundleIds", { type: "bundleIds", attributes: { identifier: EKLENTI, name: "TUS Canli", platform: "IOS" } });
}

async function davet(d, no) {
  const uyg = await uygulamaBul(d);
  let durum = "görünmedi";
  for (let i = 0; i < 60 && durum !== "VALID"; i++) {
    const b = (await api(d, `builds?filter[app]=${uyg}&filter[version]=${no}&limit=1`))[0];
    durum = b?.attributes.processingState ?? "görünmedi";
    if (durum === "FAILED" || durum === "INVALID") break;
    if (durum !== "VALID") await bekle(30);
  }
  console.log(`Build ${no}: ${durum}`);
  if (durum !== "VALID") throw new Error("Build kullanılabilir hale gelmedi");

  let grup = (await api(d, `betaGroups?filter[app]=${uyg}&limit=50`)).find((g) => g.attributes.isInternalGroup);
  grup ??= await api(d, "betaGroups", {
    type: "betaGroups", attributes: { name: GRUP, isInternalGroup: true, hasAccessToAllBuilds: true },
    relationships: { app: { data: { type: "apps", id: uyg } } },
  });
  console.log("İç test grubu hazır");
  const sahip = (await api(d, "users?limit=200")).find((u) => u.attributes.roles.includes("ACCOUNT_HOLDER"));
  if (!sahip) throw new Error("Hesap sahibi bulunamadı, TestFlight sayfasından elle eklenmeli");
  const { username: email, firstName, lastName } = sahip.attributes;
  if ((await api(d, `betaGroups/${grup.id}/betaTesters?limit=200`)).some((t) => t.attributes.email?.toLowerCase() === email.toLowerCase())) {
    return console.log("Hesap sahibi zaten testçi");
  }
  await api(d, "betaTesters", {
    type: "betaTesters", attributes: { email, firstName, lastName },
    relationships: { betaGroups: { data: [{ type: "betaGroups", id: grup.id }] } },
  });
  console.log("Hesap sahibi testçi olarak eklendi");
}

/** Son build'ler telefona açık mı? Mail adresi yazdırmaz */
async function durum(d) {
  const uyg = await uygulamaBul(d);
  for (const b of await api(d, `builds?filter[app]=${uyg}&sort=-uploadedDate&limit=4`)) {
    const x = b.attributes, t = (await api(d, `builds/${b.id}/buildBetaDetail`)).attributes;
    console.log(`Build ${x.version}: ${x.processingState}, iç test ${t.internalBuildState}, şifreleme beyanı ${x.usesNonExemptEncryption}, en düşük iOS ${x.minOsVersion}, süresi doldu ${x.expired}, yüklendi ${x.uploadedDate}`);
  }
  for (const g of await api(d, `betaGroups?filter[app]=${uyg}&limit=50`)) {
    const t = await api(d, `betaGroups/${g.id}/betaTesters?limit=200`);
    console.log(`Grup ${g.attributes.name}: iç ${g.attributes.isInternalGroup}, tüm build'ler ${g.attributes.hasAccessToAllBuilds}, testçiler ${t.map((x) => x.attributes.state ?? "?").join(", ")}`);
  }
}

/** Testçilerin gönderdiği çökme kayıtları ve ekran görüntülü yorumlar. Mail adresi yazdırmaz */
async function cokme(d) {
  const uyg = await uygulamaBul(d);
  for (const b of await api(d, `builds?filter[app]=${uyg}&sort=-uploadedDate&limit=6`)) {
    // Sayılar geri bildirim gönderilmese de gelir
    try { console.log(`Build ${b.attributes.version}: ${JSON.stringify(await api(d, `builds/${b.id}/metrics/betaBuildUsages`))}`); }
    catch (e) { console.log(`Build ${b.attributes.version}: sayı alınamadı: ${e.message}`); }
  }
  const yaz = (x) => `${x.createdDate} | ${x.deviceModel} iOS ${x.osVersion} | açık kalma ${x.appUptimeInMilliseconds} ms | yorum: ${x.comment ?? "-"}`;
  for (const c of await api(d, `apps/${uyg}/betaFeedbackCrashSubmissions?sort=-createdDate&limit=20`)) {
    console.log(`\n===== ÇÖKME ${yaz(c.attributes)}`);
    try { console.log((await api(d, `betaFeedbackCrashSubmissions/${c.id}/crashLog`)).attributes.logText); }
    catch (e) { console.log(`kayıt alınamadı: ${e.message}`); }
  }
  for (const c of await api(d, `apps/${uyg}/betaFeedbackScreenshotSubmissions?sort=-createdDate&limit=20`)) console.log(`\n===== YORUM ${yaz(c.attributes)}`);
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  try {
    const d = ortamOku(process.env), [, , is, deger] = process.argv;
    if (is === "kontrol") { await uygulamaBul(d); await eklentiKimligi(d); await yetkiler(d); console.log("Anahtarlar ve uygulama kaydı doğru"); }
    else if (is === "anahtar") writeFileSync(deger, d.anahtar.export({ type: "pkcs8", format: "pem" }), { mode: 0o600 });
    else if (is === "davet") await davet(d, deger);
    else if (is === "durum") await durum(d);
    else if (is === "cokme") await cokme(d);
    else throw new Error("kontrol, anahtar, davet, durum ya da cokme yazılmalı");
  } catch (e) { console.log(`HATA: ${e.message}`); process.exit(1); }
}
