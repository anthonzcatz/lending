/// Standard query params shared by all list endpoints:
/// search (debounced), filters, sort, pagination.
class ListQuery {
  const ListQuery({
    this.search = '',
    this.page = 1,
    this.filters = const {},
    this.sortBy,
    this.sortDir = 'desc',
  });

  final String search;
  final int page;
  final Map<String, String> filters;
  final String? sortBy;
  final String sortDir;

  Map<String, dynamic> toQuery() => {
        if (search.isNotEmpty) 'search': search,
        'page': page,
        if (sortBy != null) 'sort_by': sortBy,
        'sort_dir': sortDir,
        ...filters,
      };

  ListQuery copyWith({
    String? search,
    int? page,
    Map<String, String>? filters,
    String? sortBy,
    String? sortDir,
  }) =>
      ListQuery(
        search: search ?? this.search,
        page: page ?? this.page,
        filters: filters ?? this.filters,
        sortBy: sortBy ?? this.sortBy,
        sortDir: sortDir ?? this.sortDir,
      );
}
