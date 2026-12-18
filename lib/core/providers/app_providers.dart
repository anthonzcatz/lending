import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_client.dart';
import '../storage/token_storage.dart';

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());

/// Aggregate backend data revision observed by [RealtimeSync]. Data
/// providers watch this value so a change made by another user triggers
/// an automatic refetch without losing the current screen or scroll state.
final syncRevisionProvider = StateProvider<String?>((ref) => null);
