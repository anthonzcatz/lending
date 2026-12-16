class Account {
  const Account({
    required this.id,
    required this.code,
    required this.name,
    required this.type,
    this.balance = 0,
    this.isActive = true,
  });

  factory Account.fromJson(Map<String, dynamic> json) => Account(
        id: (json['id'] as num).toInt(),
        code: json['code'] as String? ?? '',
        name: json['name'] as String? ?? '',
        type: json['type'] as String? ?? 'asset',
        balance: (json['balance'] as num?)?.toDouble() ?? 0,
        isActive: json['is_active'] as bool? ?? true,
      );

  final int id;
  final String code;
  final String name;
  final String type; // asset | liability | equity | income | expense
  final double balance;
  final bool isActive;
}

/// The API eager-loads account relations as nested objects in some
/// endpoints and plain strings in others — normalize both shapes.
String _accountName(dynamic value) {
  if (value is Map) {
    final code = value['code']?.toString() ?? '';
    final name = value['name']?.toString() ?? '';
    if (code.isNotEmpty && name.isNotEmpty) return '$code · $name';
    return name.isNotEmpty ? name : code;
  }
  return value as String? ?? '';
}

class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.entryNo,
    required this.date,
    this.description = '',
    this.debitAccount = '',
    this.creditAccount = '',
    this.amount = 0,
    this.status = 'posted',
  });

  factory JournalEntry.fromJson(Map<String, dynamic> json) => JournalEntry(
        id: (json['id'] as num).toInt(),
        entryNo: json['entry_no'] as String? ?? '',
        date: DateTime.tryParse(json['date'] as String? ?? '')?.toLocal() ??
            DateTime(1970),
        description: json['description'] as String? ?? '',
        debitAccount: _accountName(json['debit_account']),
        creditAccount: _accountName(json['credit_account']),
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
        status: json['status'] as String? ?? 'posted',
      );

  final int id;
  final String entryNo;
  final DateTime date;
  final String description;
  final String debitAccount;
  final String creditAccount;
  final double amount;
  final String status;
}

class Expense {
  const Expense({
    required this.id,
    required this.category,
    required this.amount,
    required this.date,
    this.description = '',
    this.vendor,
    this.status = 'posted',
    this.recordedBy = '',
  });

  factory Expense.fromJson(Map<String, dynamic> json) => Expense(
        id: (json['id'] as num).toInt(),
        category: json['category'] as String? ?? 'general',
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
        date: DateTime.tryParse(json['date'] as String? ?? '')?.toLocal() ??
            DateTime(1970),
        description: json['description'] as String? ?? '',
        vendor: json['vendor'] as String?,
        status: json['status'] as String? ?? 'posted',
        recordedBy: json['recorded_by_name'] as String? ?? '',
      );

  final int id;
  final String category;
  final double amount;
  final DateTime date;
  final String description;
  final String? vendor;
  final String status;
  final String recordedBy;
}

class BankAccount {
  const BankAccount({
    required this.id,
    required this.bankName,
    required this.accountName,
    required this.accountNo,
    this.balance = 0,
    this.lastReconciledAt,
  });

  factory BankAccount.fromJson(Map<String, dynamic> json) => BankAccount(
        id: (json['id'] as num).toInt(),
        bankName: json['bank_name'] as String? ?? '',
        accountName: json['account_name'] as String? ?? '',
        accountNo: json['account_no'] as String? ?? '',
        balance: (json['balance'] as num?)?.toDouble() ?? 0,
        lastReconciledAt:
            DateTime.tryParse(json['last_reconciled_at'] as String? ?? '')
                ?.toLocal(),
      );

  final int id;
  final String bankName;
  final String accountName;
  final String accountNo;
  final double balance;
  final DateTime? lastReconciledAt;

  String get maskedAccountNo =>
      accountNo.length <= 4 ? accountNo : '****${accountNo.substring(accountNo.length - 4)}';
}
