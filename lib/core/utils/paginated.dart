/// Laravel paginator envelope decoded into a typed result.
class Paginated<T> {
  const Paginated({
    required this.items,
    required this.page,
    required this.perPage,
    required this.total,
    required this.lastPage,
  });

  factory Paginated.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) decode,
  ) {
    final data = (json['data'] as List? ?? const [])
        .map((e) => decode(e as Map<String, dynamic>))
        .toList();
    final meta = json['meta'] as Map<String, dynamic>? ?? json;
    return Paginated(
      items: data,
      page: (meta['current_page'] as num?)?.toInt() ?? 1,
      perPage: (meta['per_page'] as num?)?.toInt() ?? data.length,
      total: (meta['total'] as num?)?.toInt() ?? data.length,
      lastPage: (meta['last_page'] as num?)?.toInt() ?? 1,
    );
  }

  const Paginated.empty()
      : items = const [],
        page = 1,
        perPage = 0,
        total = 0,
        lastPage = 1;

  final List<T> items;
  final int page;
  final int perPage;
  final int total;
  final int lastPage;

  bool get hasMore => page < lastPage;
}
