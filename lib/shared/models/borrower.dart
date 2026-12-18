class Borrower {
  const Borrower({
    required this.id,
    required this.referenceNo,
    required this.firstName,
    required this.lastName,
    this.middleName,
    this.branchId,
    this.phone,
    this.email,
    this.address,
    this.status = 'active',
    this.riskLevel = 'normal',
    this.notes,
    this.activeLoans = 0,
    this.totalOutstanding = 0,
    this.createdAt,
  });

  factory Borrower.fromJson(Map<String, dynamic> json) => Borrower(
        id: (json['id'] as num).toInt(),
        referenceNo: json['reference_no'] as String? ?? '',
        firstName: json['first_name'] as String? ?? '',
        lastName: json['last_name'] as String? ?? '',
        middleName: json['middle_name'] as String?,
        branchId: (json['branch_id'] as num?)?.toInt(),
        phone: json['phone'] as String?,
        email: json['email'] as String?,
        address: json['address'] as String?,
        status: json['status'] as String? ?? 'active',
        riskLevel: json['risk_level'] as String? ?? 'normal',
        notes: json['notes'] as String?,
        activeLoans: (json['active_loans_count'] as num?)?.toInt() ??
            (json['active_loans'] as num?)?.toInt() ??
            0,
        totalOutstanding:
            (json['total_outstanding'] as num?)?.toDouble() ?? 0,
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? '')
            ?.toLocal(),
      );

  final int id;
  final String referenceNo;
  final String firstName;
  final String lastName;
  final String? middleName;
  final int? branchId;
  final String? phone;
  final String? email;
  final String? address;
  final String status;
  final String riskLevel;
  final String? notes;
  final int activeLoans;
  final double totalOutstanding;
  final DateTime? createdAt;

  String get fullName =>
      [firstName, middleName, lastName]
          .where((p) => p != null && p.isNotEmpty)
          .join(' ');
  String get initials =>
      '${firstName.isEmpty ? '' : firstName[0]}${lastName.isEmpty ? '' : lastName[0]}'
          .toUpperCase();

  Map<String, dynamic> toJson() => {
        'first_name': firstName,
        'last_name': lastName,
        'middle_name': middleName,
        'branch_id': branchId,
        'phone': phone,
        'email': email,
        'address': address,
        'notes': notes,
      };
}

class BorrowerDocument {
  const BorrowerDocument({
    required this.id,
    required this.borrowerId,
    required this.name,
    required this.type,
    this.sizeBytes,
    this.uploadedAt,
  });

  factory BorrowerDocument.fromJson(Map<String, dynamic> json) =>
      BorrowerDocument(
        id: (json['id'] as num).toInt(),
        borrowerId: (json['borrower_id'] as num).toInt(),
        name: json['name'] as String? ?? '',
        type: json['type'] as String? ?? 'document',
        sizeBytes: (json['size_bytes'] as num?)?.toInt(),
        uploadedAt: DateTime.tryParse(json['created_at'] as String? ?? '')
            ?.toLocal(),
      );

  final int id;
  final int borrowerId;
  final String name;
  final String type;
  final int? sizeBytes;
  final DateTime? uploadedAt;
}
