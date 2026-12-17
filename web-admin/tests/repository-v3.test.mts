import test from 'node:test';
import assert from 'node:assert/strict';

// In-memory localStorage mock before importing repositories
const store = new Map<string, string>();
(globalThis as Record<string, unknown>).localStorage = {
  getItem: (k: string) => (store.has(k) ? store.get(k)! : null),
  setItem: (k: string, v: string) => {
    store.set(k, String(v));
  },
  removeItem: (k: string) => {
    store.delete(k);
  },
  clear: () => {
    store.clear();
  },
  get length() {
    return store.size;
  },
  key: (idx: number) => Array.from(store.keys())[idx] ?? null,
};

// Seed legacy v2.1.0 + split-brain & v3.3.0 deprecated keys before loading dbRepository
store.set('wisgo_v2_db_version', '2.1.0');
store.set('wisgo_dispar_destinations_v2', JSON.stringify([{ id: 'legacy-1', category: 'Alam & Tebing', is_blank_spot: true }]));
store.set('wisgo_checklist_challenges', JSON.stringify([{ id: 'legacy-chl' }]));
store.set('wisgo_tourist_ugc_submissions', JSON.stringify([{ id: 'legacy-ugc' }]));
store.set('wisgo_v3_db_official_tariffs', JSON.stringify([{ id: 'trf-old' }]));
store.set('wisgo_v3_db_gaode_rankings', JSON.stringify([{ id: 'gao-old' }]));
store.set('wisgo_v3_db_gaode_config', JSON.stringify({ weight: 1 }));
store.set('wisgo_v3_db_posting_templates', JSON.stringify([{ id: 'tpl-old' }]));
store.set('wisgo_v3_db_cultural_events', JSON.stringify([{ id: 'ev-old' }]));
store.set('wisgo_v3_db_pungli_reports', JSON.stringify([{ id: 'pgl-old' }]));

const repoMod = await import('../src/services/dbRepository.ts');
const destMod = await import('../src/data/mockDestinations.ts');
const dbSeedMod = await import('../src/data/mockDatabaseV2.ts');

test('1. V3.5 migration wipes legacy/deprecated keys and seeds clean v3.5.0 data without Tariffs, Gaode, Checkpoints, Templates, or Pungli', () => {
  assert.equal(store.get('wisgo_v2_db_version'), '3.5.0');
  assert.equal(store.get('wisgo_dispar_destinations_v2'), undefined);
  assert.equal(store.get('wisgo_v3_db_partners'), undefined);
  assert.equal(store.get('wisgo_checklist_challenges'), undefined);
  assert.equal(store.get('wisgo_tourist_ugc_submissions'), undefined);
  assert.equal(store.get('wisgo_v3_db_official_tariffs'), undefined);
  assert.equal(store.get('wisgo_v3_db_gaode_rankings'), undefined);
  assert.equal(store.get('wisgo_v3_db_gaode_config'), undefined);
  assert.equal(store.get('wisgo_v3_db_posting_templates'), undefined);
  assert.equal(store.get('wisgo_v3_db_cultural_events'), undefined);
  assert.equal(store.get('wisgo_v3_db_pungli_reports'), undefined);
  assert.equal((repoMod as Record<string, unknown>).CulturalEventsRepo, undefined);
  assert.equal((repoMod as Record<string, unknown>).PungliReportsRepo, undefined);

  const destinations = repoMod.DestinationsRepo.getAll();
  assert.ok(destinations.length >= 20, 'Should seed at least 20 destinations');
  for (const d of destinations) {
    const raw = d as unknown as Record<string, unknown>;
    assert.equal(raw.is_blank_spot, undefined, `${d.id} must not have is_blank_spot`);
    assert.equal(raw.qr_placard_code, undefined, `${d.id} must not have qr_placard_code`);
    assert.equal(raw.tariffs, undefined, `${d.id} must not have tariffs`);
    assert.equal(raw.checkpoints, undefined, `${d.id} must not have checkpoints`);
    assert.equal(raw.crowd_level, undefined, `${d.id} must not have crowd_level`);
    assert.equal(raw.travel_time_min, undefined, `${d.id} must not have travel_time_min`);
    assert.equal(raw.estimated_cost, undefined, `${d.id} must not have estimated_cost`);
    assert.equal(
      (d.medan_indicator as unknown as Record<string, unknown> | undefined)?.cellular_signal,
      undefined,
      `${d.id} medan_indicator must not have cellular_signal`
    );
    assert.ok(
      typeof d.checkin_radius_m === 'number' && d.checkin_radius_m >= 50,
      `${d.id} must have valid checkin_radius_m`
    );
  }
});

test('2. Mobile-aligned Master Categories (7 in CategoriesRepo), Lubuk Hitam (CHL-LBH-10), and fixed Kab. Solok exist in DestinationsRepo', () => {
  const destinations = repoMod.DestinationsRepo.getAll();
  const categories = new Set(destinations.map((d: { category?: string }) => d.category));
  for (const expected of ['Gunung & Alam', 'Budaya & Nagari', 'Hidden Gem', 'Religi', 'Kuliner']) {
    assert.ok(categories.has(expected), `Missing master category: ${expected}`);
  }
  const masterCats = new Set(
    repoMod.CategoriesRepo.getByModule('destination').map((c: { name: string }) => c.name)
  );
  for (const expected of [
    'Gunung & Alam',
    'Pantai & Bahari',
    'Air Terjun',
    'Budaya & Nagari',
    'Hidden Gem',
    'Religi',
    'Kuliner',
  ]) {
    assert.ok(masterCats.has(expected), `Missing mobile master category in CategoriesRepo: ${expected}`);
  }
  assert.ok(
    destinations.some((d: { name: string }) => d.name.toLowerCase().includes('lubuk hitam')),
    'Missing Air Terjun Lubuk Hitam (CHL-LBH-10)'
  );
  const singkarak = destinations.find((d: { id: string }) => d.id === 'dest-007');
  assert.ok(singkarak, 'dest-007 should exist');
  assert.equal(singkarak.city_regency, 'Kab. Solok');
});

test('3. DestinationsRepo joins weather from WeatherMonitoringRepo, honors override, and syncs tips/aturan_destinasi', () => {
  const list = repoMod.DestinationsRepo.getAll();
  const first = list[0];
  assert.ok(first.weather && typeof first.weather.temperature_c === 'number', 'Destination must include joined weather');
  assert.ok(Array.isArray(first.tips) && first.tips.length > 0, 'Destination tips must be populated');
  assert.deepEqual(first.tips, first.aturan_destinasi, 'tips and aturan_destinasi must stay in sync');

  const updatedTips = [
    { id: 'tip-test-1', destination_id: first.id, title: 'Etika', content: 'Jaga kebersihan sungai.', is_important: true },
  ];
  repoMod.DestinationsRepo.save({
    ...first,
    weather_status: 'Waspada Hujan Lebat',
    tips: updatedTips,
  });
  const reloaded = repoMod.DestinationsRepo.getById(first.id);
  assert.equal(reloaded?.weather_status, 'Waspada Hujan Lebat');
  assert.equal(reloaded?.aturan_destinasi?.[0]?.content, 'Jaga kebersihan sungai.');
});

test('4. Trip Go 5-step verification, 3-step readiness progression, and e-Tiket Boarding Pass sync', () => {
  const pendingTrip = repoMod.OpenTripsRepo.getAll().find((t: { id: string }) => t.id === 'trp-004');
  assert.ok(pendingTrip, 'trp-004 pending_admin Trip Go seed must exist');
  assert.equal(pendingTrip.verification_status, 'pending_admin');

  const afterApprove = repoMod.OpenTripsRepo.verifyTripSubmission('trp-004', 'approved');
  const approved = afterApprove.find((t: { id: string }) => t.id === 'trp-004');
  assert.equal(approved?.verification_status, 'approved');
  assert.equal(approved?.status, 'Terverifikasi');

  const afterFinal = repoMod.OpenTripsRepo.advanceReadinessStage('trp-004', 'terfinalisasi');
  const finalized = afterFinal.find((t: { id: string }) => t.id === 'trp-004');
  assert.equal(finalized?.readiness_stage, 'terfinalisasi');
  assert.equal(finalized?.is_finalized, true);

  const txs = repoMod.OpenTripTransactionsRepo.getAll();
  assert.ok(txs.length > 0);
  assert.ok(
    txs.some((tx: { eticket_code?: string }) => typeof tx.eticket_code === 'string' && tx.eticket_code.startsWith('ETK-WISGO-')),
    'Paid Trip Go transactions must carry ETK-WISGO-* e-Tiket codes'
  );
});

test('5. Auto-category for Trip Go resolves accurately into 5 Master Categories', () => {
  assert.equal(destMod.determineCategoryForDestination('Lembah Harau'), 'Alam & Geopark');
  assert.equal(destMod.determineCategoryForDestination('Istano Basa Pagaruyung'), 'Budaya & Nagari');
  assert.equal(destMod.determineCategoryForDestination('Air Terjun Nyarai'), 'Hidden Gem');
  assert.equal(destMod.determineCategoryForDestination('Masjid Raya Sumatera Barat'), 'Religi');
  assert.equal(destMod.determineCategoryForDestination('Los Lambuang Nasi Kapau'), 'Kuliner');
  assert.equal(destMod.getCategorySvgPath('Alam & Geopark'), '/assets/icons/ikon-peta/pin_gunung.png');
  assert.equal(destMod.getCategorySvgPath('Pantai & Bahari'), '/assets/icons/ikon-peta/pin_pantai.png');
  assert.equal(destMod.getCategorySvgPath('Air Terjun'), '/assets/icons/ikon-peta/pin_airterjun.png');
});

test('6. DenahPointsRepo supports CRUD for 4 canonical facility categories (without UMKM)', () => {
  const before = repoMod.DenahPointsRepo.getByDestinationId('dest-001');
  assert.ok(before.length > 0, 'dest-001 should have seeded Denah 2D points');
  repoMod.DenahPointsRepo.save({
    id: 'dnh-test-99',
    destination_id: 'dest-001',
    category: 'LOKET',
    title: 'Loket Resmi Uji',
    description: 'Test LOKET point',
    x: 42,
    y: 58,
  });
  assert.ok(repoMod.DenahPointsRepo.getByDestinationId('dest-001').some((p: { id: string }) => p.id === 'dnh-test-99'));
  repoMod.DenahPointsRepo.delete('dnh-test-99');
  assert.ok(!repoMod.DenahPointsRepo.getByDestinationId('dest-001').some((p: { id: string }) => p.id === 'dnh-test-99'));
});

test('7. Emergency contacts (4 official Sumbar after migration 000027), Hazard alerts (4 corridors), and read-only Weather snapshot (no broadcast)', () => {
  const contacts = repoMod.EmergencyContactsRepo.getAll();
  assert.equal(contacts.length, 4);
  assert.ok(contacts.some((c: { agency_name: string; phone_number: string }) => c.agency_name === 'BPBD Sumatera Barat' && c.phone_number === '(0751) 890721'));
  assert.ok(!contacts.some((c: { agency_name: string }) => c.agency_name === 'Damkar Bukittinggi'));
  assert.ok(!contacts.some((c: { agency_name: string }) => c.agency_name === 'BPBD Pesisir Selatan'));

  const hazards = repoMod.HazardAlertsRepo.getAll();
  assert.equal(hazards.length, 4);
  for (const h of hazards) {
    assert.ok(['Normal', 'Waspada', 'Siaga', 'Awas Tutup Total'].includes(h.severity), `Invalid severity: ${h.severity}`);
  }

  const snap = repoMod.WeatherMonitoringRepo.getSnapshotForRegency('Kota Bukittinggi');
  assert.ok(snap && typeof snap.temperature_c === 'number', 'Weather info snapshot must remain available');
  assert.equal(
    (repoMod.WeatherMonitoringRepo as unknown as Record<string, unknown>).broadcastHazardAlert,
    undefined,
    'Weather broadcast must be removed'
  );
});

test('8. Contributor Star Grading (1-5 stars), Indonesian badge names, and Jejak WISGO drops sports km & checkpoints', () => {
  assert.deepEqual(destMod.calculateContributorStarGrade(0), { stars: 1, name: 'Pemula' });
  assert.deepEqual(destMod.calculateContributorStarGrade(3), { stars: 2, name: 'Penjelajah' });
  assert.deepEqual(destMod.calculateContributorStarGrade(6), { stars: 3, name: 'Petualang' });
  assert.deepEqual(destMod.calculateContributorStarGrade(10), { stars: 4, name: 'Perintis' });
  assert.deepEqual(destMod.calculateContributorStarGrade(15), { stars: 5, name: 'Pengelana' });

  const profiles = repoMod.UserProfilesRepo.getAll();
  assert.ok(profiles.length > 0);
  for (const p of profiles) {
    const raw = p as unknown as Record<string, unknown>;
    assert.equal(raw.total_distance_km, undefined, 'Jejak WISGO must not contain total_distance_km');
    assert.equal(raw.total_checkpoints, undefined, 'Jejak WISGO must not contain total_checkpoints');
    assert.ok(typeof p.visited_count === 'number', 'Jejak WISGO must track visited_count');
    assert.ok(
      typeof p.star_grade === 'number' && p.star_grade >= 1 && p.star_grade <= 5,
      'Jejak WISGO must track 1-5 star_grade'
    );
  }

  const levels = repoMod.AdventurerLevelsRepo.getAll();
  for (const lvl of levels) {
    assert.ok(!lvl.perk_description.includes('Geode'), 'Must not mention Geode');
    assert.ok(!lvl.perk_description.includes('Gaode'), 'Must not mention Gaode');
  }
});

test('9. Heatmap codes unique (PPJ & PDP), SOS News & Shunlu POIs valid, and System Benchmark complete', () => {
  const codes = dbSeedMod.SEED_REGENCY_HEATMAP.map((r: { code: string }) => r.code);
  assert.equal(new Set(codes).size, codes.length, 'Regency heatmap codes must be unique');
  assert.ok(codes.includes('PPJ') && codes.includes('PDP'));

  const sosNews = repoMod.SosNewsRepo.getAll();
  assert.ok(sosNews.length >= 3, 'Should seed 3 official Sumbar SOS news items');
  assert.ok(sosNews.some((n: { title: string }) => n.title.includes('Marapi')));

  const shunluPois = repoMod.ShunluPoisRepo.getAll();
  assert.ok(shunluPois.length >= 8, 'Should seed 8 Shunlu corridor POIs');
  assert.ok(shunluPois.some((p: { category: string }) => p.category === 'RM Padang'));

  const bm = destMod.INITIAL_SYSTEM_BENCHMARK;
  assert.equal(typeof bm.go_engine_latency_ms, 'number');
  assert.equal(typeof bm.postgres_spatial_query_ms, 'number');
  assert.equal(typeof bm.requests_per_second, 'number');
  assert.ok(Array.isArray(bm.benchmark_history) && bm.benchmark_history.length > 0);
});

test('10. NewTourRepo detects duplicate submissions and merges best data + best photo with contributor credits', () => {
  const dupGroups = repoMod.NewTourRepo.findDuplicateGroups();
  assert.ok(dupGroups.length >= 1, 'Should detect duplicate Sarasah Murai submissions (nt-001 & nt-003)');
  const sarasahGroup = dupGroups.find((g: Array<{ id: string }>) =>
    g.some((item) => item.id === 'nt-001') && g.some((item) => item.id === 'nt-003')
  );
  assert.ok(sarasahGroup && sarasahGroup.length === 2, 'Sarasah Murai duplicate group must contain nt-001 & nt-003');

  const merged = repoMod.NewTourRepo.mergeAndApproveToDestination({
    submissions: sarasahGroup,
    primaryDataSubmissionId: 'nt-001',
    coverPhotoSubmissionId: 'nt-003',
  });

  assert.equal(merged.name, 'Sarasah Murai Tersembunyi');
  assert.ok(merged.cover_image.includes('1432405972618'), 'Cover photo must come from nt-003');
  assert.ok(
    merged.gallery_images && merged.gallery_images.length >= 2,
    'Other submitter photos & multi-photo gallery must be preserved in gallery_images'
  );
  assert.ok(
    merged.gallery_images.some((u: string) => u.includes('1596401057633')),
    'nt-001 primary photo must be preserved in gallery_images'
  );
  assert.equal(merged.contributors?.length, 2, 'Both contributors must be credited');
  assert.equal(merged.contributors?.[0]?.name, 'Rian Pratama');
  assert.equal(merged.contributors?.[0]?.role, 'Kontributor Data & Tips');
  assert.equal(merged.contributors?.[1]?.name, 'Siti Rahma');
  assert.equal(merged.contributors?.[1]?.role, 'Kontributor Foto');

  const afterTours = repoMod.NewTourRepo.getAll();
  const nt1 = afterTours.find((t: { id: string }) => t.id === 'nt-001');
  const nt3 = afterTours.find((t: { id: string }) => t.id === 'nt-003');
  assert.equal(nt1?.status, 'approved');
  assert.equal(nt3?.status, 'approved');
  assert.equal(nt1?.merged_into_destination_id, merged.id);
  assert.equal(nt3?.merged_into_destination_id, merged.id);
});

test('11. DestinationsRepo.syncFromBackend merges Go payloads cleanly, strips legacy/deprecated fields, and preserves gallery & facilities_list', () => {
  const synced = repoMod.DestinationsRepo.syncFromBackend([
    {
      id: 'dest-001',
      slug: 'lembah-harau',
      name: 'Lembah Harau (Backend Live)',
      category_id: 'cat-alam-geopark',
      category: 'Alam & Geopark',
      city_regency: 'Kab. Lima Puluh Kota',
      description: 'Data langsung dari server Go Gin + PostgreSQL.',
      latitude: -0.1023,
      longitude: 100.6728,
      cover_image: 'https://example.com/harau.jpg',
      gallery_images: ['https://example.com/harau-2.jpg'],
      distance_km: 138,
      checkin_radius_m: 250,
      crowd_level: 'Sedang',
      travel_time_min: 195,
      estimated_cost: 20000,
      qr_placard_code: 'WISGO-HRU-001',
      medan_indicator: {
        id: 'med-dest-001',
        destination_id: 'dest-001',
        vehicle_access: 'Mobil OK',
        trekking_level: 'Mudah (Datar)',
        cellular_signal: '4G Kuat',
        facilities_list: ['Area Parkir', 'Toilet Umum', 'Musholla', 'Spot Foto'],
        facilities: 'Toilet, Musala & Parkir Lengkap',
        guide_need: 'Mandiri',
      },
    } as unknown as import('../src/types/contract.ts').Destination,
  ]);

  assert.equal(synced.length, 1);
  assert.equal(synced[0].name, 'Lembah Harau (Backend Live)');
  assert.equal(synced[0].checkin_radius_m, 250);
  assert.deepEqual(synced[0].gallery_images, ['https://example.com/harau-2.jpg']);
  assert.deepEqual(synced[0].medan_indicator?.facilities_list, [
    'Area Parkir',
    'Toilet Umum',
    'Musholla',
    'Spot Foto',
  ]);
  const rawSynced = synced[0] as unknown as Record<string, unknown>;
  assert.equal(rawSynced.crowd_level, undefined, 'syncFromBackend must strip deprecated crowd_level');
  assert.equal(rawSynced.estimated_cost, undefined, 'syncFromBackend must strip deprecated estimated_cost');
  assert.equal(rawSynced.qr_placard_code, undefined, 'syncFromBackend must strip deprecated qr_placard_code');
  assert.equal(
    synced[0].medan_indicator?.cellular_signal,
    '4G Kuat',
    'syncFromBackend must preserve and normalize cellular_signal from Go payload'
  );
  assert.ok(
    (synced[0].denah_points?.length || 0) > 0,
    'syncFromBackend must preserve local Denah 2D points'
  );
});

test('10. DestinationsRepo.syncFromBackend preserves tourist submission metadata fields', () => {
  const synced = repoMod.DestinationsRepo.syncFromBackend([
    {
      id: 'dest-sub-001',
      slug: 'air-terjun-tersembunyi',
      name: 'Air Terjun Tersembunyi',
      category_id: 'cat-hidden-gem',
      category: 'Hidden Gem',
      city_regency: 'Kab. Agam',
      description: 'Usulan wisatawan dari mobile.',
      latitude: -0.25,
      longitude: 100.3,
      cover_image: 'https://example.com/sub.jpg',
      crowd_level: 'Sepi',
      distance_km: 80,
      travel_time_min: 120,
      estimated_cost: 5000,
      is_hidden_gem: true,
      verification_status: 'verified',
      verified_at: '2026-12-01T10:00:00Z',
      admin_notes: '',
      submitted_by_user_id: 'usr-mobile-77',
      contributor_name: 'Rani Pesisir',
      is_new: true,
    },
  ]);

  assert.equal(synced.length, 1);
  assert.equal(synced[0].verification_status, 'verified');
  assert.equal(synced[0].verified_at, '2026-12-01T10:00:00Z');
  assert.equal(synced[0].submitted_by_user_id, 'usr-mobile-77');
  assert.equal(synced[0].contributor_name, 'Rani Pesisir');
  assert.equal(synced[0].is_new, true);
});

test('12. Single-input Level Settings auto-calculates 0-N, N+1-2N tiers and syncs UserProfilesRepo', () => {
  const { settings, levels } = repoMod.AdventurerLevelsRepo.setStepPoint(250);
  assert.equal(settings.level_step_point, 250);
  assert.equal(repoMod.AdventurerLevelsRepo.getStepPoint(), 250);
  assert.equal(levels.length, 5);
  assert.equal(levels[0].min_xp, 0);
  assert.equal(levels[0].max_xp, 250);
  assert.equal(levels[1].min_xp, 251);
  assert.equal(levels[1].max_xp, 500);
  assert.equal(levels[2].min_xp, 501);
  assert.equal(levels[2].max_xp, 750);
  assert.equal(levels[3].min_xp, 751);
  assert.equal(levels[3].max_xp, 1000);
  assert.equal(levels[4].min_xp, 1001);

  assert.deepEqual(destMod.calculateAdventurerLevel(0, 250), { level: 1, name: 'Pemula' });
  assert.deepEqual(destMod.calculateAdventurerLevel(250, 250), { level: 1, name: 'Pemula' });
  assert.deepEqual(destMod.calculateAdventurerLevel(251, 250), { level: 2, name: 'Penjelajah' });
  assert.deepEqual(destMod.calculateAdventurerLevel(501, 250), { level: 3, name: 'Petualang' });
  assert.deepEqual(destMod.calculateAdventurerLevel(751, 250), { level: 4, name: 'Perintis' });
  assert.deepEqual(destMod.calculateAdventurerLevel(1001, 250), { level: 5, name: 'Pengelana' });

  // Reset back to default 100
  repoMod.AdventurerLevelsRepo.setStepPoint(100);
  assert.equal(repoMod.AdventurerLevelsRepo.getStepPoint(), 100);
});

test('13. Master Category & Master Facility CRUD + Safe Delete + Destination checkin_radius_m & multi-photo persistence', () => {
  // Verify 14 canonical mobile facilities are seeded
  const seededFacilities = repoMod.CategoriesRepo.getByModule('facility');
  assert.ok(seededFacilities.length >= 14, 'Should seed all 14 canonical mobile facilities');

  // Create custom facility and verify rename sync & delete cleanup on destination
  repoMod.CategoriesRepo.save({
    id: 'cat-fac-test-ev',
    slug: 'charging-ev',
    name: 'Charging EV',
    icon_url: '/assets/icons/ikon-fasilitas/fac_parkir.png',
    module_type: 'facility',
  });

  // Create custom category with uploaded data URL icon
  repoMod.CategoriesRepo.save({
    id: 'cat-agrowisata-test',
    slug: 'agrowisata-test',
    name: 'Agrowisata Test',
    icon_url: 'data:image/svg+xml;base64,PHN2Zz48L3N2Zz4=',
    module_type: 'destination',
  });
  const createdCat = repoMod.CategoriesRepo.getById('cat-agrowisata-test');
  assert.ok(createdCat);
  assert.equal(createdCat.name, 'Agrowisata Test');

  // Attach a destination using custom category + custom facility + checkin_radius_m + gallery_images
  const baseDest = repoMod.DestinationsRepo.getAll()[0];
  repoMod.DestinationsRepo.save({
    ...baseDest,
    id: 'dest-custom-agro-1',
    name: 'Kebun Teh Alahan Panjang Uji',
    category_id: 'cat-agrowisata-test',
    category: 'Agrowisata Test',
    difficulty: 'Hard',
    checkin_points: 350,
    checkin_radius_m: 300,
    gallery_images: ['https://example.com/agro-1.jpg', 'https://example.com/agro-2.jpg'],
    medan_indicator: {
      ...baseDest.medan_indicator!,
      destination_id: 'dest-custom-agro-1',
      facilities_list: ['Area Parkir', 'Charging EV'],
      facilities: 'Terbatas (Area Parkir, Charging EV)',
    },
  });
  const savedDest = repoMod.DestinationsRepo.getById('dest-custom-agro-1');
  assert.equal(savedDest?.category, 'Agrowisata Test');
  assert.equal(savedDest?.difficulty, 'Hard');
  assert.equal(savedDest?.checkin_points, 350);
  assert.equal(savedDest?.checkin_radius_m, 300);
  assert.equal(savedDest?.gallery_images?.length, 2);
  assert.ok(savedDest?.medan_indicator?.facilities_list?.includes('Charging EV'));
  assert.equal(
    repoMod.CategoriesRepo.resolveIconForDestination(savedDest?.category_id, savedDest?.category),
    'data:image/svg+xml;base64,PHN2Zz48L3N2Zz4='
  );

  // Rename custom facility -> must propagate to destination facilities_list
  repoMod.CategoriesRepo.save({
    id: 'cat-fac-test-ev',
    slug: 'stasiun-ev',
    name: 'Stasiun EV',
    icon_url: '/assets/icons/ikon-fasilitas/fac_parkir.png',
    module_type: 'facility',
  });
  assert.ok(
    repoMod.DestinationsRepo.getById('dest-custom-agro-1')?.medan_indicator?.facilities_list?.includes('Stasiun EV'),
    'Renaming a master facility must propagate to destinations'
  );

  // Deleting a master facility cleans it from destinations cleanly
  const delFac = repoMod.CategoriesRepo.delete('cat-fac-test-ev');
  assert.equal(delFac.ok, true);
  assert.ok(
    !repoMod.DestinationsRepo.getById('dest-custom-agro-1')?.medan_indicator?.facilities_list?.includes('Stasiun EV'),
    'Deleting a master facility must remove it from destinations'
  );

  // Safe Delete must block deleting category while used by destination
  const blocked = repoMod.CategoriesRepo.delete('cat-agrowisata-test');
  assert.equal(blocked.ok, false);
  assert.equal(blocked.usedCount, 1);

  // Safe Delete with reassignment must succeed and move destination cleanly
  const reassigned = repoMod.CategoriesRepo.delete('cat-agrowisata-test', 'cat-alam-geopark');
  assert.equal(reassigned.ok, true);
  assert.equal(repoMod.CategoriesRepo.getById('cat-agrowisata-test'), undefined);
  assert.equal(repoMod.DestinationsRepo.getById('dest-custom-agro-1')?.category_id, 'cat-alam-geopark');

  // Cleanup test destination
  repoMod.DestinationsRepo.delete('dest-custom-agro-1');
});

test('14. DestinationReportsRepo soft-closes locations without deleting history & NotifikasiRepo targets Province/Radius', () => {
  repoMod.DestinationsRepo.resetToDefault();
  const reports = repoMod.DestinationReportsRepo.getAll();
  assert.ok(reports.length >= 2, 'Should seed disaster/closure destination reports');

  const firstRep = reports[0];
  const { updatedDestination } = repoMod.DestinationReportsRepo.resolveReport(
    firstRep.id,
    'temporarily_closed',
    'Ditutup sementara pasca galodo'
  );
  assert.ok(updatedDestination, 'Target destination must still exist (soft-hide, never hard-deleted)');
  assert.equal(updatedDestination.operational_status, 'temporarily_closed');
  assert.equal(updatedDestination.closure_reason, 'Ditutup sementara pasca galodo');

  // Reopen cleanly
  repoMod.DestinationsRepo.save({ ...updatedDestination, operational_status: 'active', closure_reason: undefined });
  assert.equal(repoMod.DestinationsRepo.getById(updatedDestination.id)?.operational_status, 'active');

  // Targeted Pop-Up Notification (Province vs Radius)
  const sampleDest = repoMod.DestinationsRepo.getAll()[0];
  const provNotif = repoMod.NotifikasiRepo.broadcastNewDestination(
    { ...sampleDest, submitted_by_name: 'Rian Pratama', province: 'Sumatera Barat' },
    { scope: 'province', province: 'Sumatera Barat' }
  );
  assert.equal(provNotif.target_scope, 'province');
  assert.equal(provNotif.target_province, 'Sumatera Barat');
  assert.ok(provNotif.message.includes('Rian Pratama'));

  const radNotif = repoMod.NotifikasiRepo.broadcastNewDestination(sampleDest, {
    scope: 'radius',
    radiusKm: 25,
  });
  assert.equal(radNotif.target_scope, 'radius');
  assert.equal(radNotif.target_radius_km, 25);
});

test('15. Destination Icon Pack registry & icon_key/icon_asset persistence with safe fallback', async () => {
  const iconMod = await import('../src/data/destinationIcons.ts');
  assert.equal(iconMod.DESTINATION_ICON_PACK.length, 38);
  assert.ok(iconMod.DESTINATION_ICON_PACK.some((i) => i.key === 'cat_tripgo'));

  // Fallback for legacy destination without icon_key
  const fallback = iconMod.resolveDestinationIconItem(undefined, 'Budaya & Nagari', 'Istano Basa Pagaruyung');
  assert.equal(fallback.key, 'pin_budaya');
  assert.equal(fallback.mobileAssetPath, 'assets/images/ikon-peta/pin_budaya.png');

  // Persist explicit icon_key on destination
  const first = repoMod.DestinationsRepo.getAll()[0];
  repoMod.DestinationsRepo.save({
    ...first,
    icon_key: 'fac_rumahgadang',
    icon_asset: 'assets/images/ikon-fasilitas/fac_rumahgadang.png',
  });
  const reloaded = repoMod.DestinationsRepo.getById(first.id);
  assert.equal(reloaded?.icon_key, 'fac_rumahgadang');
  assert.equal(reloaded?.icon_asset, 'assets/images/ikon-fasilitas/fac_rumahgadang.png');
});

test('16. Offline Trekking Trails (Migration 000012), 7 Mobile Categories + 14 Facilities, NewTour 360° handoff, & Offline Map Radius presets (000011)', () => {
  assert.equal(destMod.MASTER_DESTINATION_CATEGORIES.length, 7);
  assert.equal(destMod.PRESET_FACILITY_ICONS.length, 14);
  assert.deepEqual(
    destMod.OFFLINE_MAP_RADIUS_PRESETS.map((p: { km: number }) => p.km),
    [5, 15, 30, 50, 100]
  );

  // Migration 000012: 5 curated Sumbar trails + CRUD
  const seededTrails = repoMod.DestinationTrailsRepo.getAll();
  assert.equal(seededTrails.length, 5);
  assert.ok(seededTrails.some((t: { id: string }) => t.id === 'trail-nyarai'));
  assert.ok(seededTrails.some((t: { id: string }) => t.id === 'trail-harau'));

  repoMod.DestinationTrailsRepo.save({
    id: 'trail-test-custom',
    destination_id: 'dest-008',
    trail_name: 'Jalur Trekking Uji Singgalang',
    trailhead_name: 'Posko Pandai Sikek',
    trailhead_lat: -0.389,
    trailhead_lng: 100.331,
    distance_km: 4.5,
    estimated_walk_minutes: 95,
    elevation_gain_m: 310,
    difficulty: 'Sedang - Curam',
    guide_required: true,
    water_sources_note: 'Mata air di Pos 1',
    safety_notes: 'Bawa jaket hujan',
    waypoints: [
      [-0.389, 100.331],
      [-0.391, 100.333],
    ],
    checkpoints: [
      { name: 'Posko Pandai Sikek', type: 'trailhead', lat: -0.389, lng: 100.331, km_from_start: 0 },
    ],
  });
  assert.ok(repoMod.DestinationTrailsRepo.getByDestinationId('dest-008')?.guide_required === true);
  repoMod.DestinationTrailsRepo.delete('trail-test-custom');
  assert.equal(repoMod.DestinationTrailsRepo.getByDestinationId('dest-008'), undefined);

  // NewTour with photo_360_url automatically creates a PanoramaScene in Studio360Repo on approve
  const approvedWith360 = repoMod.NewTourRepo.approveToDestinations({
    id: 'nt-360-test',
    name: 'Air Terjun Rimbo Uji',
    category_id: 'cat-air-terjun',
    category: 'Air Terjun',
    city_regency: 'Kab. Agam',
    description: 'Air terjun asri dengan foto panorama 360 derajat.',
    latitude: -0.25,
    longitude: 100.32,
    tips_menjaga: 'Bawa kembali seluruh sampah.',
    facilities: ['Area Parkir', 'Toilet Bersih', 'Jalur Trekking'],
    photo_url: 'https://example.com/cover.jpg',
    photo_360_url: 'https://example.com/pano-360.jpg',
    signal_level: 'Blank Spot',
    vehicle_access: 'Motor, Jalan Kaki',
    trail_level: 'Sedang',
    guide_need: 'Disarankan',
    is_sensitive: false,
    status: 'pending',
    submitter_name: 'Uji Kontributor',
    submitter_phone: '6281200001111',
    created_at: new Date().toISOString(),
  });
  const scenes = repoMod.Studio360Repo.getScenes(approvedWith360.id);
  assert.equal(scenes.length, 1);
  assert.equal(scenes[0].panorama_url, 'https://example.com/pano-360.jpg');
  assert.equal(approvedWith360.medan_indicator?.vehicle_access, 'Motor, Jalan Kaki');

  const firstDest = repoMod.DestinationsRepo.getAll()[0];
  repoMod.DestinationsRepo.save({
    ...firstDest,
    offline_radius_km: 50,
    offline_radius_m: 50000,
  });
  const reloadedDest = repoMod.DestinationsRepo.getById(firstDest.id);
  assert.equal(reloadedDest?.offline_radius_km, 50);
  assert.equal(reloadedDest?.offline_radius_m, 50000);
});

test('17. Master Category requires_trekking sync, active filtering, and canonical contextual trekking_level', async () => {
  const repoMod = await import('../src/services/dbRepository.ts');
  const destHelperMod = await import('../src/data/mockDestinations.ts');

  assert.deepEqual(
    [...destHelperMod.CANONICAL_TREKKING_LEVELS],
    ['Datar / Mudah', 'Sedang', 'Curam / Ekstrem']
  );
  assert.equal(destHelperMod.normalizeCanonicalTrekkingLevel('Mudah (Datar)'), 'Datar / Mudah');
  assert.equal(destHelperMod.normalizeCanonicalTrekkingLevel('Ekstrem (Curam)'), 'Curam / Ekstrem');
  assert.equal(destHelperMod.normalizeCanonicalTrekkingLevel('Sedang'), 'Sedang');
  assert.equal(destHelperMod.normalizeCanonicalTrekkingLevel(''), '');

  // Sync destination categories from backend with requires_trekking & soft-delete is_active
  const synced = repoMod.CategoriesRepo.syncDestinationCategoriesFromBackend([
    {
      id: 'cat-alam-geopark',
      slug: 'alam-geopark',
      name: 'Alam & Geopark',
      icon_url: '/assets/icons/ikon-peta/pin_gunung.png',
      module_type: 'destination',
      requires_trekking: true,
      is_active: true,
      destination_count: 7,
    },
    {
      id: 'cat-kuliner',
      slug: 'kuliner',
      name: 'Kuliner',
      icon_url: '/assets/icons/ikon-peta/pin_kuliner.png',
      module_type: 'destination',
      requires_trekking: false,
      is_active: true,
      destination_count: 4,
    },
    {
      id: 'cat-arsip-lama',
      slug: 'arsip-lama',
      name: 'Kategori Non-Aktif',
      icon_url: '/assets/icons/ikon-peta/pin_budaya.png',
      module_type: 'destination',
      requires_trekking: false,
      is_active: false,
      destination_count: 0,
    },
  ]);

  assert.equal(synced.length, 3);
  assert.equal(repoMod.CategoriesRepo.getById('cat-alam-geopark')?.requires_trekking, true);
  assert.equal(repoMod.CategoriesRepo.getById('cat-kuliner')?.requires_trekking, false);
  assert.equal(repoMod.CategoriesRepo.getById('cat-alam-geopark')?.destination_count, 7);
  assert.equal(repoMod.CategoriesRepo.getActiveByModule('destination').length, 2);
  // Facilities module remains untouched after syncing destination categories
  assert.equal(repoMod.CategoriesRepo.getByModule('facility').length, 14);

  // Sync destination with empty trekking_level (non-trekking category) must preserve "" instead of forcing default
  const syncedDests = repoMod.DestinationsRepo.syncFromBackend([
    {
      id: 'dest-kuliner-non-trek',
      name: 'Los Lambuang Bukittinggi',
      category_id: 'cat-kuliner',
      category: 'Kuliner',
      city_regency: 'Kota Bukittinggi',
      description: 'Sentra kuliner khas Minangkabau.',
      latitude: -0.305,
      longitude: 100.369,
      cover_image: 'https://example.com/kuliner.jpg',
      distance_km: 1,
      is_hidden_gem: false,
      opening_hours: '07:00 - 15:00 WIB',
      medan_indicator: {
        id: 'med-kuliner-non-trek',
        destination_id: 'dest-kuliner-non-trek',
        vehicle_access: 'Motor, Mobil Pribadi',
        trekking_level: '',
        facilities: 'Area Parkir, Toilet Bersih',
        facilities_list: ['Area Parkir', 'Toilet Bersih'],
        guide_need: 'Mandiri',
      },
    },
  ]);
  const nonTrekDest = syncedDests.find((d) => d.id === 'dest-kuliner-non-trek');
  assert.ok(nonTrekDest);
  assert.equal(nonTrekDest?.medan_indicator?.trekking_level, '');

  // Dead placeholder CDN icon URLs from backend seed must fallback to local verified assets
  assert.equal(
    destHelperMod.resolveSafeCategoryIconUrl(
      'https://cdn.wisgo.sumbarprov.go.id/icons/cat-religi.png',
      'Religi'
    ),
    '/assets/icons/ikon-peta/pin_religi.png'
  );
  assert.equal(destHelperMod.normalizeCellularSignal('Sinyal Lemah / Siap Luring'), 'Sinyal Lemah');
  assert.equal(destHelperMod.normalizeGuideNeed('Wajib Pemandu'), 'Wajib Pemandu Lokal');
  assert.deepEqual(
    destHelperMod.parseFacilitiesListFromText('Area Parkir, Toilet Bersih, Musholla'),
    ['Area Parkir', 'Toilet Bersih', 'Musholla']
  );
});
