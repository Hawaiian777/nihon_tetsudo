/// Data reliability status (§23). Every displayed datum carries one.
library;

enum DataStatus {
  live('LIVE', 'ライブ', 0xFF39FF14, 'sensors'),
  scheduled('SCHEDULED', '時刻表', 0xFF00FFFF, 'schedule'),
  delayed('DELAYED', '遅延', 0xFFFFFF33, 'hourglass'),
  cancelled('CANCELLED', '運休', 0xFFFF3131, 'cancel'),
  estimated('ESTIMATED', '推定', 0xFFFF9933, 'calculate'),
  offline('OFFLINE', 'オフライン', 0xFF8A8A8A, 'offline'),
  outdated('OUTDATED', '期限切れ', 0xFFBC13FE, 'history'),
  unavailable('UNAVAILABLE', '情報なし', 0xFF8A8A8A, 'help'),
  suspended('SUSPENDED', '運転見合わせ', 0xFFFF3131, 'block');

  /// English label, Japanese label, default ARGB colour, icon key.
  final String en, ja, iconKey;
  final int defaultArgb;
  const DataStatus(this.en, this.ja, this.defaultArgb, this.iconKey);
}

/// Where a piece of information came from and how fresh it is.
class Provenance {
  final String providerId;
  final String attribution;
  final DateTime? fetchedAt; // UTC
  final DateTime? validUntil; // UTC
  final String? licence;

  const Provenance({
    required this.providerId,
    required this.attribution,
    this.fetchedAt,
    this.validUntil,
    this.licence,
  });

  bool isExpired(DateTime nowUtc) =>
      validUntil != null && nowUtc.isAfter(validUntil!);

  Map<String, Object?> toJson() => {
        'p': providerId,
        'a': attribution,
        if (fetchedAt != null) 'f': fetchedAt!.toIso8601String(),
        if (validUntil != null) 'v': validUntil!.toIso8601String(),
        if (licence != null) 'l': licence,
      };

  factory Provenance.fromJson(Map<String, Object?> j) => Provenance(
        providerId: j['p'] as String? ?? '',
        attribution: j['a'] as String? ?? '',
        fetchedAt: j['f'] != null ? DateTime.parse(j['f'] as String) : null,
        validUntil: j['v'] != null ? DateTime.parse(j['v'] as String) : null,
        licence: j['l'] as String?,
      );
}

/// A value paired with its status and provenance.
class Sourced<T> {
  final T? value;
  final DataStatus status;
  final Provenance? source;
  const Sourced(this.value, this.status, [this.source]);
  const Sourced.unavailable() : value = null, status = DataStatus.unavailable, source = null;
  bool get hasValue => value != null;
}
