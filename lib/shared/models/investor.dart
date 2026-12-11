class Investor {
  const Investor({
    required this.id,
    required this.name,
    this.email,
    this.phone,
    this.status = 'active',
    this.totalCapital = 0,
    this.sharePercent = 0,
    this.profitEarned = 0,
    this.joinedAt,
  });

  factory Investor.fromJson(Map<String, dynamic> json) => Investor(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String? ?? '',
        email: json['email'] as String?,
        phone: json['phone'] as String?,
        status: json['status'] as String? ?? 'active',
        totalCapital: (json['total_capital'] as num?)?.toDouble() ?? 0,
        sharePercent: (json['share_percent'] as num?)?.toDouble() ?? 0,
        profitEarned: (json['profit_earned'] as num?)?.toDouble() ?? 0,
        joinedAt: DateTime.tryParse(json['created_at'] as String? ?? '')
            ?.toLocal(),
      );

  final int id;
  final String name;
  final String? email;
  final String? phone;
  final String status;
  final double totalCapital;
  final double sharePercent;
  final double profitEarned;
  final DateTime? joinedAt;
}

class CapitalTransaction {
  const CapitalTransaction({
    required this.id,
    required this.investorId,
    this.investorName = '',
    required this.type,
    required this.amount,
    this.status = 'posted',
    this.transactedAt,
    this.notes,
  });

  factory CapitalTransaction.fromJson(Map<String, dynamic> json) =>
      CapitalTransaction(
        id: (json['id'] as num).toInt(),
        investorId: (json['investor_id'] as num).toInt(),
        investorName: json['investor_name'] as String? ?? '',
        type: json['type'] as String? ?? 'contribution',
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
        status: json['status'] as String? ?? 'posted',
        transactedAt:
            DateTime.tryParse(json['transacted_at'] as String? ?? '')
                ?.toLocal(),
        notes: json['notes'] as String?,
      );

  final int id;
  final int investorId;
  final String investorName;
  final String type; // contribution | withdrawal
  final double amount;
  final String status;
  final DateTime? transactedAt;
  final String? notes;

  bool get isContribution => type == 'contribution';
}

class ProfitDistribution {
  const ProfitDistribution({
    required this.id,
    required this.investorId,
    this.investorName = '',
    required this.period,
    required this.amount,
    this.sharePercent = 0,
    this.status = 'pending',
    this.distributedAt,
  });

  factory ProfitDistribution.fromJson(Map<String, dynamic> json) =>
      ProfitDistribution(
        id: (json['id'] as num).toInt(),
        investorId: (json['investor_id'] as num).toInt(),
        investorName: json['investor_name'] as String? ?? '',
        period: json['period'] as String? ?? '',
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
        sharePercent: (json['share_percent'] as num?)?.toDouble() ?? 0,
        status: json['status'] as String? ?? 'pending',
        distributedAt:
            DateTime.tryParse(json['distributed_at'] as String? ?? '')
                ?.toLocal(),
      );

  final int id;
  final int investorId;
  final String investorName;
  final String period;
  final double amount;
  final double sharePercent;
  final String status;
  final DateTime? distributedAt;
}
