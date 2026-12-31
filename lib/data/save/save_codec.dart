import 'dart:convert';

import '../../domain/entities/game_state.dart';
import '../../domain/entities/os_layout.dart';
import '../../domain/finance/ledger.dart';
import '../../domain/repositories/game_repositories.dart';

/// Kayıt başlıklarını kodlar, kontrol toplamını doğrular ve sürüm migrasyonlarını yönetir.
abstract final class SaveCodec {
  static const int currentFormatVersion = 26;

  static const Map<String, String> _legacyBankIds = {
    'bank_guven': 'bank_tarim',
    'bank_anadolu': 'bank_netpara',
    'bank_halk': 'bank_emek',
  };

  static Map<int, Map<String, dynamic> Function(Map<String, dynamic>)> _builtInMigrations() => {
        2: _migrateV1ToV2,
        3: _migrateV2ToV3,
        4: _migrateV3ToV4,
        5: _migrateV4ToV5,
        6: _migrateV5ToV6,
        7: _migrateV6ToV7,
        8: _migrateV7ToV8,
        9: _migrateV8ToV9,
        10: _migrateV9ToV10,
        11: _migrateV10ToV11,
        12: _migrateV11ToV12,
        13: _migrateV12ToV13,
        14: _migrateV13ToV14,
        15: _migrateV14ToV15,
        16: _migrateV15ToV16,
        17: _migrateV16ToV17,
        18: _migrateV17ToV18,
        19: _migrateV18ToV19,
        20: _migrateV19ToV20,
        21: _migrateV20ToV21,
        22: _migrateV21ToV22,
        23: _migrateV22ToV23,
        24: _migrateV23ToV24,
        25: _migrateV24ToV25,
        26: _migrateV25ToV26,
      };

  static Map<int, Map<String, dynamic> Function(Map<String, dynamic>)> _migrations = _builtInMigrations();

  /// Testlerde migrasyon akışını doğrulamak için kullanılabilir.
  static set testMigrations(Map<int, Map<String, dynamic> Function(Map<String, dynamic>)> value) {
    _migrations = value;
  }

  static void resetMigrations() {
    _migrations = _builtInMigrations();
  }

  static String canonicalJson(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((k) => k.toString()).toList()..sort();
      return '{${keys.map((k) => '${jsonEncode(k)}:${canonicalJson(value[k])}').join(',')}}';
    }
    if (value is List) {
      return '[${value.map(canonicalJson).join(',')}]';
    }
    return jsonEncode(value);
  }

  static int fnv1a(String text) {
    var hash = 0x811C9DC5;
    for (final unit in text.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash & 0xFFFFFFFF;
  }

  static String checksumOf(Map<String, dynamic> stateJson) =>
      fnv1a(canonicalJson(stateJson)).toRadixString(16).padLeft(8, '0');

  static String encodeHead(GameState state) {
    final stateJson = state.toJson();
    return jsonEncode({
      'formatVersion': currentFormatVersion,
      'revision': state.revision,
      'checksum': checksumOf(stateJson),
      'state': stateJson,
    });
  }

  static GameState decodeHead(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) throw const SaveException('Kayıt başlığı okunamadı.');
    var head = Map<String, dynamic>.from(decoded);
    final version = (head['formatVersion'] as num?)?.round() ?? 0;
    if (version != currentFormatVersion) {
      // Migrasyondan önce eski sürümün kendi kontrol toplamı doğrulanır;
      // böylece bozuk bir eski kayıt migrasyonla geçerli hale gelmez.
      final preStateRaw = head['state'];
      if (preStateRaw is! Map) throw const SaveException('Kayıt durumu eksik.');
      final preChecksum = head['checksum'];
      if (preChecksum is! String || preChecksum != checksumOf(Map<String, dynamic>.from(preStateRaw))) {
        throw const SaveException('Kayıt bütünlüğü doğrulanamadı (kontrol toplamı uyuşmuyor).');
      }
      head = _migrate(head, from: version, to: currentFormatVersion);
      final migratedRaw = head['state'];
      if (migratedRaw is! Map) throw const SaveException('Kayıt durumu eksik.');
      head['checksum'] = checksumOf(Map<String, dynamic>.from(migratedRaw));
    }

    final stateRaw = head['state'];
    if (stateRaw is! Map) throw const SaveException('Kayıt durumu eksik.');
    final stateJson = Map<String, dynamic>.from(stateRaw);
    final expected = head['checksum'];
    if (expected is! String || expected != checksumOf(stateJson)) {
      throw const SaveException('Kayıt bütünlüğü doğrulanamadı (kontrol toplamı uyuşmuyor).');
    }

    final stateVersion = (stateJson['stateVersion'] as num?)?.round();
    if (stateVersion != GameState.stateVersion) {
      throw SaveException('Kayıt durum sürümü desteklenmiyor: $stateVersion');
    }
    if ((stateJson['contentVersion'] as num?)?.round() != null &&
        (stateJson['contentVersion'] as num?)?.round() != GameState.contentVersion) {
      throw const SaveException('Kayıt içerik sürümü bu uygulamayla uyumlu değil.');
    }

    final GameState state;
    try {
      state = GameState.fromJson(stateJson);
      LedgerMath.assertBalanced(state);
    } catch (e) {
      throw SaveException('Kayıt doğrulanamadı: $e');
    }
    if (state.revision != (head['revision'] as num?)?.round() && (head['revision'] as num?)?.round() != null) {
      throw const SaveException('Kayıt revizyonu tutarsız.');
    }
    return state;
  }

  static Map<String, dynamic> _migrate(Map<String, dynamic> head, {required int from, required int to}) {
    if (from > to) {
      throw SaveException('Kayıt daha yeni bir uygulama sürümüyle oluşturulmuş (v$from). Lütfen uygulamayı güncelle.');
    }
    var current = from;
    var result = head;
    while (current < to) {
      final next = current + 1;
      final migrate = _migrations[next];
      if (migrate == null) {
        throw SaveException('Kayıt sürümü $current → $next için migrasyon tanımlı değil.');
      }
      final migrated = migrate(Map<String, dynamic>.from(result));
      result = {...migrated, 'formatVersion': next};
      current = next;
    }
    return result;
  }

  static Map<String, dynamic> _migrateV1ToV2(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 2;

    final finance = Map<String, dynamic>.from(state['finance'] as Map);
    final accounts = Map<String, dynamic>.from(finance['accounts'] as Map);
    accounts['asset.posReceivable'] = 0;
    accounts['expense.posCommission'] = 0;
    accounts['expense.bankFees'] = 0;
    finance['accounts'] = accounts;

    final baseline = Map<String, dynamic>.from(
      (finance['reportPnlBaseline'] as Map?) ?? const <String, dynamic>{},
    );
    baseline['expense.posCommission'] = 0;
    baseline['expense.bankFees'] = 0;
    finance['reportPnlBaseline'] = baseline;

    // Eski 0–1000 kredi notu 0–1900 ölçeğine taşınır.
    final oldScore = (finance['creditScore'] as num?)?.round() ?? 1000;
    finance['creditScore'] = (oldScore * 1900 / 1000).round().clamp(0, 1900);

    List<dynamic> remapBanks(dynamic list) {
      if (list is! List) return [];
      return list.map((raw) {
        final item = Map<String, dynamic>.from(raw as Map);
        final oldId = item['bankId'];
        if (oldId is String && _legacyBankIds.containsKey(oldId)) {
          item['bankId'] = _legacyBankIds[oldId];
        }
        return item;
      }).toList();
    }

    finance['loans'] = remapBanks(finance['loans']);
    finance['deposits'] = remapBanks(finance['deposits']);
    state['finance'] = finance;

    // Eski kayıtlarda bankacılık durumu yoktur: üç bankada ilişki sıfırdan başlar,
    // mevcut likit nakit serbest nakit olarak kalır; oyuncu istediğinde hesap açar.
    state['banking'] = {
      'demandBalances': <String, dynamic>{},
      'relationships': {
        'bank_tarim': {'bankId': 'bank_tarim', 'points': 0},
        'bank_netpara': {'bankId': 'bank_netpara', 'points': 0},
        'bank_emek': {'bankId': 'bank_emek', 'points': 0},
      },
      'posBankId': null,
      'posStartedDay': 0,
      'posNextFeeDay': 0,
      'pendingCardSettlements': <dynamic>[],
    };
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV2ToV3(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 3;

    // Eski kayıtlarda sosyal/yaşam katmanı yoktur: oyuncu enerjik ve zaman blokları dolu başlar,
    // NPC durumları ilk etkileşimde içerikteki varsayılanlardan oluşturulur.
    state['social'] = {
      'player': {
        'name': 'Patron',
        'energy': 80,
        'morale': 70,
        'socialNeed': 60,
        'timeSlotsLeft': 4,
      },
      'npcs': <String, dynamic>{},
      'messages': <dynamic>[],
    };
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV3ToV4(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 4;

    final finance = Map<String, dynamic>.from(state['finance'] as Map);
    final accounts = Map<String, dynamic>.from(finance['accounts'] as Map);
    accounts.putIfAbsent('asset.rentDeposit', () => 0);
    accounts.putIfAbsent('asset.property', () => 0);
    accounts.putIfAbsent('expense.contractPenalty', () => 0);
    finance['accounts'] = accounts;
    final baseline = Map<String, dynamic>.from(
      (finance['reportPnlBaseline'] as Map?) ?? const <String, dynamic>{},
    );
    baseline.putIfAbsent('expense.contractPenalty', () => 0);
    finance['reportPnlBaseline'] = baseline;
    state['finance'] = finance;

    // Eski kayıtlarda dükkân kiralıktı: mevcut kira düzeni devralınan bir kira sözleşmesiyle temsil edilir.
    final store = Map<String, dynamic>.from(state['store'] as Map);
    store['propertyId'] = (store['propertyId'] as String?)?.isNotEmpty == true ? store['propertyId'] : 'prop_merkez';
    store['owned'] = store['owned'] == true;
    state['store'] = store;

    final nextId = (state['nextId'] as num?)?.round() ?? 1;
    final contractId = 'contract_${nextId.toString().padLeft(5, '0')}';
    state['nextId'] = nextId + 1;
    state['contracts'] = {
      'contracts': [
        {
          'id': contractId,
          'kind': 'kira',
          'propertyId': store['propertyId'],
          'propertyName': 'Nar Market Merkez',
          'title': 'Devralınan Kira Sözleşmesi',
          'landlordName': 'Mülk Sahibi',
          'startDay': 1,
          'endDay': 0,
          'termMonths': 0,
          'monthlyRentKurus': 3000000,
          'depositKurus': 0,
          'annualIncreaseBps': 0,
          'earlyTerminationPenaltyMonths': 1,
          'maintenanceResponsible': 'malik',
          'status': 'active',
          'nextIncreaseDay': 0,
          'clauses': [
            {
              'id': 'rent',
              'kind': 'rent',
              'title': 'Kira bedeli',
              'description': 'Aylık kira, enflasyon endeksine göre ödenir.',
              'params': {'monthlyRentKurus': 3000000},
            },
            {
              'id': 'termination',
              'kind': 'termination',
              'title': 'Erken fesih',
              'description': 'Erken çıkışta 1 aylık kira tazminatı ödenir.',
              'params': {'penaltyMonths': 1},
            },
          ],
        }
      ],
    };
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV4ToV5(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 5;

    final finance = Map<String, dynamic>.from(state['finance'] as Map);
    final accounts = Map<String, dynamic>.from(finance['accounts'] as Map);
    accounts.putIfAbsent('liability.bakeryPayable', () => 0);
    finance['accounts'] = accounts;
    finance.putIfAbsent('overduePayableDays', () => 0);
    finance.putIfAbsent('distressDays', () => 0);
    finance.putIfAbsent('bankrupt', () => false);
    state['finance'] = finance;
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV5ToV6(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 6;

    final contracts = Map<String, dynamic>.from((state['contracts'] as Map?) ?? const <String, dynamic>{});
    contracts.putIfAbsent('favorites', () => <dynamic>[]);
    contracts.putIfAbsent('negotiatedRents', () => <String, dynamic>{});
    final list = ((contracts['contracts'] as List?) ?? const []);
    for (final raw in list) {
      if (raw is Map) {
        raw.putIfAbsent('breachDays', () => 0);
      }
    }
    state['contracts'] = contracts;
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV6ToV7(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 7;
    state.putIfAbsent('phone', () => {'wallpaperId': 'lavanta', 'notes': <dynamic>[]});
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV7ToV8(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 8;
    final finance = Map<String, dynamic>.from(state['finance'] as Map);
    final accounts = Map<String, dynamic>.from(finance['accounts'] as Map);
    accounts.putIfAbsent('equity.drawings', () => 0);
    finance['accounts'] = accounts;
    state['finance'] = finance;
    final phone = Map<String, dynamic>.from((state['phone'] as Map?) ?? {'wallpaperId': 'lavanta', 'notes': <dynamic>[]});
    phone.putIfAbsent('notifications', () => <dynamic>[]);
    state['phone'] = phone;
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV8ToV9(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 9;
    final phone = Map<String, dynamic>.from((state['phone'] as Map?) ?? {'wallpaperId': 'lavanta', 'notes': <dynamic>[], 'notifications': <dynamic>[]});
    phone.putIfAbsent('calls', () => <dynamic>[]);
    state['phone'] = phone;
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV9ToV10(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 10;
    final contracts = Map<String, dynamic>.from((state['contracts'] as Map?) ?? {'contracts': <dynamic>[], 'favorites': <dynamic>[], 'negotiatedRents': <String, dynamic>{}});
    contracts.putIfAbsent('ownListings', () => <dynamic>[]);
    state['contracts'] = contracts;
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV10ToV11(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 11;
    final finance = Map<String, dynamic>.from(state['finance'] as Map);
    final accounts = Map<String, dynamic>.from(finance['accounts'] as Map);
    accounts.putIfAbsent('asset.investments', () => 0);
    accounts.putIfAbsent('income.investmentGain', () => 0);
    accounts.putIfAbsent('expense.investmentLoss', () => 0);
    finance['accounts'] = accounts;
    state['finance'] = finance;
    state.putIfAbsent('portfolio', () => {'holdings': <String, dynamic>{}});
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV11ToV12(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 12;
    final phone = Map<String, dynamic>.from((state['phone'] as Map?) ?? {'wallpaperId': 'lavanta', 'notes': <dynamic>[], 'notifications': <dynamic>[], 'calls': <dynamic>[]});
    phone.putIfAbsent('photos', () => <dynamic>[]);
    state['phone'] = phone;
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV12ToV13(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 13;
    final finance = Map<String, dynamic>.from(state['finance'] as Map);
    final accounts = Map<String, dynamic>.from(finance['accounts'] as Map);
    accounts.putIfAbsent('income.dividend', () => 0);
    finance['accounts'] = accounts;
    final baseline = finance['reportPnlBaseline'];
    if (baseline is Map) {
      final updated = Map<String, dynamic>.from(baseline);
      updated.putIfAbsent('income.dividend', () => 0);
      finance['reportPnlBaseline'] = updated;
    }
    state['finance'] = finance;
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV13ToV14(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 14;
    final finance = Map<String, dynamic>.from(state['finance'] as Map);
    final accounts = Map<String, dynamic>.from(finance['accounts'] as Map);
    accounts.putIfAbsent('income.rent', () => 0);
    finance['accounts'] = accounts;
    final baseline = finance['reportPnlBaseline'];
    if (baseline is Map) {
      final updated = Map<String, dynamic>.from(baseline);
      updated.putIfAbsent('income.rent', () => 0);
      finance['reportPnlBaseline'] = updated;
    }
    state['finance'] = finance;
    final contracts = Map<String, dynamic>.from((state['contracts'] as Map?) ?? const {});
    final listings = ((contracts['ownListings'] as List?) ?? const []).map((raw) {
      final listing = Map<String, dynamic>.from(raw as Map);
      listing.putIfAbsent('offers', () => <dynamic>[]);
      return listing;
    }).toList();
    contracts['ownListings'] = listings;
    state['contracts'] = contracts;
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV14ToV15(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 15;
    final finance = Map<String, dynamic>.from(state['finance'] as Map);
    final accounts = Map<String, dynamic>.from(finance['accounts'] as Map);
    accounts.putIfAbsent('income.adRevenue', () => 0);
    finance['accounts'] = accounts;
    final baseline = finance['reportPnlBaseline'];
    if (baseline is Map) {
      final updated = Map<String, dynamic>.from(baseline);
      updated.putIfAbsent('income.adRevenue', () => 0);
      finance['reportPnlBaseline'] = updated;
    }
    state['finance'] = finance;
    state.putIfAbsent('tube', () => {
          'lastAdDay': 0,
          'adsWatchedToday': 0,
          'totalAdsWatched': 0,
          'totalRewardKurus': 0,
        });
    final accounts2 = Map<String, dynamic>.from((state['finance'] as Map)['accounts'] as Map);
    accounts2.putIfAbsent('asset.vehicles', () => 0);
    final fin2 = Map<String, dynamic>.from(state['finance'] as Map);
    fin2['accounts'] = accounts2;
    state['finance'] = fin2;
    state.putIfAbsent('vehicles', () => {
          'galleryOpen': false,
          'vehicles': <dynamic>[],
          'soldUsedKeys': <dynamic>[],
        });
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV15ToV16(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 16;
    final finance = Map<String, dynamic>.from(state['finance'] as Map);
    final accounts = Map<String, dynamic>.from(finance['accounts'] as Map);
    accounts.putIfAbsent('income.salary', () => 0);
    accounts.putIfAbsent('liability.creditCard', () => 0);
    finance['accounts'] = accounts;
    final baseline = finance['reportPnlBaseline'];
    if (baseline is Map) {
      final updated = Map<String, dynamic>.from(baseline);
      updated.putIfAbsent('income.salary', () => 0);
      finance['reportPnlBaseline'] = updated;
    }
    state['finance'] = finance;
    final phone = Map<String, dynamic>.from((state['phone'] as Map?) ?? const {});
    phone.putIfAbsent('layout', () => OsLayoutState.legacyAll().toJson());
    state['phone'] = phone;
    state.putIfAbsent('career', () => {
          'fullName': 'Patron',
          'headline': '',
          'about': '',
          'education': '',
          'skills': <String, dynamic>{},
          'experienceDays': 0,
          'employedJobId': null,
          'employedSinceDay': 0,
          'salaryBankId': null,
          'shiftsWorked': 0,
          'totalEarnedKurus': 0,
          'applications': <dynamic>[],
          'history': <dynamic>[],
        });
    state.putIfAbsent('businessStarted', () => true);
    final banking = Map<String, dynamic>.from((state['banking'] as Map?) ?? const {});
    banking.putIfAbsent('cards', () => <dynamic>[]);
    state['banking'] = banking;
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV16ToV17(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 17;
    state.putIfAbsent('worldMap', () => {
          'lat': 40.99,
          'lon': 29.03,
          'currentBuildingId': 'store',
          'ownedBuildingIds': <dynamic>[],
        });
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV17ToV18(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 18;
    state.putIfAbsent('secondOfDay', () => 9 * 3600);
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV18ToV19(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 19;
    final day = (state['day'] as num?)?.round() ?? 0;
    final second = ((state['secondOfDay'] as num?)?.round() ?? 9 * 3600).clamp(0, 24 * 3600 - 1);
    state.putIfAbsent('time', () => {
          'absoluteGameMinutes': day * 24 * 60 + second ~/ 60,
          'lastRealSyncMillis': 0,
          'timeMode': 'normal',
          'activeActionId': null,
          'actionLabel': null,
          'actionRemainingGameSeconds': 0,
        });
    state.remove('secondOfDay');
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV19ToV20(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 20;
    final map = state['worldMap'] is Map
        ? Map<String, dynamic>.from(state['worldMap'] as Map)
        : <String, dynamic>{'lat': 40.99, 'lon': 29.03, 'currentBuildingId': 'store', 'ownedBuildingIds': <dynamic>[]};
    map.putIfAbsent('currentPoiId', () => null);
    map.putIfAbsent('discoveredPlaceIds', () => <dynamic>[]);
    map.putIfAbsent('activeRoute', () => null);
    state['worldMap'] = map;
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV20ToV21(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 21;
    final map = state['worldMap'] is Map
        ? Map<String, dynamic>.from(state['worldMap'] as Map)
        : <String, dynamic>{'lat': 40.99, 'lon': 29.03, 'currentBuildingId': 'store', 'ownedBuildingIds': <dynamic>[]};
    map.putIfAbsent('istanbulKartKurus', () => 0);
    final route = map['activeRoute'];
    if (route is Map) {
      final r = Map<String, dynamic>.from(route);
      r.putIfAbsent('startGameMinutes', () => 0);
      r.putIfAbsent('fromLat', () => map['lat'] ?? 40.99);
      r.putIfAbsent('fromLon', () => map['lon'] ?? 29.03);
      r.putIfAbsent('targetLat', () => map['lat'] ?? 40.99);
      r.putIfAbsent('targetLon', () => map['lon'] ?? 29.03);
      r.putIfAbsent('isPoi', () => map['currentPoiId'] != null);
      map['activeRoute'] = r;
    }
    state['worldMap'] = map;
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV21ToV22(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 22;
    final career = Map<String, dynamic>.from((state['career'] as Map?) ?? const {});
    career.putIfAbsent('salaryRaiseBps', () => 0);
    career.putIfAbsent('lastRaiseRequestDay', () => -1);
    career.putIfAbsent('raiseRequests', () => 0);
    career.putIfAbsent('weeklyLeaveDay', () => 7);
    career.putIfAbsent('lateCount', () => 0);
    career.putIfAbsent('lastLateDay', () => -1);
    state['career'] = career;
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV22ToV23(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 23;
    final social = Map<String, dynamic>.from((state['social'] as Map?) ?? const {});
    final player = Map<String, dynamic>.from((social['player'] as Map?) ?? const {});
    player.putIfAbsent('lastSleepMinutes', () => 480);
    social['player'] = player;
    state['social'] = social;
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV23ToV24(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 24;
    final career = Map<String, dynamic>.from((state['career'] as Map?) ?? const {});
    career.putIfAbsent('overtimeOfferDay', () => -1);
    career.putIfAbsent('overtimeOfferMinutes', () => 0);
    career.putIfAbsent('overtimeOfferPayKurus', () => 0);
    career.putIfAbsent('overtimeOfferJobId', () => null);
    career.putIfAbsent('overtimeAccepted', () => false);
    career.putIfAbsent('overtimeShiftsWorked', () => 0);
    career.putIfAbsent('overtimeEarnedKurus', () => 0);
    state['career'] = career;
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV24ToV25(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 25;
    final social = Map<String, dynamic>.from((state['social'] as Map?) ?? const {});
    final player = Map<String, dynamic>.from((social['player'] as Map?) ?? const {});
    player.putIfAbsent('firstName', () => '');
    player.putIfAbsent('lastName', () => '');
    player.putIfAbsent('birthDate', () => '');
    social['player'] = player;
    state['social'] = social;
    final worldMap = Map<String, dynamic>.from((state['worldMap'] as Map?) ?? const {});
    worldMap.putIfAbsent('abonmanUntilDay', () => 0);
    state['worldMap'] = worldMap;
    return {...head, 'state': state};
  }

  static Map<String, dynamic> _migrateV25ToV26(Map<String, dynamic> head) {
    final state = Map<String, dynamic>.from(head['state'] as Map);
    state['stateVersion'] = 26;
    final worldMap = Map<String, dynamic>.from((state['worldMap'] as Map?) ?? const {});
    worldMap.putIfAbsent('homeBuildingId', () => null);
    state['worldMap'] = worldMap;
    return {...head, 'state': state};
  }

  static int? peekRevision(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map && (decoded['formatVersion'] as num?)?.round() == currentFormatVersion) {
        return (decoded['revision'] as num?)?.round();
      }
    } catch (_) {
      // Bozuk kayıt: çağıran yedek başlığı deneyecek.
    }
    return null;
  }
}
