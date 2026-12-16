#!/usr/bin/env node
/**
 * One-time Firestore seeder for Rentiq (`rentiq-8220f`).
 *
 * Usage:
 *   cd backend/tools
 *   npm install
 *   set FIREBASE_SERVICE_ACCOUNT_PATH=..\..\service-account.json
 *   node seed.js
 *
 * Seed data lives ONLY here — never inside the Flutter client app.
 */

const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');

function resolveCredPath() {
  const argPath = process.argv.slice(2).find((a) => !a.startsWith('-')) || '';
  const raw =
    argPath ||
    process.env.FIREBASE_SERVICE_ACCOUNT_PATH ||
    process.env.GOOGLE_APPLICATION_CREDENTIALS ||
    '';
  const cleaned = raw.trim().replace(/^["']|["']$/g, '').trim();
  if (cleaned) return path.resolve(cleaned);

  const candidates = [
    path.resolve(__dirname, 'service-account.json'),
    path.resolve(__dirname, '..', 'service-account.json'),
    path.resolve(__dirname, '..', '..', 'service-account.json'),
  ];
  return candidates.find((c) => fs.existsSync(c)) || '';
}

function initFirebase() {
  const credPath = resolveCredPath();

  if (credPath) {
    if (!fs.existsSync(credPath)) {
      throw new Error(
        `Service account JSON file not found at:\n  ${credPath}\nDownload a fresh key from Firebase Console -> Project Settings -> Service accounts, then run:\n  node seed.js "C:\\path\\to\\your-key.json"`
      );
    }
    const sa = JSON.parse(fs.readFileSync(credPath, 'utf8'));
    if (!sa.private_key || !sa.client_email) {
      throw new Error(`Invalid service account JSON at ${credPath} (missing client_email/private_key).`);
    }
    console.log(`Authenticating with ${sa.client_email} (project: ${sa.project_id})...`);
    admin.initializeApp({ credential: admin.credential.cert(sa) });
  } else if (process.env.FIRESTORE_EMULATOR_HOST) {
    admin.initializeApp({ projectId: process.env.FIREBASE_PROJECT_ID || 'demo-rentiq' });
  } else {
    throw new Error(
      'Missing Firebase service account JSON.\nPass it directly:\n  node seed.js "C:\\Users\\kushp\\Downloads\\your-key.json"'
    );
  }
  return admin.firestore();
}

function buildKeywords(...parts) {
  const words = new Set();
  for (const part of parts) {
    const clean = String(part || '').toLowerCase().trim();
    if (!clean) continue;
    words.add(clean);
    for (const token of clean.split(/[\s,.\-_/()]+/)) {
      if (token.length >= 2) {
        for (let i = 2; i <= Math.min(token.length, 10); i += 1) {
          words.add(token.slice(0, i));
        }
      }
    }
  }
  return Array.from(words).slice(0, 60);
}

async function seed() {
  const db = initFirebase();
  const now = new Date().toISOString();
  const saleEndsAt = new Date(Date.now() + 72 * 3600 * 1000).toISOString();

  const categories = [
    { id: 'cat_electronics', name: 'Electronics', iconKey: 'electronics', iconUrl: 'https://images.unsplash.com/photo-1517336714731-489689fd1ca8?w=600&q=80', imageUrl: 'https://images.unsplash.com/photo-1517336714731-489689fd1ca8?w=600&q=80', maxDailyRate: 3000, kycLevel: 'standard', enabled: true, status: 'active', sortOrder: 1 },
    { id: 'cat_cameras', name: 'Cameras', iconKey: 'cameras', iconUrl: 'https://images.unsplash.com/photo-1516035069371-29a1b244cc32?w=600&q=80', imageUrl: 'https://images.unsplash.com/photo-1516035069371-29a1b244cc32?w=600&q=80', maxDailyRate: 4000, kycLevel: 'standard', enabled: true, status: 'active', sortOrder: 2 },
    { id: 'cat_gaming', name: 'Gaming', iconKey: 'gaming', iconUrl: 'https://images.unsplash.com/photo-1606813907291-d86efa9b94db?w=600&q=80', imageUrl: 'https://images.unsplash.com/photo-1606813907291-d86efa9b94db?w=600&q=80', maxDailyRate: 2000, kycLevel: 'standard', enabled: true, status: 'active', sortOrder: 3 },
    { id: 'cat_cars', name: 'Cars', iconKey: 'cars', iconUrl: 'https://images.unsplash.com/photo-1503376780353-7e6692767b70?w=600&q=80', imageUrl: 'https://images.unsplash.com/photo-1503376780353-7e6692767b70?w=600&q=80', maxDailyRate: 15000, kycLevel: 'enhanced', enabled: true, status: 'active', sortOrder: 4 },
    { id: 'cat_bikes', name: 'Bikes', iconKey: 'bikes', iconUrl: 'https://images.unsplash.com/photo-1558981403-c5f9899a28bc?w=600&q=80', imageUrl: 'https://images.unsplash.com/photo-1558981403-c5f9899a28bc?w=600&q=80', maxDailyRate: 2500, kycLevel: 'standard', enabled: true, status: 'active', sortOrder: 5 },
    { id: 'cat_fashion', name: 'Fashion', iconKey: 'fashion', iconUrl: 'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600&q=80', imageUrl: 'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600&q=80', maxDailyRate: 5000, kycLevel: 'standard', enabled: true, status: 'active', sortOrder: 6 },
    { id: 'cat_tools', name: 'Tools', iconKey: 'tools', iconUrl: 'https://images.unsplash.com/photo-1504148455328-c376907d081c?w=600&q=80', imageUrl: 'https://images.unsplash.com/photo-1504148455328-c376907d081c?w=600&q=80', maxDailyRate: 1500, kycLevel: 'standard', enabled: true, status: 'active', sortOrder: 7 },
    { id: 'cat_furniture', name: 'Furniture', iconKey: 'furniture', iconUrl: 'https://images.unsplash.com/photo-1555041469-a586c61ea9bc?w=600&q=80', imageUrl: 'https://images.unsplash.com/photo-1555041469-a586c61ea9bc?w=600&q=80', maxDailyRate: 1800, kycLevel: 'standard', enabled: true, status: 'active', sortOrder: 8 },
  ];

  for (const c of categories) {
    await db.collection('categories').doc(c.id).set({ ...c, createdAt: now }, { merge: true });
  }

  const providers = [
    {
      id: 'PRV-SEED-001',
      ownerUid: 'PRV-SEED-001',
      businessName: 'Apex Rental Studio',
      ownerName: 'Rentiq Partner',
      email: 'partner@rentiq.in',
      category: 'Electronics',
      gstin: '24AAACA1234A1Z5',
      kycStatus: 'gstin_verified',
      status: 'live',
      rating: 4.9,
      reviewCount: 42,
      pickupZone: 'Navrangpura & SG Highway, Ahmedabad',
      serviceRadiusKm: 20,
      sameDayHandoff: true,
      commissionPct: 12,
      controls: { storefrontLive: true, autoApproveListings: true, featuredPartner: true, payoutsEnabled: true },
      bankAccount: { bankName: 'HDFC Bank', holderName: 'Apex Rental Studio', accountLast4: '4821', ifscCode: 'HDFC0001234', upiId: 'apex@hdfcbank' },
    },
  ];
  for (const p of providers) {
    await db.collection('providers').doc(p.id).set({ ...p, createdAt: now, updatedAt: now }, { merge: true });
  }

  const products = [
    {
      id: 'PRD-MBP-M3',
      title: 'MacBook Pro 14" M3',
      shortName: 'MacBook Pro M3',
      sku: 'RTQ-MBP-M3',
      providerId: 'PRV-SEED-001',
      providerName: 'Apex Rental Studio',
      ownerLocation: 'Ahmedabad',
      categoryId: 'cat_electronics',
      categoryName: 'Electronics',
      description: 'Apple M3 Pro chip, 18GB unified memory, 512GB SSD with Liquid Retina XDR display and MagSafe charger.',
      specifications: { Processor: 'M3 Pro 11-Core CPU', Memory: '18GB Unified RAM', Storage: '512GB NVMe SSD', Charger: '96W Fast Charger Included' },
      pricePerDay: 499,
      originalDailyPrice: 649,
      pricePerWeek: 2990,
      pricePerMonth: 10990,
      depositAmount: 5000,
      stock: 3,
      available: true,
      instantBooking: true,
      status: 'live',
      featured: true,
      rating: 4.9,
      reviewCount: 128,
      bookingCount: 46,
      isFlashSale: true,
      saleBadgeLabel: '23% OFF',
      isTopValueDeal: true,
      valueBadgeLabel: 'BEST VALUE',
      images: [
        'https://images.unsplash.com/photo-1517336714731-489689fd1ca8?w=1000&q=85',
        'https://images.unsplash.com/photo-1611186871348-b1ce696e52c9?w=1000&q=85',
      ],
    },
    {
      id: 'PRD-SONY-A7IV',
      title: 'Sony Alpha A7 IV Kit',
      shortName: 'Sony A7 IV',
      sku: 'RTQ-A7IV',
      providerId: 'PRV-SEED-001',
      providerName: 'Apex Rental Studio',
      ownerLocation: 'Ahmedabad',
      categoryId: 'cat_cameras',
      categoryName: 'Cameras',
      description: '33MP Full-Frame mirrorless camera paired with FE 28-70mm lens, 2x NP-FZ100 batteries, and dual charger.',
      specifications: { Sensor: '33MP Full-Frame CMOS', Video: '4K 60p 10-bit', Power: '2x NP-FZ100 Batteries', Storage: '64GB UHS-II SD Card' },
      pricePerDay: 799,
      originalDailyPrice: 999,
      pricePerWeek: 4890,
      pricePerMonth: 17500,
      depositAmount: 8000,
      stock: 2,
      available: true,
      instantBooking: true,
      status: 'live',
      featured: true,
      rating: 4.8,
      reviewCount: 94,
      bookingCount: 38,
      isFlashSale: true,
      saleBadgeLabel: '20% OFF',
      isTopValueDeal: false,
      images: [
        'https://images.unsplash.com/photo-1516035069371-29a1b244cc32?w=1000&q=85',
        'https://images.unsplash.com/photo-1502920917128-1aa500764cbd?w=1000&q=85',
      ],
    },
    {
      id: 'PRD-PS5-SLIM',
      title: 'PlayStation 5 + 2 DualSense',
      shortName: 'PlayStation 5',
      sku: 'RTQ-PS5',
      providerId: 'PRV-SEED-001',
      providerName: 'Apex Rental Studio',
      ownerLocation: 'Ahmedabad',
      categoryId: 'cat_gaming',
      categoryName: 'Gaming',
      description: 'Sony PS5 4K 120Hz console bundled with two DualSense wireless controllers and HDMI 2.1 cable.',
      specifications: { Storage: '825GB Custom SSD', Controllers: '2x DualSense Wireless', Display: '4K HDR @ 120Hz', Cable: 'HDMI 2.1 Included' },
      pricePerDay: 449,
      originalDailyPrice: 549,
      pricePerWeek: 2490,
      pricePerMonth: 8990,
      depositAmount: 4000,
      stock: 4,
      available: true,
      instantBooking: true,
      status: 'live',
      featured: true,
      rating: 4.9,
      reviewCount: 162,
      bookingCount: 64,
      isFlashSale: false,
      isTopValueDeal: true,
      valueBadgeLabel: 'TOP VALUE',
      images: [
        'https://images.unsplash.com/photo-1606813907291-d86efa9b94db?w=1000&q=85',
      ],
    },
    {
      id: 'PRD-IPHONE-15PRO',
      title: 'iPhone 15 Pro Max 256GB',
      shortName: 'iPhone 15 Pro',
      sku: 'RTQ-IP15P',
      providerId: 'PRV-SEED-001',
      providerName: 'Apex Rental Studio',
      ownerLocation: 'Ahmedabad',
      categoryId: 'cat_electronics',
      categoryName: 'Electronics',
      description: 'Natural Titanium iPhone 15 Pro Max unlocked for creators, events, and travel ProRes 4K video shoots.',
      specifications: { Chip: 'A17 Pro Bionic', Camera: '5x Telephoto Lens', Recording: 'ProRes Log 4K', Cable: 'USB-C Braided Cable' },
      pricePerDay: 399,
      originalDailyPrice: 499,
      pricePerWeek: 2390,
      pricePerMonth: 8490,
      depositAmount: 6000,
      stock: 3,
      available: true,
      instantBooking: true,
      status: 'live',
      featured: false,
      rating: 4.7,
      reviewCount: 71,
      bookingCount: 29,
      isFlashSale: true,
      saleBadgeLabel: '20% OFF',
      isTopValueDeal: true,
      valueBadgeLabel: 'CREATOR PICK',
      images: [
        'https://images.unsplash.com/photo-1695048133142-1a20484d2569?w=1000&q=85',
      ],
    },
  ];

  for (const p of products) {
    const specValues = p.specifications ? Object.values(p.specifications) : [];
    const keywords = buildKeywords(p.title, p.categoryName, p.providerName, ...specValues);
    await db.collection('products').doc(p.id).set({
      ...p,
      imageUrl: p.images[0],
      tags: [p.categoryName, p.providerName],
      searchKeywords: keywords,
      blockedDates: [],
      bookedDates: [],
      createdAt: now,
      updatedAt: now,
    }, { merge: true });
  }

  const banners = [
    {
      id: 'BNR-01',
      title: 'Rent Pro Tech From ₹399/day',
      subtitle: 'MacBooks, iPhones & Creator Kits delivered fast',
      pricePerDayLabel: 'From ₹399/day',
      ctaLabel: 'Explore Deals',
      imageUrl: 'https://images.unsplash.com/photo-1517336714731-489689fd1ca8?w=1200&q=85',
      categoryId: 'cat_electronics',
      productId: 'PRD-MBP-M3',
      targetCategoryName: 'Electronics',
      sortOrder: 0,
      active: true,
    },
    {
      id: 'BNR-02',
      title: 'Mirrorless Cameras & Lenses',
      subtitle: 'Sony A7 IV & cinema rigs for your weekend shoot',
      pricePerDayLabel: 'From ₹799/day',
      ctaLabel: 'Browse Cameras',
      imageUrl: 'https://images.unsplash.com/photo-1516035069371-29a1b244cc32?w=1200&q=85',
      categoryId: 'cat_cameras',
      productId: 'PRD-SONY-A7IV',
      targetCategoryName: 'Cameras',
      sortOrder: 1,
      active: true,
    },
    {
      id: 'BNR-03',
      title: 'Weekend PS5 & VR Parties',
      subtitle: 'DualSense controllers included at zero extra deposit',
      pricePerDayLabel: 'From ₹449/day',
      ctaLabel: 'Rent Consoles',
      imageUrl: 'https://images.unsplash.com/photo-1606813907291-d86efa9b94db?w=1200&q=85',
      categoryId: 'cat_gaming',
      productId: 'PRD-PS5-SLIM',
      targetCategoryName: 'Gaming',
      sortOrder: 2,
      active: true,
    },
  ];
  for (const b of banners) {
    await db.collection('banners').doc(b.id).set({ ...b, createdAt: now }, { merge: true });
  }

  await db.collection('sales').doc('SALE-FLASH-01').set({
    id: 'SALE-FLASH-01',
    title: 'Lowest Prices: Live Weekend Sale',
    type: 'flash_sale',
    badgeLabel: '23% OFF',
    discountPercent: 23,
    productIds: ['PRD-MBP-M3', 'PRD-SONY-A7IV', 'PRD-IPHONE-15PRO'],
    startsAt: now,
    endsAt: saleEndsAt,
    active: true,
    createdAt: now,
  }, { merge: true });

  await db.collection('sales').doc('DEAL-TOP-01').set({
    id: 'DEAL-TOP-01',
    title: 'Top Value Deals',
    type: 'top_value',
    badgeLabel: 'BEST VALUE',
    discountPercent: 18,
    productIds: ['PRD-PS5-SLIM', 'PRD-MBP-M3', 'PRD-IPHONE-15PRO'],
    startsAt: now,
    endsAt: saleEndsAt,
    active: true,
    createdAt: now,
  }, { merge: true });

  const faqs = [
    {
      id: 'FAQ-01',
      question: 'How does the security deposit work?',
      answer: 'Your refundable security deposit is held safely in Rentiq Escrow and released back to your original payment method within 24–48 hours after item inspection.',
      sortOrder: 1,
      active: true,
    },
    {
      id: 'FAQ-02',
      question: 'Can I extend my rental duration?',
      answer: 'Yes! Message your provider directly from My Rentals or Booking Details before your return date to extend your rental at the applicable daily or weekly rate.',
      sortOrder: 2,
      active: true,
    },
    {
      id: 'FAQ-03',
      question: 'What is covered under damage protection?',
      answer: 'Minor normal wear is fully covered. Any accidental damage beyond normal wear is evaluated transparently using pre- and post-rental inspection photos.',
      sortOrder: 3,
      active: true,
    },
    {
      id: 'FAQ-04',
      question: 'Why is Aadhaar KYC needed for high-value rentals?',
      answer: 'Aadhaar + selfie verification protects owners lending flagship cameras, laptops, and vehicles so security deposits can remain affordable.',
      sortOrder: 4,
      active: true,
    },
  ];
  for (const f of faqs) {
    await db.collection('faqs').doc(f.id).set({ ...f, updatedAt: now }, { merge: true });
  }

  await db.collection('promos').doc('RENTIQ20').set({
    id: 'RENTIQ20',
    code: 'RENTIQ20',
    discountPct: 20,
    maxUses: 500,
    usesCount: 0,
    active: true,
    createdAt: now,
  }, { merge: true });

  const appConfig = {
    helplinePhone: process.env.RENTIQ_HELPLINE || '+918000000000',
    minWithdrawalAmount: 500,
    gstRate: 18,
    carouselIntervalSeconds: 3,
    saleCountdownSeconds: 16335,
    appVersion: '1.0.0',
    latest_version: '1.0.0',
    apk_url: 'https://rentiq-download-8220f.web.app',
    legalTerms: 'By renting on Rentiq, renters and providers agree to return items in verified handover condition, complete KYC checks honestly, and resolve disputes via documented inspection photos.',
    privacyPolicy: 'Rentiq encrypts KYC uploads in private storage buckets readable only by the account owner and verified compliance officers. Full Aadhaar numbers are never persisted.',
    rentalTerms: 'Providers must inspect items at handover using the 4-digit OTP and record condition photos on return to release escrow payouts.',
  };

  await db.collection('settings').doc('global').set({
    id: 'global',
    platformControls: {
      mandatoryUserKyc: false,
      providerAutoApprove: false,
      instantUpiCheckout: true,
      emergencyMaintenance: false,
    },
    financialRules: {
      commissionPct: 12,
      userServiceFeePct: 3,
      latePenaltyPerDay: 500,
      gstRate: 18,
      autoReleaseDeposit24h: true,
      instantPayoutThreshold: 50000,
    },
    appConfig,
    lastModifiedText: 'seeded',
  }, { merge: true });

  await db.collection('app_config').doc('public').set({
    ...appConfig,
    instantUpiCheckout: true,
    emergencyMaintenance: false,
    updatedAt: now,
  }, { merge: true });

  const adminEmail = (process.env.ADMIN_EMAIL || 'rentiqadmin@gmail.com').trim();
  if (adminEmail) {
    try {
      const adminUser = await admin.auth().getUserByEmail(adminEmail);
      await admin.auth().setCustomUserClaims(adminUser.uid, {
        role: 'super_admin',
        admin: true,
      });
      console.log(`Granted super_admin claims to ${adminEmail} (${adminUser.uid}).`);
    } catch (err) {
      console.log(`Skipped admin claims for ${adminEmail} (${err.message}).`);
    }
  }

  console.log('Seed completed cleanly into Firestore (categories, providers, products, banners, sales, faqs, promos, settings, app_config).');
}

seed().catch((err) => {
  console.error('Seed failed:', err);
  process.exit(1);
});
