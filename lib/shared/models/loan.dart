import '../../core/utils/api_date.dart';

class LoanProduct {
  const LoanProduct({
    required this.id,
    required this.name,
    this.description,
    this.interestRate = 0,
    this.interestType = 'flat',
    this.termMonths = 0,
    this.minAmount = 0,
    this.maxAmount = 0,
    this.penaltyRate = 0,
    this.isActive = true,
  });

  factory LoanProduct.fromJson(Map<String, dynamic> json) => LoanProduct(
    id: (json['id'] as num).toInt(),
    name: json['name'] as String? ?? '',
    description: json['description'] as String?,
    interestRate: (json['interest_rate'] as num?)?.toDouble() ?? 0,
    interestType: json['interest_type'] as String? ?? 'flat',
    termMonths: (json['term_months'] as num?)?.toInt() ?? 0,
    minAmount: (json['min_amount'] as num?)?.toDouble() ?? 0,
    maxAmount: (json['max_amount'] as num?)?.toDouble() ?? 0,
    penaltyRate: (json['penalty_rate'] as num?)?.toDouble() ?? 0,
    isActive: json['is_active'] as bool? ?? true,
  );

  final int id;
  final String name;
  final String? description;
  final double interestRate;
  final String interestType;
  final int termMonths;
  final double minAmount;
  final double maxAmount;
  final double penaltyRate;
  final bool isActive;
}

class Loan {
  const Loan({
    required this.id,
    required this.loanNo,
    required this.borrowerId,
    this.borrowerName = '',
    this.productName = '',
    this.principal = 0,
    this.interestRate = 0,
    this.interestAmount = 0,
    this.totalPayable = 0,
    this.outstandingPrincipal = 0,
    this.outstandingInterest = 0,
    this.outstandingPenalty = 0,
    this.termMonths = 0,
    this.status = 'pending',
    this.disbursedAt,
    this.plannedDisbursementDate,
    this.repaymentFrequency = 'monthly',
    this.repaymentDayOfMonth,
    this.firstPaymentDate,
    this.maturityDate,
    this.nextDueDate,
    this.nextDueAmount = 0,
    this.branchName,
    this.writtenOffAt,
    this.writeOffReason,
    this.comakerName,
    this.comakerPhone,
    this.comakerRelation,
    this.collateralType,
    this.collateralDescription,
    this.collateralValue,
  });

  factory Loan.fromJson(Map<String, dynamic> json) => Loan(
    id: (json['id'] as num).toInt(),
    loanNo: json['loan_no'] as String? ?? '',
    borrowerId: (json['borrower_id'] as num).toInt(),
    borrowerName:
        json['borrower_name'] as String? ??
        (json['borrower'] as Map?)?['name'] as String? ??
        '',
    productName:
        json['product_name'] as String? ??
        (json['product'] as Map?)?['name'] as String? ??
        '',
    principal: (json['principal'] as num?)?.toDouble() ?? 0,
    interestRate: (json['interest_rate'] as num?)?.toDouble() ?? 0,
    interestAmount: (json['interest_amount'] as num?)?.toDouble() ?? 0,
    totalPayable: (json['total_payable'] as num?)?.toDouble() ?? 0,
    outstandingPrincipal:
        (json['outstanding_principal'] as num?)?.toDouble() ?? 0,
    outstandingInterest:
        (json['outstanding_interest'] as num?)?.toDouble() ?? 0,
    outstandingPenalty: (json['outstanding_penalty'] as num?)?.toDouble() ?? 0,
    termMonths: (json['term_months'] as num?)?.toInt() ?? 0,
    status: json['status'] as String? ?? 'pending',
    disbursedAt: parseApiDate(json['disbursed_at']),
    plannedDisbursementDate: parseApiDate(json['planned_disbursement_date']),
    repaymentFrequency: json['repayment_frequency'] as String? ?? 'monthly',
    repaymentDayOfMonth: (json['repayment_day_of_month'] as num?)?.toInt(),
    firstPaymentDate: parseApiDate(json['first_payment_date']),
    maturityDate: parseApiDate(json['maturity_date']),
    nextDueDate: parseApiDate(json['next_due_date']),
    nextDueAmount: (json['next_due_amount'] as num?)?.toDouble() ?? 0,
    branchName: json['branch_name'] as String?,
    writtenOffAt: DateTime.tryParse(
      json['written_off_at'] as String? ?? '',
    )?.toLocal(),
    writeOffReason: json['write_off_reason'] as String?,
    comakerName: json['comaker_name'] as String?,
    comakerPhone: json['comaker_phone'] as String?,
    comakerRelation: json['comaker_relation'] as String?,
    collateralType: json['collateral_type'] as String?,
    collateralDescription: json['collateral_description'] as String?,
    collateralValue: (json['collateral_value'] as num?)?.toDouble(),
  );

  final int id;
  final String loanNo;
  final int borrowerId;
  final String borrowerName;
  final String productName;
  final double principal;
  final double interestRate;
  final double interestAmount;
  final double totalPayable;
  final double outstandingPrincipal;
  final double outstandingInterest;
  final double outstandingPenalty;
  final int termMonths;
  final String status;
  final DateTime? disbursedAt;
  final DateTime? plannedDisbursementDate;
  final String repaymentFrequency;
  final int? repaymentDayOfMonth;
  final DateTime? firstPaymentDate;
  final DateTime? maturityDate;
  final DateTime? nextDueDate;
  final double nextDueAmount;
  final String? branchName;
  final DateTime? writtenOffAt;
  final String? writeOffReason;
  final String? comakerName;
  final String? comakerPhone;
  final String? comakerRelation;
  final String? collateralType;
  final String? collateralDescription;
  final double? collateralValue;

  double get outstandingTotal =>
      outstandingPrincipal + outstandingInterest + outstandingPenalty;
  double get paidAmount => totalPayable - outstandingTotal;
  double get progress =>
      totalPayable <= 0 ? 0 : (paidAmount / totalPayable).clamp(0, 1);
  bool get isOverdue =>
      nextDueDate != null &&
      nextDueAmount > 0 &&
      nextDueDate!.isBefore(DateTime.now()) &&
      status == 'active';
}

class LoanSchedule {
  const LoanSchedule({
    required this.id,
    required this.loanId,
    required this.installmentNo,
    required this.dueDate,
    required this.amountDue,
    this.principalDue = 0,
    this.interestDue = 0,
    this.amountPaid = 0,
    this.status = 'pending',
    this.originalAmountDue,
    this.restructuredAt,
  });

  factory LoanSchedule.fromJson(Map<String, dynamic> json) => LoanSchedule(
    id: (json['id'] as num).toInt(),
    loanId: (json['loan_id'] as num).toInt(),
    installmentNo: (json['installment_no'] as num?)?.toInt() ?? 0,
    dueDate: parseApiDate(json['due_date']) ?? DateTime(1970),
    amountDue: (json['amount_due'] as num?)?.toDouble() ?? 0,
    principalDue: (json['principal_due'] as num?)?.toDouble() ?? 0,
    interestDue: (json['interest_due'] as num?)?.toDouble() ?? 0,
    amountPaid: (json['amount_paid'] as num?)?.toDouble() ?? 0,
    status: json['status'] as String? ?? 'pending',
    originalAmountDue: (json['original_amount_due'] as num?)?.toDouble(),
    restructuredAt: json['restructured_at'] == null
        ? null
        : DateTime.tryParse(json['restructured_at'] as String),
  );

  final int id;
  final int loanId;
  final int installmentNo;
  final DateTime dueDate;
  final double amountDue;
  final double principalDue;
  final double interestDue;
  final double amountPaid;
  final String status;
  final double? originalAmountDue;
  final DateTime? restructuredAt;

  double get balance => amountDue - amountPaid;
  bool get isRestructured => status == 'restructured' || restructuredAt != null;
  bool get isOverdue =>
      balance > 0 &&
      dueDate.isBefore(DateTime.now()) &&
      status != 'paid' &&
      !isRestructured;
}
