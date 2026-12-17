class Branch {
  const Branch({required this.id, required this.name, this.isMain = false});

  factory Branch.fromJson(Map<String, dynamic> json) => Branch(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String? ?? '',
        isMain: json['is_main'] as bool? ?? false,
      );

  final int id;
  final String name;
  final bool isMain;
}

class OrganizationSettings {
  const OrganizationSettings({
    required this.name,
    this.currency = 'PHP',
    this.timezone = 'Asia/Manila',
    this.logoUrl,
  });

  factory OrganizationSettings.fromJson(Map<String, dynamic> json) =>
      OrganizationSettings(
        name: json['name'] as String? ?? '',
        currency: json['currency'] as String? ?? 'PHP',
        timezone: json['timezone'] as String? ?? 'Asia/Manila',
        logoUrl: json['logo_url'] as String?,
      );

  final String name;
  final String currency;
  final String timezone;
  final String? logoUrl;
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    this.body = '',
    this.type = 'info',
    this.loanId,
    this.paymentId,
    this.read = false,
    this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id']?.toString() ?? '',
        title: json['title'] as String? ?? '',
        body: json['body'] as String? ?? '',
        type: json['type'] as String? ?? 'info',
        loanId: (json['loan_id'] as num?)?.toInt(),
        paymentId: (json['payment_id'] as num?)?.toInt(),
        read: json['read_at'] != null || (json['read'] as bool? ?? false),
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? '')
            ?.toLocal(),
      );

  final String id;
  final String title;
  final String body;
  final String type;
  final int? loanId;
  final int? paymentId;
  final bool read;
  final DateTime? createdAt;
}
