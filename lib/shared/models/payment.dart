class SchedulePaymentAllocation {
  const SchedulePaymentAllocation({
    required this.scheduleId,
    required this.amount,
  });

  factory SchedulePaymentAllocation.fromJson(Map<String, dynamic> json) =>
      SchedulePaymentAllocation(
        scheduleId: (json['schedule_id'] as num).toInt(),
        amount: (json['amount'] as num).toDouble(),
      );

  final int scheduleId;
  final double amount;

  Map<String, dynamic> toJson() => {
    'schedule_id': scheduleId,
    'amount': amount,
  };
}

class Payment {
  const Payment({
    required this.id,
    required this.receiptNo,
    required this.loanId,
    this.loanNo = '',
    this.borrowerName = '',
    required this.amount,
    this.principalPaid = 0,
    this.interestPaid = 0,
    this.penaltyPaid = 0,
    this.excessAmount = 0,
    this.remainingBalance,
    this.method = 'cash',
    this.status = 'posted',
    this.collectedBy = '',
    this.paidAt,
    this.notes,
    this.scheduleAllocations = const [],
  });

  factory Payment.fromJson(Map<String, dynamic> json) => Payment(
    id: (json['id'] as num).toInt(),
    receiptNo: json['receipt_no'] as String? ?? '',
    loanId: (json['loan_id'] as num).toInt(),
    loanNo: json['loan_no'] as String? ?? '',
    borrowerName: json['borrower_name'] as String? ?? '',
    amount: (json['amount'] as num?)?.toDouble() ?? 0,
    principalPaid: (json['principal_paid'] as num?)?.toDouble() ?? 0,
    interestPaid: (json['interest_paid'] as num?)?.toDouble() ?? 0,
    penaltyPaid: (json['penalty_paid'] as num?)?.toDouble() ?? 0,
    excessAmount: (json['excess_amount'] as num?)?.toDouble() ?? 0,
    remainingBalance: (json['remaining_balance'] as num?)?.toDouble(),
    method: json['method'] as String? ?? 'cash',
    status: json['status'] as String? ?? 'posted',
    collectedBy: json['collected_by_name'] as String? ?? '',
    paidAt: DateTime.tryParse(json['paid_at'] as String? ?? '')?.toLocal(),
    notes: json['notes'] as String?,
    scheduleAllocations: (json['schedule_allocations'] as List? ?? const [])
        .map(
          (item) => SchedulePaymentAllocation.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList(),
  );

  final int id;
  final String receiptNo;
  final int loanId;
  final String loanNo;
  final String borrowerName;
  final double amount;
  final double principalPaid;
  final double interestPaid;
  final double penaltyPaid;
  final double excessAmount;
  final double? remainingBalance;
  final String method;
  final String status;
  final String collectedBy;
  final DateTime? paidAt;
  final String? notes;
  final List<SchedulePaymentAllocation> scheduleAllocations;

  bool get isReversed => status == 'reversed';
}

/// Server-computed allocation preview before a payment is posted
/// (spec: preview → allocate → confirm → receipt).
class PaymentAllocationPreview {
  const PaymentAllocationPreview({
    required this.amount,
    required this.penalty,
    required this.interest,
    required this.principal,
    required this.excess,
    required this.remainingBalance,
    this.scheduleAllocations = const [],
  });

  factory PaymentAllocationPreview.fromJson(Map<String, dynamic> json) =>
      PaymentAllocationPreview(
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
        penalty: (json['penalty'] as num?)?.toDouble() ?? 0,
        interest: (json['interest'] as num?)?.toDouble() ?? 0,
        principal: (json['principal'] as num?)?.toDouble() ?? 0,
        excess: (json['excess'] as num?)?.toDouble() ?? 0,
        remainingBalance: (json['remaining_balance'] as num?)?.toDouble() ?? 0,
        scheduleAllocations: (json['schedule_allocations'] as List? ?? const [])
            .map(
              (item) => SchedulePaymentAllocation.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList(),
      );

  final double amount;
  final double penalty;
  final double interest;
  final double principal;
  final double excess;
  final double remainingBalance;
  final List<SchedulePaymentAllocation> scheduleAllocations;
}
