class PromiseToPay {
  const PromiseToPay({
    required this.id,
    required this.loanId,
    required this.borrowerId,
    this.borrowerName = '',
    this.loanNo = '',
    required this.promisedDate,
    this.amount,
    this.note = '',
    this.status = 'open',
    this.createdBy,
    this.createdAt,
  });

  factory PromiseToPay.fromJson(Map<String, dynamic> json) => PromiseToPay(
        id: (json['id'] as num).toInt(),
        loanId: (json['loan_id'] as num).toInt(),
        borrowerId: (json['borrower_id'] as num).toInt(),
        borrowerName: json['borrower_name'] as String? ?? '',
        loanNo: json['loan_no'] as String? ?? '',
        promisedDate:
            DateTime.tryParse(json['promised_date'] as String? ?? '') ??
                DateTime.now(),
        amount: (json['amount'] as num?)?.toDouble(),
        note: json['note'] as String? ?? '',
        status: json['status'] as String? ?? 'open',
        createdBy: (json['created_by'] as num?)?.toInt(),
        createdAt:
            DateTime.tryParse(json['created_at'] as String? ?? '')?.toLocal(),
      );

  final int id;
  final int loanId;
  final int borrowerId;
  final String borrowerName;
  final String loanNo;
  final DateTime promisedDate;
  final double? amount;
  final String note;
  final String status;
  final int? createdBy;
  final DateTime? createdAt;

  bool get isOpen => status == 'open';
}
