// Model Data Lengkap Sumatera Barat (1:1 dengan `wisgo_interactive_3d_prototype (1).html`)
// Mencakup:
// - 4 Wilayah: Padang, Payakumbuh & 50 Kota, Bukittinggi & Agam, Daerah Terpencil
// - 4 Kategori Alam: Air Terjun, Gunung & Lembah, Pantai & Bahari, Nagari & Hutan Terpencil
// - Rincian Biaya Resmi Vertikal (`VerticalFeeItem`)
// - Tarif Kalkulator Simulasi (`CalcRates`)
// - Rincian Barometer Perda Vertikal (`TariffItem`)

import '../../../trip_planner/models/ground_condition_model.dart';

class VerticalFeeItem {
  final String label;
  final String sub;
  final String price;

  const VerticalFeeItem({
    required this.label,
    required this.sub,
    required this.price,
  });
}

class CalcRates {
  final int tiket;
  final int motor;
  final int mobil;

  const CalcRates({
    required this.tiket,
    required this.motor,
    required this.mobil,
  });
}

class TariffItem {
  final String cat; // 'TIKET' | 'PARKIR' | 'FASILITAS'
  final String name;
  final String note;
  final String official;
  final String fairMax;
  final String type;

  const TariffItem({
    required this.cat,
    required this.name,
    required this.note,
    required this.official,
    required this.fairMax,
    required this.type,
  });
}

class UserReview {
  final String id;
  final String author;
  final String authorBadge;
  final double rating;
  final String date;
  final String comment;
  final String? photoUrl;
  final String? realLocation;
  final List<String> tags;
  final int helpfulCount;
  final bool isHelpfulByMe;
  final bool isGpsVerified;
  final bool isImportant;
  final String? title;
  final List<String> photos;
  final String? avatarUrl;
  final int commentCount;

  const UserReview({
    this.id = '',
    required this.author,
    this.authorBadge = 'Wisatawan Terverifikasi',
    required this.rating,
    required this.date,
    required this.comment,
    this.photoUrl,
    this.realLocation,
    this.tags = const [],
    this.helpfulCount = 0,
    this.isHelpfulByMe = false,
    this.isGpsVerified = true,
    this.isImportant = false,
    this.title,
    this.photos = const [],
    this.avatarUrl,
    this.commentCount = 0,
  });

  List<String> get displayPhotos {
    if (photos.isNotEmpty) return photos;
    if (photoUrl != null && photoUrl!.trim().isNotEmpty) {
      return [photoUrl!.trim()];
    }
    return const [];
  }

  String get displayTitle {
    if (title != null && title!.trim().isNotEmpty) return title!.trim();
    if (rating >= 4.8) return 'Pemandangan & Suasana Sangat Memukau!';
    if (rating >= 4.0) return 'Sangat Direkomendasikan!';
    if (rating >= 3.0) return 'Cukup Menyenangkan & Asri';
    return 'Perlu Peningkatan Fasilitas';
  }

  UserReview copyWith({
    String? id,
    String? author,
    String? authorBadge,
    double? rating,
    String? date,
    String? comment,
    String? photoUrl,
    String? realLocation,
    List<String>? tags,
    bool? isGpsVerified,
    bool? isImportant,
    String? title,
    List<String>? photos,
    String? avatarUrl,
    int? helpfulCount,
    bool? isHelpfulByMe,
    int? commentCount,
  }) {
    return UserReview(
      id: id ?? this.id,
      author: author ?? this.author,
      authorBadge: authorBadge ?? this.authorBadge,
      rating: rating ?? this.rating,
      date: date ?? this.date,
      comment: comment ?? this.comment,
      photoUrl: photoUrl ?? this.photoUrl,
      realLocation: realLocation ?? this.realLocation,
      tags: tags ?? this.tags,
      isGpsVerified: isGpsVerified ?? this.isGpsVerified,
      isImportant: isImportant ?? this.isImportant,
      title: title ?? this.title,
      photos: photos ?? this.photos,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      helpfulCount: helpfulCount ?? this.helpfulCount,
      isHelpfulByMe: isHelpfulByMe ?? this.isHelpfulByMe,
      commentCount: commentCount ?? this.commentCount,
    );
  }

  factory UserReview.fromBackendJson(Map<String, dynamic> json) {
    final isGps = json['is_gps_verified'] == true;
    final rawTags = json['tags'];
    final parsedTags = rawTags is List
        ? rawTags.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
        : <String>[];
    final rawBadge = json['author_badge']?.toString().trim() ?? '';
    final rawPhoto = json['photo_url']?.toString().trim() ?? '';

    return UserReview(
      id: json['id']?.toString() ?? '',
      author: json['user_name']?.toString().trim().isNotEmpty == true
          ? json['user_name'].toString().trim()
          : 'Wisatawan WISGO',
      authorBadge: rawBadge.isNotEmpty
          ? rawBadge
          : (isGps ? 'Terverifikasi GPS' : 'Wisatawan WISGO'),
      rating: (json['rating'] is num) ? (json['rating'] as num).toDouble() : 5.0,
      date: formatReviewTimeAgo(json['created_at']?.toString()),
      comment: json['review_comment']?.toString() ?? '',
      photoUrl: rawPhoto.isNotEmpty ? rawPhoto : null,
      photos: rawPhoto.isNotEmpty ? [rawPhoto] : const [],
      realLocation: isGps ? 'Terverifikasi Check-In GPS' : null,
      tags: parsedTags,
      helpfulCount: (json['helpful_count'] is num) ? (json['helpful_count'] as num).toInt() : 0,
      commentCount: (json['comment_count'] is num) ? (json['comment_count'] as num).toInt() : 0,
      isHelpfulByMe: false,
      isGpsVerified: isGps,
      isImportant: json['is_important'] == true,
    );
  }
}

/// Model komentar balasan pada ulasan destinasi (BE-2: review_comments)
class ReviewCommentItem {
  final String id;
  final String reviewId;
  final String userId;
  final String userName;
  final String userRole;
  final String content;
  final String createdAtRaw;
  final String timeAgo;

  const ReviewCommentItem({
    required this.id,
    required this.reviewId,
    required this.userId,
    required this.userName,
    required this.userRole,
    required this.content,
    required this.createdAtRaw,
    required this.timeAgo,
  });

  factory ReviewCommentItem.fromJson(Map<String, dynamic> json) {
    final rawCreated = json['created_at']?.toString() ?? '';
    final rawName = json['user_name']?.toString().trim() ?? '';
    final rawRole = json['user_role']?.toString().trim() ?? '';
    return ReviewCommentItem(
      id: json['id']?.toString() ?? '',
      reviewId: json['review_id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      userName: rawName.isNotEmpty ? rawName : 'Wisatawan WISGO',
      userRole: rawRole.isNotEmpty ? rawRole : 'tourist',
      content: json['content']?.toString() ?? '',
      createdAtRaw: rawCreated,
      timeAgo: formatReviewTimeAgo(rawCreated),
    );
  }
}

class DenahPoint {
  final String category; // 'PARKIR' | 'UMKM' | 'TOILET' | 'MUSHOLLA' | 'LOKET'
  final String title;
  final String description;
  final double x; // Percent 0-100
  final double y; // Percent 0-100

  const DenahPoint({
    required this.category,
    required this.title,
    required this.description,
    required this.x,
    required this.y,
  });
}

class SavedDestinationModel {
  final String id;
  final int baroIndex;
  final String region;
  final String subRegion;
  final String natureType;
  final String categoryTag;
  final String title;
  final String distance;
  final double distanceKm;
  final String duration;
  final String terrainNote;
  final String imageUrl;
  final String perdaRef;
  final double rating;
  final int reviewsCount;
  final List<String> facilities;
  final List<UserReview> reviews;
  final List<DenahPoint> denahPoints;
  final List<VerticalFeeItem> verticalFees;
  final CalcRates calcRates;
  final List<TariffItem> tariffs;
  final DateTime? verifiedAt;
  final bool isNew;
  final String? backendId;
  final double? latitude;
  final double? longitude;
  final String verificationStatus;
  final String adminNotes;
  final String contributorName;
  final String takenBy;
  final String? proposerName;
  final String province;
  final bool isNewDestination;
  final String? approvedAtLabel;
  final String description;
  final String vehicleAccess;
  final String trekkingLevel;
  final String cellularSignal;
  final String guideNeed;
  final List<String> tips;

  const SavedDestinationModel({
    required this.id,
    required this.baroIndex,
    required this.region,
    required this.subRegion,
    required this.natureType,
    required this.categoryTag,
    required this.title,
    required this.distance,
    required this.distanceKm,
    required this.duration,
    required this.terrainNote,
    required this.imageUrl,
    required this.perdaRef,
    required this.rating,
    required this.reviewsCount,
    required this.facilities,
    required this.reviews,
    required this.denahPoints,
    required this.verticalFees,
    required this.calcRates,
    required this.tariffs,
    this.verifiedAt,
    this.isNew = false,
    this.backendId,
    this.latitude,
    this.longitude,
    this.verificationStatus = 'verified',
    this.adminNotes = '',
    this.contributorName = '',
    this.takenBy = '',
    this.proposerName,
    this.province = 'Sumatera Barat',
    this.isNewDestination = false,
    this.approvedAtLabel,
    this.description = '',
    this.vehicleAccess = '',
    this.trekkingLevel = '',
    this.cellularSignal = '',
    this.guideNeed = '',
    this.tips = const [],
  });

  String get resolvedProposerName {
    if (proposerName != null && proposerName!.trim().isNotEmpty) {
      return proposerName!.trim();
    }
    const defaultCredits = <String, String>{
      'lubuk-hitam-padang': 'Rahmat Hidayat',
      'lembah-harau': 'Rian Pratama',
      'jam-gadang-ngarai': 'Dinda Maharani',
      'nyarai-terpencil': 'Ritno Kurniawan',
      'danau-maninjau-lawang': 'Fandi Kurniawan',
      'istano-pagaruyung': 'Siti Rahma',
      'kawasan-mandeh': 'Hendra Saputra',
      'danau-singkarak': 'Nur Aisyah',
      'nagari-pariangan': 'Aulia Rahman',
      'jembatan-akar': 'Fajar Pratama',
    };
    return defaultCredits[id] ??
        (reviews.isNotEmpty ? reviews.first.author : 'Komunitas WISGO');
  }

  String get shortLabel =>
      '${region.split(' ').first} • ${title.split('&').first.trim()}';

  static String _formatRupiah(int amount) {
    if (amount <= 0) return 'Gratis';
    final str = amount.toString();
    final buf = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) buf.write('.');
      buf.write(str[i]);
    }
    return 'Rp $buf';
  }

  static String _mapRegion(String cityRegency) {
    final c = cityRegency.toLowerCase();
    if (c.contains('kota padang') || (c.contains('padang') && !c.contains('pariaman') && !c.contains('panjang'))) {
      return 'Padang';
    }
    if (c.contains('lima puluh kota') || c.contains('50 kota') || c.contains('payakumbuh')) {
      return 'Payakumbuh & 50 Kota';
    }
    if (c.contains('bukittinggi') || c.contains('agam')) {
      return 'Bukittinggi & Agam';
    }
    return 'Daerah Terpencil';
  }

  static String _mapNatureType(String category, String name) {
    final text = '$category $name'.toLowerCase();
    if (text.contains('air terjun') || text.contains('nyarai') || text.contains('lembah anai')) {
      return 'Air Terjun';
    }
    if (text.contains('pantai') || text.contains('bahari') || text.contains('pulau') || text.contains('mandeh')) {
      return 'Pantai & Bahari';
    }
    if (text.contains('gunung') ||
        text.contains('lembah') ||
        text.contains('ngarai') ||
        text.contains('puncak') ||
        text.contains('danau') ||
        text.contains('tebing') ||
        text.contains('kebun teh')) {
      return 'Gunung & Lembah';
    }
    return 'Nagari & Hutan Terpencil';
  }

  static String _fallbackImageForType(String natureType) {
    switch (natureType) {
      case 'Air Terjun':
        return 'https://images.unsplash.com/photo-1432405972618-c60b0225b8f9?auto=format&fit=crop&w=900&q=80';
      case 'Pantai & Bahari':
        return 'https://images.unsplash.com/photo-1507525428034-b723cf961d3e?auto=format&fit=crop&w=900&q=80';
      case 'Gunung & Lembah':
        return 'https://images.unsplash.com/photo-1464822759023-fed622ff2c3b?auto=format&fit=crop&w=900&q=80';
      default:
        return 'https://images.unsplash.com/photo-1506744038136-46273834b3fb?auto=format&fit=crop&w=900&q=80';
    }
  }

  static SavedDestinationModel? _findLocalMatch(String id, String slug, String name) {
    final normId = id.toLowerCase();
    final normSlug = slug.toLowerCase();
    final normName = name.toLowerCase();
    for (final local in kAllSumbarDestinations) {
      final lid = local.id.toLowerCase();
      final ltitle = local.title.toLowerCase();
      if (lid == normId || (normSlug.isNotEmpty && (lid == normSlug || normSlug.contains(lid) || lid.contains(normSlug)))) {
        return local;
      }
      final firstWord = ltitle.split(' ').firstWhere((w) => w.length > 4, orElse: () => '');
      if (firstWord.isNotEmpty && normName.contains(firstWord) && ltitle.contains(firstWord)) {
        if (normName.contains('harau') && ltitle.contains('harau')) return local;
        if (normName.contains('jam gadang') && ltitle.contains('jam gadang')) return local;
        if (normName.contains('mandeh') && ltitle.contains('mandeh')) return local;
        if (normName.contains('pagaruyung') && ltitle.contains('pagaruyung')) return local;
        if (normName.contains('maninjau') && ltitle.contains('maninjau')) return local;
        if (normName.contains('pariangan') && ltitle.contains('pariangan')) return local;
        if (normName.contains('nyarai') && ltitle.contains('nyarai')) return local;
        if (normName.contains('taram') && ltitle.contains('taram')) return local;
      }
    }
    return null;
  }

  /// Konversi JSON destinasi langsung dari Backend Go (`GET /api/v1/destinations`)
  /// ke model kartu `SavedDestinationModel` dengan pengayaan aset luring bila tersedia.
  factory SavedDestinationModel.fromBackendJson(
    Map<String, dynamic> json, {
    int baroIndex = 0,
  }) {
    final rawId = (json['id'] ?? '').toString();
    final rawSlug = (json['slug'] ?? '').toString();
    final name = (json['name'] ?? 'Destinasi Sumatera Barat').toString();
    final cityRegency = (json['city_regency'] ?? 'Sumatera Barat').toString();
    final category = (json['category'] ?? 'Alam').toString();
    final description = (json['description'] ?? '').toString();
    final coverImage = (json['cover_image'] ?? '').toString().trim();

    final local = _findLocalMatch(rawId, rawSlug, name);
    final resolvedId = local?.id ?? (rawSlug.isNotEmpty ? rawSlug : (rawId.isNotEmpty ? rawId : 'dest-$baroIndex'));
    final region = local?.region ?? _mapRegion(cityRegency);
    final natureType = local?.natureType ?? _mapNatureType(category, name);

    final distKm = (json['distance_km'] as num?)?.toDouble() ?? local?.distanceKm ?? 50.0;
    final distLabel = distKm > 0
        ? '${distKm.toStringAsFixed(distKm.truncateToDouble() == distKm ? 0 : 1)} km dari Pusat Padang'
        : (local?.distance ?? 'Sumatera Barat');

    final travelMin = (json['travel_time_min'] as num?)?.round() ?? 0;
    String durationLabel = local?.duration ?? '1 - 2 jam berkendara';
    if (travelMin > 0) {
      final h = travelMin ~/ 60;
      final m = travelMin % 60;
      durationLabel = h > 0
          ? (m > 0 ? '$h jam $m mnt berkendara' : '$h jam berkendara')
          : '$m mnt berkendara';
    }

    final medan = json['medan_indicator'] is Map<String, dynamic>
        ? json['medan_indicator'] as Map<String, dynamic>
        : null;
    final vehicleAccess = (medan?['vehicle_access'] ??
            json['vehicle_access'] ??
            '')
        .toString()
        .trim();
    final trekkingLevel = (medan?['trekking_level'] ??
            json['trekking_level'] ??
            '')
        .toString()
        .trim();
    final signalInfo = (medan?['cellular_signal'] ??
            json['cellular_signal'] ??
            '')
        .toString()
        .trim();
    final guideNeed = (medan?['guide_need'] ??
            json['guide_need'] ??
            '')
        .toString()
        .trim();
    final medanTerrainNote = (medan?['terrain_note'] ?? '').toString().trim();
    final terrainNote = medanTerrainNote.isNotEmpty
        ? medanTerrainNote
        : (vehicleAccess.isNotEmpty
            ? (signalInfo.isNotEmpty
                ? '$vehicleAccess • Sinyal: $signalInfo'
                : vehicleAccess)
            : (local?.terrainNote ?? ''));

    final List<String> backendFacilitiesList = <String>[];
    final rawFacilitiesListJson =
        medan?['facilities_list'] ?? json['facilities_list'];
    if (rawFacilitiesListJson is List) {
      for (final item in rawFacilitiesListJson) {
        final text = item.toString().trim();
        if (text.isNotEmpty && !backendFacilitiesList.contains(text)) {
          backendFacilitiesList.add(text);
        }
      }
    }
    final rawFacilities = (medan?['facilities'] ?? '').toString().trim();
    if (backendFacilitiesList.isEmpty && rawFacilities.isNotEmpty) {
      for (final item in rawFacilities.split(RegExp(r'[,&•]'))) {
        final text = item.trim();
        if (text.isNotEmpty && !backendFacilitiesList.contains(text)) {
          backendFacilitiesList.add(text);
        }
      }
    }
    final List<String> facilities = backendFacilitiesList.isNotEmpty
        ? backendFacilitiesList
        : (local != null && local.facilities.isNotEmpty
            ? local.facilities
            : const <String>[]);

    final List<String> parsedTips = <String>[];
    final rawTipsJson = json['tips'];
    if (rawTipsJson is List) {
      for (final item in rawTipsJson) {
        if (item is Map<String, dynamic>) {
          final content =
              (item['content'] ?? item['title'] ?? '').toString().trim();
          if (content.isNotEmpty && !parsedTips.contains(content)) {
            parsedTips.add(content);
          }
        } else if (item is String && item.trim().isNotEmpty) {
          final content = item.trim();
          if (!parsedTips.contains(content)) {
            parsedTips.add(content);
          }
        }
      }
    }
    for (final extraKey in const ['tips_menjaga', 'tips_adat']) {
      final rawVal = (json[extraKey] ?? '').toString().trim();
      if (rawVal.isNotEmpty && !parsedTips.contains(rawVal)) {
        parsedTips.add(rawVal);
      }
    }

    final rawRating = (json['rating'] as num?)?.toDouble() ??
        (json['avg_rating'] as num?)?.toDouble();
    final rawReviewsCount = (json['reviews_count'] as num?)?.toInt() ??
        (json['total_reviews'] as num?)?.toInt();
    // Backend menyuntikkan placeholder default (rating=4.9, reviews_count=185
    // + 2 ulasan template rev-<id>-01/02) pada destinasi baru yang sebenarnya
    // belum memiliki ulasan nyata di /reviews.
    final isBackendDefaultPlaceholder = local == null &&
        rawReviewsCount == 185 &&
        rawRating != null &&
        (rawRating - 4.9).abs() < 0.01;
    final resolvedReviewsCount = isBackendDefaultPlaceholder
        ? 0
        : (rawReviewsCount ?? (local?.reviewsCount ?? 0));
    final resolvedRating = (isBackendDefaultPlaceholder || resolvedReviewsCount <= 0)
        ? 0.0
        : (rawRating ?? (local?.rating ?? 0.0));

    // Parse tarif resmi langsung dari database (official_tariffs)
    final rawTariffs = json['tariffs'] is List ? json['tariffs'] as List<dynamic> : const <dynamic>[];
    final parsedTariffs = <TariffItem>[];
    final parsedVerticalFees = <VerticalFeeItem>[];
    int tiketRate = (json['estimated_cost'] as num?)?.round() ?? local?.calcRates.tiket ?? 10000;
    int motorRate = local?.calcRates.motor ?? 3000;
    int mobilRate = local?.calcRates.mobil ?? 5000;
    String perdaRef = local?.perdaRef ?? 'Perda Pariwisata Provinsi Sumatera Barat';

    for (final t in rawTariffs) {
      if (t is! Map<String, dynamic>) continue;
      final itemName = (t['item_name'] ?? 'Retribusi Resmi').toString();
      final price = (t['price'] as num?)?.round() ?? 0;
      final unit = (t['unit'] ?? 'per orang').toString();
      final regRef = (t['regulation_ref'] ?? '').toString();
      final catRaw = (t['category'] ?? t['category_id'] ?? '').toString().toLowerCase();

      if (regRef.isNotEmpty && perdaRef == (local?.perdaRef ?? 'Perda Pariwisata Provinsi Sumatera Barat')) {
        perdaRef = regRef;
      }

      String cat = 'FASILITAS';
      if (catRaw.contains('tiket') || itemName.toLowerCase().contains('tiket') || itemName.toLowerCase().contains('retribusi')) {
        cat = 'TIKET';
        tiketRate = price;
      } else if (catRaw.contains('parkir') || itemName.toLowerCase().contains('parkir')) {
        cat = 'PARKIR';
        if (itemName.toLowerCase().contains('motor')) motorRate = price;
        if (itemName.toLowerCase().contains('mobil')) mobilRate = price;
      }

      final priceStr = _formatRupiah(price);
      parsedTariffs.add(
        TariffItem(
          cat: cat,
          name: itemName,
          note: regRef.isNotEmpty ? regRef : 'Tarif Resmi Pemerintah Daerah',
          official: price > 0 ? '$priceStr / $unit' : 'Gratis',
          fairMax: priceStr,
          type: 'Perda Resmi',
        ),
      );
      parsedVerticalFees.add(
        VerticalFeeItem(
          label: itemName,
          sub: '$unit${regRef.isNotEmpty ? ' • $regRef' : ''}',
          price: priceStr,
        ),
      );
    }

    final rawVerifiedAt = json['verified_at']?.toString().trim();
    final parsedVerifiedAt = (rawVerifiedAt != null && rawVerifiedAt.isNotEmpty)
        ? DateTime.tryParse(rawVerifiedAt)
        : null;
    final parsedIsNew = json['is_new'] == true;
    final trimmedBackendId = rawId.trim().isNotEmpty ? rawId.trim() : null;
    final rawLat = (json['latitude'] as num?)?.toDouble();
    final rawLng = (json['longitude'] as num?)?.toDouble();
    final rawVerificationStatus =
        (json['verification_status'] ?? 'verified').toString().trim();
    final verificationStatus =
        rawVerificationStatus.isNotEmpty ? rawVerificationStatus : 'verified';
    final adminNotes = (json['admin_notes'] ?? '').toString().trim();
    final contributorName =
        (json['contributor_name'] ?? json['contributor'] ?? '').toString().trim();
    final takenBy = (json['taken_by'] ?? '').toString().trim();
    final hasValidCoords = rawLat != null &&
        rawLng != null &&
        rawLat.isFinite &&
        rawLng.isFinite &&
        rawLat >= -90 &&
        rawLat <= 90 &&
        rawLng >= -180 &&
        rawLng <= 180 &&
        !(rawLat == 0 && rawLng == 0);

    return SavedDestinationModel(
      id: resolvedId,
      baroIndex: baroIndex,
      region: region,
      subRegion: cityRegency,
      natureType: natureType,
      categoryTag: '$cityRegency • $category',
      title: name,
      distance: distLabel,
      distanceKm: distKm,
      duration: durationLabel,
      terrainNote: terrainNote,
      imageUrl: coverImage.isNotEmpty
          ? coverImage
          : (local?.imageUrl ?? _fallbackImageForType(natureType)),
      perdaRef: perdaRef,
      rating: resolvedRating,
      reviewsCount: resolvedReviewsCount,
      facilities: facilities,
      reviews: local?.reviews ?? const [],
      denahPoints: local?.denahPoints ??
          const [
            DenahPoint(
              category: 'PARKIR',
              title: 'Area Parkir Resmi',
              description: 'Kantong parkir terverifikasi Pokdarwis setempat',
              x: 24,
              y: 78,
            ),
            DenahPoint(
              category: 'LOKET',
              title: 'Loket Retribusi Resmi',
              description: 'Pintu masuk resmi dengan tarif transparan Perda',
              x: 45,
              y: 60,
            ),
          ],
      verticalFees: parsedVerticalFees.isNotEmpty
          ? parsedVerticalFees
          : (local?.verticalFees ?? const []),
      calcRates: CalcRates(tiket: tiketRate, motor: motorRate, mobil: mobilRate),
      tariffs: parsedTariffs.isNotEmpty
          ? parsedTariffs
          : (local?.tariffs ?? const []),
      verifiedAt: parsedVerifiedAt,
      isNew: parsedIsNew,
      backendId: trimmedBackendId,
      latitude: hasValidCoords ? rawLat : local?.latitude,
      longitude: hasValidCoords ? rawLng : local?.longitude,
      verificationStatus: verificationStatus,
      adminNotes: adminNotes,
      contributorName: contributorName,
      takenBy: takenBy,
      description: description.trim(),
      vehicleAccess: vehicleAccess,
      trekkingLevel: trekkingLevel,
      cellularSignal: signalInfo,
      guideNeed: guideNeed,
      tips: parsedTips,
    );
  }

  /// Mengubah respon list JSON dari API menjadi katalog destinasi.
  /// Mengembalikan `kAllSumbarDestinations` jika data API kosong.
  static List<SavedDestinationModel> fromBackendList(List<dynamic> rawList) {
    final parsed = <SavedDestinationModel>[];
    for (int i = 0; i < rawList.length; i++) {
      final item = rawList[i];
      if (item is Map<String, dynamic>) {
        parsed.add(SavedDestinationModel.fromBackendJson(item, baroIndex: i));
      }
    }
    if (parsed.isEmpty) {
      return List<SavedDestinationModel>.from(kAllSumbarDestinations);
    }
    return parsed;
  }
}

/// 4 ID Destinasi Default yang Tersimpan di Memori Perangkat
const List<String> kDefaultSavedIds = [
  'lubuk-hitam-padang',
  'lembah-harau',
  'jam-gadang-ngarai',
  'nyarai-terpencil',
];

/// Katalog Lengkap 8 Destinasi Sumatera Barat (1:1 dari `wisgo_interactive_3d_prototype (1).html`)
const List<SavedDestinationModel> kAllSumbarDestinations = [
  SavedDestinationModel(
    id: 'lubuk-hitam-padang',
    baroIndex: 0,
    region: 'Padang',
    subRegion: 'Kec. Bungus Teluk Kabung, Kota Padang',
    natureType: 'Air Terjun',
    categoryTag: 'Padang • Air Terjun 3 Tingkat',
    title: 'Air Terjun Lubuk Hitam (Cindakir) 3 Tingkat',
    distance: '24 km dari Pusat Padang',
    distanceKm: 24.0,
    duration: '45 mnt berkendara + 40 mnt trekking',
    terrainNote:
        'Akses jalan raya Padang–Painan lanjut jalan kaki menyusuri kebun cengkeh & hutan.',
    imageUrl:
        'https://images.unsplash.com/photo-1432405972618-c60b0225b8f9?auto=format&fit=crop&w=900&q=80',
    perdaRef: 'Retribusi Pokdarwis Bungus & Perda Kota Padang',
    rating: 4.8,
    reviewsCount: 142,
    facilities: [
      'Tempat Parkir Warga',
      'Warung UMKM Makanan',
      'Toilet & Kamar Bilas',
      'Musholla Nagari',
      'Jalur Trekking Hutan',
    ],
    reviews: [
      UserReview(
        author: 'Rahmat Hidayat',
        rating: 5.0,
        date: '2 hari lalu',
        comment:
            'Air terjun 3 tingkat sangat asri dan sejuk. Parkir motor resmi 5 ribu aman dijaga warga pemuda setempat.',
        photoUrl:
            'https://images.unsplash.com/photo-1546776310-eef45dd6d63c?auto=format&fit=crop&w=600&q=80',
        realLocation: 'GPS Terverifikasi: -0.9982, 100.4321 • Spot Tingkat 2 (< 100m)',
        isGpsVerified: true,
      ),
      UserReview(
        author: 'Nurul Aisyah',
        rating: 5.0,
        date: '1 minggu lalu',
        comment:
            'Warung UMKM dekat pos 1 menyajikan goreng pisang dan kopi hangat dengan harga wajar tanpa getok.',
        photoUrl:
            'https://images.unsplash.com/photo-1518457607834-6e8d80c183c5?auto=format&fit=crop&w=600&q=80',
        realLocation: 'GPS Terverifikasi: -0.9985, 100.4325 • Pos Retribusi 1',
        isGpsVerified: true,
      ),
      UserReview(
        author: 'Fajar Pratama',
        rating: 4.0,
        date: '2 minggu lalu',
        comment:
            'Tersedia toilet dan bilas air bersih setelah bermain air. Sangat membantu melihat denah lokasi sebelum naik.',
        photoUrl:
            'https://images.unsplash.com/photo-1506744038136-46273834b3fb?auto=format&fit=crop&w=600&q=80',
        realLocation: 'GPS Terverifikasi: -0.9980, 100.4318 • Gazebo Bilas Air',
        isGpsVerified: true,
      ),
    ],
    denahPoints: [
      DenahPoint(
        category: 'PARKIR',
        title: 'Area Parkir Motor & Mobil',
        description: 'Halaman pos warga di awal jalur gerbang masuk Cindakir',
        x: 20,
        y: 80,
      ),
      DenahPoint(
        category: 'LOKET',
        title: 'Pos Registrasi & Tiket',
        description: 'Loket resmi Pokdarwis Bungus, tiket Rp 10.000/orang',
        x: 35,
        y: 65,
      ),
      DenahPoint(
        category: 'UMKM',
        title: 'Warung UMKM Makanan Minang',
        description: 'Kuliner lokal: gorengan, mie rebus, kelapa muda & kopi',
        x: 48,
        y: 60,
      ),
      DenahPoint(
        category: 'TOILET',
        title: 'Toilet & Kamar Bilas',
        description: '2 bilik toilet bersih dengan sumber air pegunungan jernih',
        x: 42,
        y: 50,
      ),
      DenahPoint(
        category: 'MUSHOLLA',
        title: 'Musholla Pos Istirahat',
        description: 'Tempat ibadah nyaman lengkap sarung dan sajadah',
        x: 60,
        y: 45,
      ),
    ],
    verticalFees: [
      VerticalFeeItem(
        label: 'Tiket Masuk Kawasan & Pos Registrasi',
        sub: 'Per orang dewasa (akses 3 tingkatan)',
        price: 'Rp 10.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Motor (Roda 2)',
        sub: 'Area parkir warga di gerbang awal jalur',
        price: 'Rp 5.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Mobil (Roda 4)',
        sub: 'Halaman parkir pos pemuda setempat',
        price: 'Rp 10.000',
      ),
      VerticalFeeItem(
        label: 'Jasa Pemandu Jalur Tingkat 3 (Opsional)',
        sub: '1 pemandu lokal untuk 1–5 pengunjung',
        price: 'Rp 50.000',
      ),
    ],
    calcRates: CalcRates(tiket: 10000, motor: 5000, mobil: 10000),
    tariffs: [
      TariffItem(
        cat: 'TIKET',
        name: 'Tiket Masuk & Pos Registrasi Pendaki Air Terjun',
        note: 'Berlaku untuk Tingkat 1, 2, dan 3',
        official: 'Rp 10.000 / org',
        fairMax: 'Rp 10.000',
        type: 'Resmi Pokdarwis',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Retribusi Parkir Motor (Titik Awal Trekking)',
        note: 'Dijaga sampai sore hari',
        official: 'Rp 5.000 / unit',
        fairMax: 'Rp 5.000',
        type: 'Karcis Pos',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Retribusi Parkir Mobil Pribadi',
        note: 'Area parkir tepi jalan Cindakir',
        official: 'Rp 10.000 / unit',
        fairMax: 'Rp 10.000',
        type: 'Karcis Pos',
      ),
      TariffItem(
        cat: 'FASILITAS',
        name: 'Sewa Pondok / Tempat Istirahat Pos 1',
        note: 'Dikelola warga sekitar',
        official: 'Rp 15.000',
        fairMax: 'Rp 20.000',
        type: 'Batas Wajar',
      ),
      TariffItem(
        cat: 'FASILITAS',
        name: 'Pemandu Lokal Jalur Tebing Tingkat 3',
        note: 'Disarankan saat musim hujan',
        official: 'Rp 50.000 / grup',
        fairMax: 'Rp 75.000',
        type: 'Kesepakatan',
      ),
    ],
  ),
  SavedDestinationModel(
    id: 'gunung-padang',
    baroIndex: 1,
    region: 'Padang',
    subRegion: 'Kec. Padang Selatan, Kota Padang',
    natureType: 'Gunung & Lembah',
    categoryTag: 'Padang • Gunung & Puncak Laut',
    title: 'Taman Siti Nurbaya & Puncak Gunung Padang',
    distance: '4 km dari Pasar Raya Padang',
    distanceKm: 4.0,
    duration: '15 mnt berkendara + 20 mnt jalur tangga',
    terrainNote:
        'Melewati Jembatan Siti Nurbaya, tersedia jalur tangga beton rapi hingga ke puncak panorama Samudra Hindia.',
    imageUrl:
        'https://images.unsplash.com/photo-1506744038136-46273834b3fb?auto=format&fit=crop&w=900&q=80',
    perdaRef: 'Perda Kota Padang • Dinas Pariwisata Kota Padang',
    rating: 4.9,
    reviewsCount: 286,
    facilities: [
      'Tempat Parkir Dishub',
      'Pusat Kuliner UMKM Jembatan',
      'Toilet Bersih Pos Atas',
      'Musholla Kaki Bukit',
      'Gardu Pandang Laut',
    ],
    reviews: [
      UserReview(
        author: 'Dian Permana',
        rating: 5.0,
        date: 'Kemarin',
        comment:
            'Sangat dekat dari pusat kota! Pemandangan matahari terbenam ke Samudra Hindia spektakuler. Parkir resmi Rp 2.000 ada karcis.',
      ),
      UserReview(
        author: 'Maya Sari',
        rating: 5.0,
        date: '4 hari lalu',
        comment:
            'Di puncak ada warung UMKM jual es kelapa muda dan pisang bakar keju. Tempat duduk gratis jika memesan minuman.',
      ),
    ],
    denahPoints: [
      DenahPoint(
        category: 'PARKIR',
        title: 'Area Parkir Kaki Bukit (Dishub)',
        description: 'Karcis resmi Dishub Padang: Motor Rp 2.000, Mobil Rp 5.000',
        x: 18,
        y: 82,
      ),
      DenahPoint(
        category: 'LOKET',
        title: 'Loket Tiket Gerbang Tangga',
        description: 'Tiket masuk resmi Dinas Pariwisata Rp 5.000/orang',
        x: 32,
        y: 70,
      ),
      DenahPoint(
        category: 'UMKM',
        title: 'Sentra UMKM Kuliner Siti Nurbaya',
        description: 'Warung aneka minuman segar, sate lokan, dan camilan lokal',
        x: 52,
        y: 42,
      ),
      DenahPoint(
        category: 'TOILET',
        title: 'Toilet Bersih Pengunjung',
        description: 'Fasilitas umum di pos pemberhentian tangga ke-2',
        x: 40,
        y: 52,
      ),
      DenahPoint(
        category: 'MUSHOLLA',
        title: 'Musholla Kaki Bukit',
        description: 'Musholla bersih sebelum mendaki tangga',
        x: 25,
        y: 78,
      ),
    ],
    verticalFees: [
      VerticalFeeItem(
        label: 'Tiket Masuk Kawasan Gunung Padang',
        sub: 'Karcis resmi Dinas Pariwisata per orang',
        price: 'Rp 5.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Motor (Roda 2)',
        sub: 'Area parkir kaki bukit / gerbang loket',
        price: 'Rp 2.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Mobil (Roda 4)',
        sub: 'Tarif resmi Dishub Kota Padang',
        price: 'Rp 5.000',
      ),
      VerticalFeeItem(
        label: 'Sewa Kursi & Meja Panorama Puncak',
        sub: 'Gratis jika memesan minuman standar warung',
        price: 'Rp 0 - Rp 10.000',
      ),
    ],
    calcRates: CalcRates(tiket: 5000, motor: 2000, mobil: 5000),
    tariffs: [
      TariffItem(
        cat: 'TIKET',
        name: 'Tiket Masuk Dewasa & Umum',
        note: 'Termasuk akses benteng Jepang & makam Siti Nurbaya',
        official: 'Rp 5.000 / org',
        fairMax: 'Rp 5.000',
        type: 'Perda Padang',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Retribusi Parkir Motor Resmi',
        note: 'Sesuai Perda Dishub Kota Padang',
        official: 'Rp 2.000 / unit',
        fairMax: 'Rp 3.000',
        type: 'Perda Dishub',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Retribusi Parkir Mobil Pribadi',
        note: 'Sesuai Perda Dishub Kota Padang',
        official: 'Rp 5.000 / unit',
        fairMax: 'Rp 5.000',
        type: 'Perda Dishub',
      ),
      TariffItem(
        cat: 'FASILITAS',
        name: 'Jasa Senter & Pemandu Celah Batu Makam',
        note: 'Opsional, tidak wajib diambil',
        official: 'Rp 10.000',
        fairMax: 'Rp 15.000',
        type: 'Sukarela',
      ),
    ],
  ),
  SavedDestinationModel(
    id: 'lembah-harau',
    baroIndex: 2,
    region: 'Payakumbuh & 50 Kota',
    subRegion: 'Kec. Harau, Dekat Payakumbuh',
    natureType: 'Air Terjun',
    categoryTag: 'Payakumbuh • Lembah & Air Terjun',
    title: 'Lembah Harau & Air Terjun Sarasah Bunta',
    distance: '14 km dari Pusat Kota Payakumbuh',
    distanceKm: 14.0,
    duration: '25 mnt dari Payakumbuh (3 jam dari Padang)',
    terrainNote:
        'Jalan aspal datar di antara tebing granit curam, sangat ramah keluarga, anak-anak, dan lansia.',
    imageUrl:
        'https://images.unsplash.com/photo-1518709268805-4e9042af9f23?auto=format&fit=crop&w=900&q=80',
    perdaRef: 'Perda Kab. Lima Puluh Kota • Retribusi Daerah',
    rating: 4.9,
    reviewsCount: 310,
    facilities: [
      'Tempat Parkir Luas Tepi Tebing',
      'Sentra UMKM Makanan & Galamai',
      'Toilet & Kamar Ganti',
      'Musholla Harau Asri',
      'Gazebo Lesehan Tepi Aliran Air',
    ],
    reviews: [
      UserReview(
        author: 'Hendri Saputra',
        rating: 5.0,
        date: 'Kemarin',
        comment:
            'Tebing granitnya luar biasa megah. Denah lokasinya sangat akurat menunjukkan posisi warung UMKM dan toilet bersih di dekat kolam.',
      ),
      UserReview(
        author: 'Siti Aminah',
        rating: 5.0,
        date: '3 hari lalu',
        comment:
            'Harga makanan di warung warga sangat terjangkau, ada galamai asli Harau. Parkir mobil Rp 5.000 diberi karcis resmi.',
      ),
    ],
    denahPoints: [
      DenahPoint(
        category: 'PARKIR',
        title: 'Area Parkir Resmi Sarasah Bunta',
        description: 'Parkir mobil & bus keluarga tepi tebing granit',
        x: 15,
        y: 75,
      ),
      DenahPoint(
        category: 'LOKET',
        title: 'Loket Tiket Gerbang Harau',
        description: 'Karcis resmi Perda Lima Puluh Kota Rp 10.000/orang',
        x: 28,
        y: 68,
      ),
      DenahPoint(
        category: 'UMKM',
        title: 'Deretan Warung UMKM Harau',
        description: 'Kuliner Minang: Nasi ramas, kelapa muda, dan oleh-oleh galamai',
        x: 45,
        y: 55,
      ),
      DenahPoint(
        category: 'TOILET',
        title: 'Toilet & Kamar Bilas Wisata',
        description: 'Toilet bersih terawat dekat kolam pemandian air terjun',
        x: 58,
        y: 48,
      ),
      DenahPoint(
        category: 'MUSHOLLA',
        title: 'Musholla Harau Indah',
        description: 'Musholla sejuk dengan suara gemuruh air terjun alami',
        x: 70,
        y: 40,
      ),
    ],
    verticalFees: [
      VerticalFeeItem(
        label: 'Tiket Masuk Gerbang Utama Lembah Harau',
        sub: 'Akses seluruh titik air terjun Sarasah & Aka Barayun',
        price: 'Rp 10.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Motor (Roda 2)',
        sub: 'Area parkir resmi tepi kolam air terjun',
        price: 'Rp 3.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Mobil (Roda 4)',
        sub: 'Wajib menerima karcis parkir resmi daerah',
        price: 'Rp 5.000',
      ),
      VerticalFeeItem(
        label: 'Sewa Gazebo / Pondok Lesehan Keluarga',
        sub: 'Durasi sewa 3 jam di tepi aliran air terjun',
        price: 'Rp 25.000',
      ),
    ],
    calcRates: CalcRates(tiket: 10000, motor: 3000, mobil: 5000),
    tariffs: [
      TariffItem(
        cat: 'TIKET',
        name: 'Tiket Masuk Gerbang Utama Lembah Harau',
        note: 'Berlaku untuk seluruh air terjun utama',
        official: 'Rp 10.000 / org',
        fairMax: 'Rp 10.000',
        type: 'Tetap Perda',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Retribusi Parkir Motor (Per Titik Air Terjun)',
        note: 'Area parkir Sarasah Bunta / Aka Barayun',
        official: 'Rp 3.000 / unit',
        fairMax: 'Rp 3.000',
        type: 'Perda',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Retribusi Parkir Mobil Pribadi',
        note: 'Wajib meminta karcis retribusi',
        official: 'Rp 5.000 / unit',
        fairMax: 'Rp 5.000',
        type: 'Perda',
      ),
      TariffItem(
        cat: 'FASILITAS',
        name: 'Sewa Gazebo / Pondok Lesehan Tepi Air',
        note: 'Durasi sewa 3 jam untuk keluarga',
        official: 'Rp 25.000 / unit',
        fairMax: 'Rp 35.000',
        type: 'Batas Wajar',
      ),
      TariffItem(
        cat: 'FASILITAS',
        name: 'Sewa Tikar Piknik Lipat',
        note: 'Sepuasnya selama di lokasi',
        official: 'Rp 10.000 / lembar',
        fairMax: 'Rp 15.000',
        type: 'Batas Wajar',
      ),
    ],
  ),
  SavedDestinationModel(
    id: 'kapalo-banda-taram',
    baroIndex: 3,
    region: 'Payakumbuh & 50 Kota',
    subRegion: 'Nagari Taram, Pinggiran Payakumbuh',
    natureType: 'Nagari & Hutan Terpencil',
    categoryTag: 'Payakumbuh • Hutan Pinus & Rakit Air',
    title: 'Kapalo Banda Taram & Hutan Pinus Wakaf',
    distance: '11 km dari Pusat Kota Payakumbuh',
    distanceKm: 11.0,
    duration: '20 mnt berkendara melewati persawahan nagari',
    terrainNote:
        'Akses jalan nagari beraspal menuju bendungan jernih di kaki bukit dan lorong pohon pinus rindang.',
    imageUrl:
        'https://images.unsplash.com/photo-1441974231531-c6227db76b6e?auto=format&fit=crop&w=900&q=80',
    perdaRef: 'BUMNag Taram & Dinas Pariwisata 50 Kota',
    rating: 4.8,
    reviewsCount: 198,
    facilities: [
      'Tempat Parkir Pinus',
      'Warung UMKM Nagari Taram',
      'Toilet Bersih Bendungan',
      'Musholla Nagari',
      'Rakit Bambu Wisata',
    ],
    reviews: [
      UserReview(
        author: 'Arif Wibowo',
        rating: 5.0,
        date: '5 hari lalu',
        comment:
            'Airnya super jernih dan adem di bawah pohon pinus. Sewa rakit bambu 10 ribu puas banget!',
      ),
    ],
    denahPoints: [
      DenahPoint(
        category: 'PARKIR',
        title: 'Area Parkir Hutan Pinus',
        description: 'Dikelola BUMNag Taram, teduh di bawah rindang pinus',
        x: 22,
        y: 78,
      ),
      DenahPoint(
        category: 'LOKET',
        title: 'Loket Tiket BUMNag',
        description: 'Tiket masuk Rp 5.000/orang resmi BUMNag Nagari Taram',
        x: 35,
        y: 65,
      ),
      DenahPoint(
        category: 'UMKM',
        title: 'Pusat UMKM Nagari Taram',
        description: 'Aneka makanan ringan khas nagari, kopi kawa daun, dan jagung bakar',
        x: 50,
        y: 50,
      ),
      DenahPoint(
        category: 'TOILET',
        title: 'Toilet & Ruang Bilas Bendungan',
        description: 'Fasilitas bersih untuk pengunjung selesai berakit air',
        x: 42,
        y: 58,
      ),
      DenahPoint(
        category: 'MUSHOLLA',
        title: 'Musholla Pinus',
        description: 'Tempat ibadah di tepi danau jernih',
        x: 65,
        y: 38,
      ),
    ],
    verticalFees: [
      VerticalFeeItem(
        label: 'Tiket Masuk Kawasan Kapalo Banda',
        sub: 'Dikelola resmi oleh BUMNag Nagari Taram',
        price: 'Rp 5.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Motor (Roda 2)',
        sub: 'Parkir terpadu di bawah hutan pinus',
        price: 'Rp 3.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Mobil (Roda 4)',
        sub: 'Area parkir luas dekat bendungan',
        price: 'Rp 5.000',
      ),
      VerticalFeeItem(
        label: 'Sewa Rakit Bambu Foto Tengah Danau',
        sub: 'Per orang (durasi 20 menit lengkap pelampung)',
        price: 'Rp 10.000',
      ),
    ],
    calcRates: CalcRates(tiket: 5000, motor: 3000, mobil: 5000),
    tariffs: [
      TariffItem(
        cat: 'TIKET',
        name: 'Tiket Masuk Kawasan Wisata Nagari Taram',
        note: 'Karcis resmi BUMNag Taram',
        official: 'Rp 5.000 / org',
        fairMax: 'Rp 5.000',
        type: 'BUMNag Resmi',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Parkir Motor Terpadu',
        note: 'Sekali bayar bebas pindah titik',
        official: 'Rp 3.000 / unit',
        fairMax: 'Rp 3.000',
        type: 'BUMNag Resmi',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Parkir Mobil Pribadi',
        note: 'Sekali bayar',
        official: 'Rp 5.000 / unit',
        fairMax: 'Rp 5.000',
        type: 'BUMNag Resmi',
      ),
      TariffItem(
        cat: 'FASILITAS',
        name: 'Sewa Rakit Bambu / Kayak Air Jernih',
        note: 'Per orang sudah termasuk pelampung',
        official: 'Rp 10.000 / org',
        fairMax: 'Rp 15.000',
        type: 'Tarif Standar',
      ),
    ],
  ),
  SavedDestinationModel(
    id: 'jam-gadang-ngarai',
    baroIndex: 4,
    region: 'Bukittinggi & Agam',
    subRegion: 'Pusat Kota Bukittinggi',
    natureType: 'Gunung & Lembah',
    categoryTag: 'Bukittinggi • Ngarai & Sejarah',
    title: 'Jam Gadang & Taman Panorama Ngarai Sianok',
    distance: '92 km dari Kota Padang',
    distanceKm: 92.0,
    duration: '2 jam 15 mnt berkendara',
    terrainNote:
        'Terletak di jantung Kota Bukittinggi, akses pejalan kaki ramah kursi roda & dekat kantong parkir gedung.',
    imageUrl:
        'https://images.unsplash.com/photo-1464822759023-fed622ff2c3b?auto=format&fit=crop&w=900&q=80',
    perdaRef: 'Perda Kota Bukittinggi No. 4/2023 • Dishub & Dispar',
    rating: 4.9,
    reviewsCount: 420,
    facilities: [
      'Tempat Parkir Gedung Dishub',
      'Pasar Kuliner Los Lambuang',
      'Toilet Bersih Panorama',
      'Musholla Jam Gadang',
      'Gardu Pandang Ngarai Sianok',
    ],
    reviews: [
      UserReview(
        author: 'Bambang Kusuma',
        rating: 5.0,
        date: 'Kemarin',
        comment:
            'Ikon Sumatera Barat yang wajib dikunjungi! Nasi Kapau di Los Lambuang sangat lezat, tarif parkir resmi terkontrol.',
      ),
    ],
    denahPoints: [
      DenahPoint(
        category: 'PARKIR',
        title: 'Gedung Parkir Resmi Dishub Bukittinggi',
        description: 'Kapasitas ratusan mobil dan motor dengan tarif flat Perda',
        x: 20,
        y: 80,
      ),
      DenahPoint(
        category: 'LOKET',
        title: 'Loket Tiket Taman Panorama & Lubang Jepang',
        description: 'Karcis resmi Dispar Bukittinggi Rp 15.000/orang dewasa',
        x: 35,
        y: 65,
      ),
      DenahPoint(
        category: 'UMKM',
        title: 'Sentra UMKM Nasi Kapau & Cenderamata',
        description: 'Pusat kuliner legendaris dan kerajinan sulam Bukittinggi',
        x: 55,
        y: 50,
      ),
      DenahPoint(
        category: 'TOILET',
        title: 'Toilet Bersih Kawasan Jam Gadang',
        description: 'Toilet standar pariwisata ramah disabilitas',
        x: 45,
        y: 55,
      ),
      DenahPoint(
        category: 'MUSHOLLA',
        title: 'Musholla Jam Gadang & Pasar Atas',
        description: 'Tempat sholat luas dan nyaman di pusat kota',
        x: 65,
        y: 40,
      ),
    ],
    verticalFees: [
      VerticalFeeItem(
        label: 'Tiket Masuk Taman Panorama & Lubang Jepang',
        sub: 'Dewasa Nusantara (Pelataran Jam Gadang gratis)',
        price: 'Rp 15.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Motor (Roda 2)',
        sub: 'Gedung parkir resmi / kantong parkir Dishub',
        price: 'Rp 2.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Mobil (Roda 4)',
        sub: 'Tarif resmi sekali parkir sesuai Perda',
        price: 'Rp 5.000',
      ),
      VerticalFeeItem(
        label: 'Jasa Pemandu Resmi Lubang Jepang (HPI)',
        sub: 'Rombongan 1–5 orang (opsional, berlisensi)',
        price: 'Rp 50.000',
      ),
    ],
    calcRates: CalcRates(tiket: 15000, motor: 2000, mobil: 5000),
    tariffs: [
      TariffItem(
        cat: 'TIKET',
        name: 'Tiket Masuk Kawasan Panorama (Dewasa)',
        note: 'Termasuk akses Lubang Jepang',
        official: 'Rp 15.000 / org',
        fairMax: 'Rp 15.000',
        type: 'Tetap Perda',
      ),
      TariffItem(
        cat: 'TIKET',
        name: 'Tiket Masuk Anak-Anak (6–12 Tahun)',
        note: 'Wajib karcis resmi bercap',
        official: 'Rp 10.000 / org',
        fairMax: 'Rp 10.000',
        type: 'Tetap Perda',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Retribusi Parkir Motor (Roda 2)',
        note: 'Kantong parkir resmi gedung/tepi jalan',
        official: 'Rp 2.000 / unit',
        fairMax: 'Rp 3.000',
        type: 'Perda Dishub',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Retribusi Parkir Mobil (Roda 4)',
        note: 'Tarif sekali parkir (flat)',
        official: 'Rp 5.000 / unit',
        fairMax: 'Rp 5.000',
        type: 'Perda Dishub',
      ),
      TariffItem(
        cat: 'FASILITAS',
        name: 'Jasa Pemandu Lokal Lubang Jepang',
        note: 'Pemandu berlisensi HPI (1–5 orang)',
        official: 'Rp 50.000 / grup',
        fairMax: 'Rp 75.000',
        type: 'Batas Wajar',
      ),
    ],
  ),
  SavedDestinationModel(
    id: 'nyarai-terpencil',
    baroIndex: 5,
    region: 'Daerah Terpencil',
    subRegion: 'Hutan Gamaran, Lubuk Alung (Padang Pariaman)',
    natureType: 'Air Terjun',
    categoryTag: 'Terpencil • Air Terjun Hutan Lindung',
    title: 'Air Terjun Nyarai & Kolam Batu Alami Gamaran',
    distance: '48 km dari Kota Padang',
    distanceKm: 48.0,
    duration: '1 jam berkendara + 1 jam 30 mnt trekking hutan',
    terrainNote:
        'Lokasi terpencil di dalam Hutan Lindung Gamaran. Wajib registrasi di Pos Ekowisata & didampingi pemandu.',
    imageUrl:
        'https://images.unsplash.com/photo-1470071459604-3b5ec3a7fe05?auto=format&fit=crop&w=900&q=80',
    perdaRef: 'Koperasi Ekowisata Hutan Gamaran Salibutan',
    rating: 4.8,
    reviewsCount: 165,
    facilities: [
      'Tempat Parkir Posko Salibutan',
      'Warung UMKM Makanan Hutan',
      'Toilet & Kamar Bilas Alami',
      'Musholla Pos Ekowisata',
      'Pemandu Hutan Terlatih',
    ],
    reviews: [
      UserReview(
        author: 'Eko Wahyudi',
        rating: 5.0,
        date: '3 hari lalu',
        comment:
            'Trekking hutan yang seru, air terjun dan kolam batu alaminya sangat spektakuler! Pemandu lokalnya sangat profesional.',
      ),
    ],
    denahPoints: [
      DenahPoint(
        category: 'PARKIR',
        title: 'Area Parkir Posko Ekowisata Salibutan',
        description: 'Parkir aman dijaga tim koperasi ekowisata seharian',
        x: 18,
        y: 82,
      ),
      DenahPoint(
        category: 'LOKET',
        title: 'Posko Registrasi & Asuransi Nyarai',
        description: 'Pendaftaran wajib & briefing keselamatan trekking hutan',
        x: 32,
        y: 70,
      ),
      DenahPoint(
        category: 'UMKM',
        title: 'Warung UMKM Warga Salibutan',
        description: 'Sedia perbekalan trekking, air mineral, dan nasi bungkus daun',
        x: 48,
        y: 58,
      ),
      DenahPoint(
        category: 'TOILET',
        title: 'Toilet & Kamar Bilas Posko',
        description: 'Bilik bilas air bersih setelah berenang di Lubuk Nyarai',
        x: 40,
        y: 65,
      ),
      DenahPoint(
        category: 'MUSHOLLA',
        title: 'Musholla Posko Gamaran',
        description: 'Musholla kayu bersih di tepi sungai',
        x: 60,
        y: 45,
      ),
    ],
    verticalFees: [
      VerticalFeeItem(
        label: 'Tiket Registrasi & Asuransi Ekowisata Nyarai',
        sub: 'Resmi di Pos Salibutan (termasuk konservasi hutan)',
        price: 'Rp 20.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Motor (Roda 2)',
        sub: 'Parkir aman di halaman Posko Ekowisata',
        price: 'Rp 5.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Mobil (Roda 4)',
        sub: 'Parkir seharian selama trekking hutan',
        price: 'Rp 10.000',
      ),
      VerticalFeeItem(
        label: 'Jasa Pemandu Hutan Resmi (Wajib per 5 Org)',
        sub: 'Menjaga keamanan jalur sungai & hutan lindung',
        price: 'Rp 100.000',
      ),
    ],
    calcRates: CalcRates(tiket: 20000, motor: 5000, mobil: 10000),
    tariffs: [
      TariffItem(
        cat: 'TIKET',
        name: 'Tiket Masuk & Konservasi Hutan Gamaran',
        note: 'Tercatat resmi di buku posko',
        official: 'Rp 20.000 / org',
        fairMax: 'Rp 20.000',
        type: 'Posko Resmi',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Parkir Motor Posko Salibutan',
        note: 'Dijaga petugas posko',
        official: 'Rp 5.000 / unit',
        fairMax: 'Rp 5.000',
        type: 'Posko Resmi',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Parkir Mobil Posko Salibutan',
        note: 'Dijaga petugas posko',
        official: 'Rp 10.000 / unit',
        fairMax: 'Rp 10.000',
        type: 'Posko Resmi',
      ),
      TariffItem(
        cat: 'FASILITAS',
        name: 'Pemandu Ekowisata Resmi (1 Guide / 5 Tamu)',
        note: 'Tarif patungan per rombongan',
        official: 'Rp 100.000 / grup',
        fairMax: 'Rp 100.000',
        type: 'Wajib Posko',
      ),
      TariffItem(
        cat: 'FASILITAS',
        name: 'Sewa Pelampung Renang Lubuk Nyarai',
        note: 'Per unit seharian',
        official: 'Rp 15.000 / unit',
        fairMax: 'Rp 20.000',
        type: 'Standar Posko',
      ),
    ],
  ),
  SavedDestinationModel(
    id: 'pariangan-terpencil',
    baroIndex: 6,
    region: 'Daerah Terpencil',
    subRegion: 'Lereng Gunung Marapi, Kab. Tanah Datar',
    natureType: 'Nagari & Hutan Terpencil',
    categoryTag: 'Terpencil • Desa Kuno Lereng Gunung',
    title: 'Nagari Tuo Pariangan & Pemandian Air Panas Alami',
    distance: '95 km dari Kota Padang',
    distanceKm: 95.0,
    duration: '2 jam 25 mnt berkendara',
    terrainNote:
        'Desa adat tertua di lereng Gunung Marapi dengan jalan batu menanjak, rumah gadang asli, dan mata air panas.',
    imageUrl:
        'https://images.unsplash.com/photo-1500382017468-9049fed747ef?auto=format&fit=crop&w=900&q=80',
    perdaRef: 'Pokdarwis Nagari Tuo Pariangan & Perda Tanah Datar',
    rating: 4.9,
    reviewsCount: 230,
    facilities: [
      'Tempat Parkir Nagari Adat',
      'Kedai Kopi Kawa Daun UMKM',
      '♨️ Pemandian Air Panas Alami',
      'Masjid Ishlah Bersejarah',
      '🏛️ Rumah Gadang Asli Kuno',
    ],
    reviews: [
      UserReview(
        author: 'Rina Marlina',
        rating: 5.0,
        date: 'Kemarin',
        comment:
            'Desa terindah di dunia dengan suasana tenang lereng gunung. Minum kopi kawa daun di batok kelapa sangat berkesan!',
      ),
    ],
    denahPoints: [
      DenahPoint(
        category: 'PARKIR',
        title: 'Area Parkir Masjid Ishlah Pariangan',
        description: 'Kantong parkir resmi nagari dekat balai adat',
        x: 20,
        y: 80,
      ),
      DenahPoint(
        category: 'LOKET',
        title: 'Pos Informasi Nagari Adat',
        description: 'Pos donasi kebersihan dan pemandu nagari Rp 5.000',
        x: 35,
        y: 70,
      ),
      DenahPoint(
        category: 'UMKM',
        title: 'Kedai UMKM Kopi Kawa Daun & Goreng Bada',
        description: 'Kuliner tradisional khas Pariangan langsung dari warga',
        x: 52,
        y: 52,
      ),
      DenahPoint(
        category: 'TOILET',
        title: 'Pemandian Air Panas & Bilas Alami',
        description: 'Kamar mandi pancuran air belerang hangat alami gunung',
        x: 45,
        y: 60,
      ),
      DenahPoint(
        category: 'MUSHOLLA',
        title: 'Masjid Ishlah Nagari Tuo',
        description: 'Masjid tertua beratapkan ijuk tradisional Minangkabau',
        x: 65,
        y: 42,
      ),
    ],
    verticalFees: [
      VerticalFeeItem(
        label: 'Kontribusi Masuk & Kebersihan Nagari Adat',
        sub: 'Per orang di pos informasi desa',
        price: 'Rp 5.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Motor (Roda 2)',
        sub: 'Area parkir Masjid Ishlah / Puncak Mortir',
        price: 'Rp 3.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Mobil (Roda 4)',
        sub: 'Kantong parkir resmi Pokdarwis',
        price: 'Rp 5.000',
      ),
      VerticalFeeItem(
        label: 'Kamar Pemandian Air Panas Belerang Alami',
        sub: 'Kontribusi kebersihan pemandian tradisional',
        price: 'Rp 5.000',
      ),
    ],
    calcRates: CalcRates(tiket: 5000, motor: 3000, mobil: 5000),
    tariffs: [
      TariffItem(
        cat: 'TIKET',
        name: 'Retribusi Masuk Kawasan Nagari Tuo Pariangan',
        note: 'Karcis resmi Pokdarwis Nagari',
        official: 'Rp 5.000 / org',
        fairMax: 'Rp 5.000',
        type: 'Resmi Nagari',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Parkir Motor Kawasan Adat',
        note: 'Sekali parkir',
        official: 'Rp 3.000 / unit',
        fairMax: 'Rp 3.000',
        type: 'Resmi Nagari',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Parkir Mobil Pribadi',
        note: 'Area parkir bawah & puncak',
        official: 'Rp 5.000 / unit',
        fairMax: 'Rp 5.000',
        type: 'Resmi Nagari',
      ),
      TariffItem(
        cat: 'FASILITAS',
        name: 'Berenang / Bilas Air Panas Alami Masjid Ishlah',
        note: 'Kontribusi perawatan kolam',
        official: 'Rp 5.000 / org',
        fairMax: 'Rp 5.000',
        type: 'Resmi Nagari',
      ),
    ],
  ),
  SavedDestinationModel(
    id: 'kawasan-mandeh',
    baroIndex: 7,
    region: 'Daerah Terpencil',
    subRegion: 'Teluk Carocok Tarusan, Pesisir Selatan',
    natureType: 'Pantai & Bahari',
    categoryTag: 'Terpencil • Kepulauan & Teluk Bahari',
    title: 'Kawasan Kepulauan Mandeh & Pulau Sironjong',
    distance: '56 km Selatan Kota Padang',
    distanceKm: 56.0,
    duration: '1 jam 30 mnt jalur pantai berliku',
    terrainNote:
        'Akses jalan aspal tebing pantai dengan pemandangan gugusan pulau, lanjut perahu dari Dermaga TPI Carocok.',
    imageUrl:
        'https://images.unsplash.com/photo-1507525428034-b723cf961d3e?auto=format&fit=crop&w=900&q=80',
    perdaRef: 'Perda Kab. Pesisir Selatan & Koperasi Boat Mandeh',
    rating: 4.9,
    reviewsCount: 340,
    facilities: [
      'Tempat Parkir Dermaga TPI',
      'Pusat Kuliner Ikan Bakar UMKM',
      'Toilet & Kamar Bilas Dermaga',
      'Musholla Dermaga Tarusan',
      'Dermaga Kapal Wisata Resmi',
    ],
    reviews: [
      UserReview(
        author: 'Ferry Gunawan',
        rating: 5.0,
        date: '4 hari lalu',
        comment:
            'Raja Ampat-nya Sumatera! Sewa kapal resmi koperasi 650 ribu bisa keliling 4 pulau termasuk cliff jumping di Sironjong Ketek.',
      ),
    ],
    denahPoints: [
      DenahPoint(
        category: 'PARKIR',
        title: 'Area Parkir Resmi Dermaga TPI Tarusan',
        description: 'Parkir berpagar aman dijaga selama tur pulau',
        x: 18,
        y: 80,
      ),
      DenahPoint(
        category: 'LOKET',
        title: 'Loket Koperasi Kapal Wisata Mandeh',
        description: 'Loket tiket resmi Perda & sewa kapal berstandar pelampung',
        x: 32,
        y: 70,
      ),
      DenahPoint(
        category: 'UMKM',
        title: 'Sentra UMKM Ikan Bakar & Kuliner Pesisir',
        description: 'Ikan bakar segar langsung dari nelayan Carocok Tarusan',
        x: 52,
        y: 55,
      ),
      DenahPoint(
        category: 'TOILET',
        title: 'Toilet & Kamar Bilas Nelayan',
        description: 'Fasilitas bilas air tawar setelah snorkeling di laut',
        x: 42,
        y: 62,
      ),
      DenahPoint(
        category: 'MUSHOLLA',
        title: 'Musholla Dermaga Bahari',
        description: 'Tempat ibadah di tepi teluk Mandeh',
        x: 62,
        y: 45,
      ),
    ],
    verticalFees: [
      VerticalFeeItem(
        label: 'Retribusi Masuk Kawasan Puncak / Dermaga',
        sub: 'Per orang dewasa sesuai Perda Pesisir Selatan',
        price: 'Rp 5.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Motor (Roda 2)',
        sub: 'Parkir seharian di Dermaga TPI Tarusan',
        price: 'Rp 3.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Mobil (Roda 4)',
        sub: 'Kantong parkir resmi dermaga wisata',
        price: 'Rp 5.000',
      ),
      VerticalFeeItem(
        label: 'Sewa Kapal Resmi Keliling 4 Pulau (10 Orang)',
        sub: 'Sironjong Ketek, Cubadak, Hutan Bakau, Kapo-Kapo',
        price: 'Rp 650.000',
      ),
    ],
    calcRates: CalcRates(tiket: 5000, motor: 3000, mobil: 5000),
    tariffs: [
      TariffItem(
        cat: 'TIKET',
        name: 'Retribusi Masuk Kawasan Puncak / Dermaga',
        note: 'Per orang dewasa',
        official: 'Rp 5.000 / org',
        fairMax: 'Rp 5.000',
        type: 'Tetap Perda',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Parkir Motor Dermaga Carocok Tarusan',
        note: 'Parkir seharian selama tur pulau',
        official: 'Rp 3.000 / unit',
        fairMax: 'Rp 5.000',
        type: 'Perda',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Parkir Mobil Dermaga Carocok Tarusan',
        note: 'Area parkir resmi TPI',
        official: 'Rp 5.000 / unit',
        fairMax: 'Rp 10.000',
        type: 'Perda',
      ),
      TariffItem(
        cat: 'FASILITAS',
        name: 'Sewa Kapal Wisata Keliling 4 Pulau (Maks 10 Org)',
        note: 'Tarif resmi loket koperasi dermaga',
        official: 'Rp 650.000 / kapal',
        fairMax: 'Rp 750.000',
        type: 'Tarif Koperasi',
      ),
      TariffItem(
        cat: 'FASILITAS',
        name: 'Sewa Alat Snorkeling & Pelampung',
        note: 'Per set lengkap seharian',
        official: 'Rp 25.000 / set',
        fairMax: 'Rp 35.000',
        type: 'Batas Wajar',
      ),
    ],
  ),
  SavedDestinationModel(
    id: 'istano-basa-pagaruyung',
    baroIndex: 8,
    region: 'Tanah Datar',
    subRegion: 'Batusangkar, Kabupaten Tanah Datar',
    natureType: 'Budaya & Sejarah',
    categoryTag: 'Ikon Budaya • Istana Megah Minangkabau',
    title: 'Istano Basa Pagaruyung & Budaya Minang',
    distance: '98 km Timur Laut Kota Padang',
    distanceKm: 98.0,
    duration: '2 jam 30 mnt via Lembah Anai & Padang Panjang',
    terrainNote:
        'Akses jalan raya aspal mulus utama Padang-Batusangkar, area pelataran datar dan ramah disabilitas.',
    imageUrl:
        'https://images.unsplash.com/photo-1596402184320-417e7178b2cd?auto=format&fit=crop&w=900&q=80',
    perdaRef: 'Perda Kab. Tanah Datar No. 2 Tahun 2024',
    rating: 4.9,
    reviewsCount: 420,
    facilities: [
      'Pelataran Parkir Bus & Mobil Luas',
      'Sentra UMKM Sewa Baju Adat Minang',
      'Toilet Bersih Kompleks Istana',
      'Musholla Megah Kawasan Istano',
      'Loket Karcis Resmi Pemkab Tanah Datar',
    ],
    reviews: [
      UserReview(
        author: 'Syahrul Ramadhan',
        rating: 5.0,
        date: '3 hari lalu',
        comment:
            'Istana kayu berukir megah 3 lantai! Sewa baju adat lengkap suntiang hanya Rp 35.000 resmi tertera di loket.',
        photoUrl:
            'https://images.unsplash.com/photo-1596402184320-417e7178b2cd?auto=format&fit=crop&w=600&q=80',
        realLocation: 'GPS Terverifikasi: -0.4712, 100.6214 • Pelataran Utama (<50m)',
        isGpsVerified: true,
      ),
      UserReview(
        author: 'Rina Marlina',
        rating: 4.0,
        date: '1 minggu lalu',
        comment:
            'Sangat edukatif untuk keluarga. Karcis masuk Rp 15.000 sudah termasuk asuransi Jasa Raharja resmi.',
        photoUrl:
            'https://images.unsplash.com/photo-1546776310-eef45dd6d63c?auto=format&fit=crop&w=600&q=80',
        realLocation: 'GPS Terverifikasi: -0.4715, 100.6218 • Loket Gerbang Barat',
        isGpsVerified: true,
      ),
    ],
    denahPoints: [
      DenahPoint(
        category: 'PARKIR',
        title: 'Area Parkir Bus Wisata & Mobil Pribadi',
        description: 'Kawasan parkir aspal luas dengan petugas Dishub Tanah Datar',
        x: 20,
        y: 82,
      ),
      DenahPoint(
        category: 'LOKET',
        title: 'Loket Karcis Gerbang Utama Istana',
        description: 'Pembayaran tiket resmi Perda Kab. Tanah Datar',
        x: 35,
        y: 72,
      ),
      DenahPoint(
        category: 'UMKM',
        title: 'Sentra Pakaian Adat & Cenderamata Minang',
        description: 'Sewa baju Kurung Basiba, Deta, dan Songket Pandai Sikek',
        x: 55,
        y: 60,
      ),
      DenahPoint(
        category: 'TOILET',
        title: 'Toilet Bersih Kompleks Istana',
        description: 'Fasilitas sanitasi resmi pengelola Dispar',
        x: 45,
        y: 68,
      ),
      DenahPoint(
        category: 'MUSHOLLA',
        title: 'Musholla Istano Basa',
        description: 'Tempat ibadah bersih di samping taman istana',
        x: 65,
        y: 48,
      ),
    ],
    verticalFees: [
      VerticalFeeItem(
        label: 'Tiket Masuk Dewasa Domestik',
        sub: 'Perda Kab. Tanah Datar No. 2/2024',
        price: 'Rp 15.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Mobil (Roda 4)',
        sub: 'Karcis resmi Dishub Batusangkar',
        price: 'Rp 5.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Motor (Roda 2)',
        sub: 'Area parkir berpagar gerbang',
        price: 'Rp 3.000',
      ),
      VerticalFeeItem(
        label: 'Sewa Pakaian Adat Minang Lengkap',
        sub: 'Baju Kurung / Deta + Aksesoris Berfoto',
        price: 'Rp 35.000',
      ),
    ],
    calcRates: CalcRates(tiket: 15000, motor: 3000, mobil: 5000),
    tariffs: [
      TariffItem(
        cat: 'TIKET',
        name: 'Tiket Masuk Kawasan Istano Basa Pagaruyung',
        note: 'Termasuk akses lantai 1–3 dan anjungan',
        official: 'Rp 15.000 / org',
        fairMax: 'Rp 15.000',
        type: 'Resmi Pemda',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Retribusi Parkir Mobil Pribadi (Roda 4)',
        note: 'Halaman parkir aspal pelataran',
        official: 'Rp 5.000 / unit',
        fairMax: 'Rp 5.000',
        type: 'Karcis Dishub',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Retribusi Parkir Sepeda Motor (Roda 2)',
        note: 'Area parkir motor berpaving',
        official: 'Rp 3.000 / unit',
        fairMax: 'Rp 3.000',
        type: 'Karcis Dishub',
      ),
      TariffItem(
        cat: 'FASILITAS',
        name: 'Sewa Pakaian Adat Minang Lengkap Suntiyang',
        note: 'Termasuk aksesoris lengkap untuk foto',
        official: 'Rp 35.000 / stel',
        fairMax: 'Rp 45.000',
        type: 'Standar Pokdarwis',
      ),
    ],
  ),
  SavedDestinationModel(
    id: 'danau-maninjau',
    baroIndex: 9,
    region: 'Kabupaten Agam',
    subRegion: 'Tanjung Raya, Kabupaten Agam',
    natureType: 'Danau & Pegunungan',
    categoryTag: 'Danau Vulkanik • Panorama Kelok 44',
    title: 'Danau Maninjau & Panorama Kelok 44',
    distance: '115 km Barat Laut Kota Padang',
    distanceKm: 115.0,
    duration: '3 jam perjalanan via Bukittinggi / Matur',
    terrainNote:
        'Turunan 44 tikungan legendaris dengan view kaldera danau, jalan aspal mulus berdinding tebing pengaman.',
    imageUrl:
        'https://images.unsplash.com/photo-1506744038136-46273834b3fb?auto=format&fit=crop&w=900&q=80',
    perdaRef: 'Perda Kab. Agam No. 3 Tahun 2024',
    rating: 4.8,
    reviewsCount: 380,
    facilities: [
      'Gardu Pandang Panorama Puncak Lawang',
      'Pusat Kuliner Palai Rinuak & Pensi UMKM',
      'Toilet & Kamar Bilas Dermaga Danau',
      'Musholla Tepi Danau Maninjau',
      'Area Parkir Wisata Kelok 44',
    ],
    reviews: [
      UserReview(
        author: 'Hendra Saputra',
        rating: 5.0,
        date: '2 hari lalu',
        comment:
            'Pemandangan dari Puncak Lawang ke arah danau luar biasa magis saat berkabut! Kuliner palai rinuak Rp 15.000 sangat gurih.',
        photoUrl:
            'https://images.unsplash.com/photo-1506744038136-46273834b3fb?auto=format&fit=crop&w=600&q=80',
        realLocation: 'GPS Terverifikasi: -0.3124, 100.1982 • Puncak Lawang Viewpoint',
        isGpsVerified: true,
      ),
      UserReview(
        author: 'Dewi Anggraini',
        rating: 4.0,
        date: '5 hari lalu',
        comment:
            'Menuruni Kelok 44 sangat berkesan. Parkir di gardu pandang kelok 37 resmi Rp 3.000 dijaga warga ramah.',
        photoUrl:
            'https://images.unsplash.com/photo-1518457607834-6e8d80c183c5?auto=format&fit=crop&w=600&q=80',
        realLocation: 'GPS Terverifikasi: -0.3150, 100.2010 • Gardu Pandang Kelok 37',
        isGpsVerified: true,
      ),
    ],
    denahPoints: [
      DenahPoint(
        category: 'PARKIR',
        title: 'Area Parkir Gardu Pandang Puncak Lawang',
        description: 'Parkir kendaraan roda 2 dan 4 menghadap danau',
        x: 22,
        y: 78,
      ),
      DenahPoint(
        category: 'LOKET',
        title: 'Loket Tiket Retribusi Panorama Agam',
        description: 'Karcis resmi Perda Agam untuk pemeliharaan kawasan',
        x: 36,
        y: 68,
      ),
      DenahPoint(
        category: 'UMKM',
        title: 'Warung Kuliner Palai Rinuak & Ikan Danau',
        description: 'Kuliner endemik Danau Maninjau khas Nagari Maninjau',
        x: 52,
        y: 58,
      ),
      DenahPoint(
        category: 'TOILET',
        title: 'Toilet Bersih Gardu Pandang',
        description: 'Fasilitas sanitasi mata air pegunungan Matur',
        x: 44,
        y: 64,
      ),
      DenahPoint(
        category: 'MUSHOLLA',
        title: 'Musholla Panorama Lawang',
        description: 'Tempat ibadah sejuk di ketinggian 1.200 mdpl',
        x: 64,
        y: 50,
      ),
    ],
    verticalFees: [
      VerticalFeeItem(
        label: 'Retribusi Masuk Kawasan Wisata Panorama',
        sub: 'Perda Kab. Agam No. 3/2024',
        price: 'Rp 10.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Mobil (Roda 4)',
        sub: 'Karcis resmi Dishub Kab. Agam',
        price: 'Rp 5.000',
      ),
      VerticalFeeItem(
        label: 'Retribusi Parkir Motor (Roda 2)',
        sub: 'Area parkir gardu pandang',
        price: 'Rp 3.000',
      ),
      VerticalFeeItem(
        label: 'Paket Kuliner Palai Rinuak & Nasi Hangat',
        sub: 'Standar harga UMKM Nagari Maninjau',
        price: 'Rp 20.000',
      ),
    ],
    calcRates: CalcRates(tiket: 10000, motor: 3000, mobil: 5000),
    tariffs: [
      TariffItem(
        cat: 'TIKET',
        name: 'Retribusi Masuk Panorama Puncak Lawang & Danau',
        note: 'Akses gardu pandang dan spot foto kaldera',
        official: 'Rp 10.000 / org',
        fairMax: 'Rp 10.000',
        type: 'Resmi Pemda',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Retribusi Parkir Mobil Pribadi (Roda 4)',
        note: 'Area parkir gardu pandang Kelok 44',
        official: 'Rp 5.000 / unit',
        fairMax: 'Rp 5.000',
        type: 'Karcis Dishub',
      ),
      TariffItem(
        cat: 'PARKIR',
        name: 'Retribusi Parkir Sepeda Motor (Roda 2)',
        note: 'Spot parkir motor panorama',
        official: 'Rp 3.000 / unit',
        fairMax: 'Rp 3.000',
        type: 'Karcis Dishub',
      ),
      TariffItem(
        cat: 'FASILITAS',
        name: 'Paket Paralayang Tandem Puncak Lawang',
        note: 'Pemandu sertifikasi FASI + dokumentasi gopro',
        official: 'Rp 350.000 / org',
        fairMax: 'Rp 400.000',
        type: 'Standar Pokdarwis',
      ),
    ],
  ),
];

/// Alias untuk kompatibilitas mundur
const List<SavedDestinationModel> kSampleSavedDestinations =
    kAllSumbarDestinations;
