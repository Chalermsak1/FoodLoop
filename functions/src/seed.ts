import * as admin from "firebase-admin";
import { FoodListingDoc, ImpactSummaryDoc, ProviderDoc } from "./types";

/**
 * Seeds deterministic pilot demo data (Bangkok: Pathum Wan, Ari/Phaya Thai, Silom)
 * into a Firebase Emulator or isolated dev project.
 *
 * Usage (with Emulator running):
 *   FIRESTORE_EMULATOR_HOST=localhost:8080 FIREBASE_AUTH_EMULATOR_HOST=localhost:9099 \
 *   node lib/src/seed.js
 */
async function seed(): Promise<void> {
  if (!admin.apps.length) {
    admin.initializeApp({ projectId: process.env.GCLOUD_PROJECT || "foodloop-dev" });
  }
  const db = admin.firestore();
  const now = Date.now();
  const toTs = (ms: number) => admin.firestore.Timestamp.fromMillis(ms);

  const providers: Array<Omit<ProviderDoc, "createdAt" | "updatedAt" | "approvedAt" | "geoPoint"> & {
    geoPoint: admin.firestore.GeoPoint;
    approvedAt: admin.firestore.Timestamp;
    createdAt: admin.firestore.Timestamp;
    updatedAt: admin.firestore.Timestamp;
  }> = [
    {
      id: "prov_kruajaidee",
      ownerUid: "demo_provider_1",
      name: "ร้านครัวใจดี (สาขากรุงเทพฯ)",
      phone: "02-123-4567",
      contactName: "คุณใจดี รักษ์โลก",
      cityId: "bangkok",
      zoneId: "pathumwan",
      pickupAddress: "123 ถนนพระราม 1 เขตปทุมวัน กรุงเทพมหานคร",
      pickupInstructions: "แสดง QR Code ที่เคาน์เตอร์รับอาหารหน้าร้าน (ประตูซ้าย)",
      openingHours: "10:00 – 20:30 น.",
      geoPoint: new admin.firestore.GeoPoint(13.7465, 100.5347),
      verificationStatus: "approved",
      verificationNotes: "Verified Bangkok Pilot Partner",
      approvedAt: toTs(now - 86_400_000 * 7),
      createdAt: toTs(now - 86_400_000 * 10),
      updatedAt: toTs(now)
    },
    {
      id: "prov_aroi_siam",
      ownerUid: "demo_provider_2",
      name: "ร้านอร่อยย่านสยาม",
      phone: "02-234-5678",
      contactName: "คุณนภา พาอิ่ม",
      cityId: "bangkok",
      zoneId: "pathumwan",
      pickupAddress: "สยามสแควร์ ซอย 5 เขตปทุมวัน กรุงเทพมหานคร",
      pickupInstructions: "ติดต่อจุดรับอาหาร FoodLoop ด้านหน้าร้าน",
      openingHours: "11:00 – 20:00 น.",
      geoPoint: new admin.firestore.GeoPoint(13.7453, 100.5338),
      verificationStatus: "approved",
      verificationNotes: "Verified Bangkok Pilot Partner",
      approvedAt: toTs(now - 86_400_000 * 5),
      createdAt: toTs(now - 86_400_000 * 8),
      updatedAt: toTs(now)
    },
    {
      id: "prov_baanrao_ari",
      ownerUid: "demo_provider_3",
      name: "ครัวบ้านเรา",
      phone: "02-345-6789",
      contactName: "คุณวิชัย สุขใจ",
      cityId: "bangkok",
      zoneId: "phayathai",
      pickupAddress: "ซอยอารีย์ 2 เขตพญาไท กรุงเทพมหานคร",
      pickupInstructions: "รับได้ที่เคาน์เตอร์ด้านหน้า ช่องรับอาหารกลับบ้าน",
      openingHours: "09:30 – 20:00 น.",
      geoPoint: new admin.firestore.GeoPoint(13.7796, 100.5447),
      verificationStatus: "approved",
      verificationNotes: "Verified Bangkok Pilot Partner",
      approvedAt: toTs(now - 86_400_000 * 4),
      createdAt: toTs(now - 86_400_000 * 6),
      updatedAt: toTs(now)
    }
  ];

  for (const p of providers) {
    await db.collection("providers").doc(p.id).set(p);
  }

  const sampleListings: Array<
    Omit<FoodListingDoc, "preparedAt" | "pickupStartAt" | "pickupEndAt" | "createdAt" | "updatedAt" | "geoPoint"> & {
      geoPoint: admin.firestore.GeoPoint;
      preparedAt: admin.firestore.Timestamp;
      pickupStartAt: admin.firestore.Timestamp;
      pickupEndAt: admin.firestore.Timestamp;
      createdAt: admin.firestore.Timestamp;
      updatedAt: admin.firestore.Timestamp;
    }
  > = [
    {
      id: "list_khaomangai",
      providerId: "prov_aroi_siam",
      providerOwnerUid: "demo_provider_2",
      providerName: "ร้านอร่อยย่านสยาม",
      cityId: "bangkok",
      zoneId: "pathumwan",
      pickupAddress: "สยามสแควร์ ซอย 5 เขตปทุมวัน กรุงเทพมหานคร",
      pickupInstructions: "ติดต่อจุดรับอาหาร FoodLoop ด้านหน้าร้าน",
      geoPoint: new admin.firestore.GeoPoint(13.7453, 100.5338),
      title: "ข้าวมันไก่ (เหลือวันนี้)",
      description: "ข้าวมันไก่พร้อมน้ำจิ้มสูตรพิเศษจากร้าน ปรุงสดวันนี้ บรรจุกล่องปิดสนิท",
      category: "cooked_meal",
      imagePaths: ["demo/khaomangai.jpg"],
      priceMode: "discounted",
      originalPriceSatang: 9000,
      offerPriceSatang: 4500,
      currency: "THB",
      totalQuantity: 5,
      availableQuantity: 4,
      pickedUpQuantity: 1,
      preparedAt: toTs(now - 45 * 60_000),
      pickupStartAt: toTs(now + 15 * 60_000),
      pickupEndAt: toTs(now + 180 * 60_000),
      storageMethod: "hot_above_63c",
      storageAttestation: true,
      allergenDisclosure: ["ไข่", "ถั่วเหลือง"],
      allergenUnknown: false,
      status: "published",
      createdAt: toTs(now - 30 * 60_000),
      updatedAt: toTs(now)
    },
    {
      id: "list_mangostickyrice",
      providerId: "prov_kruajaidee",
      providerOwnerUid: "demo_provider_1",
      providerName: "ร้านครัวใจดี (สาขากรุงเทพฯ)",
      cityId: "bangkok",
      zoneId: "pathumwan",
      pickupAddress: "123 ถนนพระราม 1 เขตปทุมวัน กรุงเทพมหานคร",
      pickupInstructions: "แสดง QR Code ที่เคาน์เตอร์รับอาหารหน้าร้าน (ประตูซ้าย)",
      geoPoint: new admin.firestore.GeoPoint(13.7465, 100.5347),
      title: "ข้าวเหนียวมะม่วง",
      description: "ข้าวเหนียวมูนกะทิสดพร้อมมะม่วงน้ำดอกไม้หวานฉ่ำ แจกฟรีสำหรับชุมชน",
      category: "bakery",
      imagePaths: ["demo/mango_sticky_rice.jpg"],
      priceMode: "free",
      originalPriceSatang: null,
      offerPriceSatang: 0,
      currency: "THB",
      totalQuantity: 5,
      availableQuantity: 4,
      pickedUpQuantity: 1,
      preparedAt: toTs(now - 40 * 60_000),
      pickupStartAt: toTs(now + 10 * 60_000),
      pickupEndAt: toTs(now + 150 * 60_000),
      storageMethod: "chilled_below_5c",
      storageAttestation: true,
      allergenDisclosure: ["กะทิ"],
      allergenUnknown: false,
      status: "published",
      createdAt: toTs(now - 25 * 60_000),
      updatedAt: toTs(now)
    },
    {
      id: "list_padthai",
      providerId: "prov_baanrao_ari",
      providerOwnerUid: "demo_provider_3",
      providerName: "ครัวบ้านเรา",
      cityId: "bangkok",
      zoneId: "phayathai",
      pickupAddress: "ซอยอารีย์ 2 เขตพญาไท กรุงเทพมหานคร",
      pickupInstructions: "รับได้ที่เคาน์เตอร์ด้านหน้า ช่องรับอาหารกลับบ้าน",
      geoPoint: new admin.firestore.GeoPoint(13.7796, 100.5447),
      title: "ผัดไทยกุ้งสด",
      description: "ผัดไทยเส้นจันท์กุ้งสดปรุงใหม่ บรรจุกล่องอาหารปลอดภัย",
      category: "cooked_meal",
      imagePaths: ["demo/padthai.jpg"],
      priceMode: "discounted",
      originalPriceSatang: 9900,
      offerPriceSatang: 5900,
      currency: "THB",
      totalQuantity: 4,
      availableQuantity: 3,
      pickedUpQuantity: 1,
      preparedAt: toTs(now - 35 * 60_000),
      pickupStartAt: toTs(now + 20 * 60_000),
      pickupEndAt: toTs(now + 160 * 60_000),
      storageMethod: "hot_above_63c",
      storageAttestation: true,
      allergenDisclosure: ["กุ้ง", "ถั่วลิสง", "ไข่"],
      allergenUnknown: false,
      status: "published",
      createdAt: toTs(now - 20 * 60_000),
      updatedAt: toTs(now)
    }
  ];

  for (const item of sampleListings) {
    await db.collection("foodListings").doc(item.id).set(item);
  }

  const cityImpact: Omit<ImpactSummaryDoc, "updatedAt"> & { updatedAt: admin.firestore.Timestamp } = {
    id: "city_bangkok",
    scope: "city",
    cityId: "bangkok",
    totalUnits: 74,
    freeUnits: 29,
    discountedUnits: 45,
    completedPickups: 52,
    updatedAt: toTs(now)
  };
  await db.collection("impactSummaries").doc(cityImpact.id).set(cityImpact);

  console.log("[FoodLoop Seed] Pilot Bangkok seed data written successfully.");
}

seed().catch((err) => {
  console.error("[FoodLoop Seed] Failed:", err);
  process.exit(1);
});
