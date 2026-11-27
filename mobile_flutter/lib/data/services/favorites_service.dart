import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/dio_client.dart';
import '../models/listing_models.dart';
import 'auth_service.dart';

class FavoritesState {
  const FavoritesState({
    this.ids = const <String>{},
    this.pending = const <String>{},
    this.ready = true,
  });

  final Set<String> ids;
  final Set<String> pending;
  final bool ready;

  bool has(String id) => ids.contains(id);
  bool isPending(String id) => !ready || pending.contains(id);

  FavoritesState copyWith({
    Set<String>? ids,
    Set<String>? pending,
    bool? ready,
  }) {
    return FavoritesState(
      ids: ids ?? this.ids,
      pending: pending ?? this.pending,
      ready: ready ?? this.ready,
    );
  }
}

/// Replicates `src/app/core/favorites/favorites.service.ts` reactively synced with `authProvider`.
class FavoritesNotifier extends Notifier<FavoritesState> {
  final Map<String, bool> _localChanges = {};
  String? _loadedOwnerId;

  @override
  FavoritesState build() {
    final ownerId = ref.watch(authProvider.select((s) => s.user?.userId));
    _localChanges.clear();
    _loadedOwnerId = ownerId;
    if (ownerId == null) {
      return const FavoritesState(ready: true);
    }
    Future.microtask(() => _loadIds(ownerId));
    return const FavoritesState(ready: false);
  }

  Future<void> _loadIds(String ownerId) async {
    try {
      final dio = ref.read(dioProvider);
      final response = await dio.get<List<dynamic>>('/favorites/ids');
      if (_loadedOwnerId != ownerId) return;
      final saved = (response.data ?? const []).map((e) => e.toString()).toSet();
      _localChanges.forEach((id, isSaved) {
        if (isSaved) {
          saved.add(id);
        } else {
          saved.remove(id);
        }
      });
      state = state.copyWith(ids: saved, ready: true);
    } catch (_) {
      if (_loadedOwnerId == ownerId) {
        state = state.copyWith(ready: true);
      }
    }
  }

  Future<List<Listing>> list({required String language, required int offset}) async {
    final dio = ref.read(dioProvider);
    final response = await dio.get<List<dynamic>>(
      '/favorites',
      queryParameters: {'language': language, 'offset': offset},
    );
    return (response.data ?? const [])
        .map((e) => Listing.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<void> setSaved(String listingId, bool saved) async {
    final ownerId = ref.read(authProvider).user?.userId;
    if (ownerId == null || state.pending.contains(listingId)) return;

    state = state.copyWith(pending: {...state.pending, listingId});
    final dio = ref.read(dioProvider);
    final path = '/favorites/${Uri.encodeComponent(listingId)}';
    try {
      if (saved) {
        await dio.put<void>(path);
      } else {
        await dio.delete<void>(path);
      }
      if (ref.read(authProvider).user?.userId != ownerId) return;
      if (!state.ready) _localChanges[listingId] = saved;
      final nextIds = Set<String>.from(state.ids);
      if (saved) {
        nextIds.add(listingId);
      } else {
        nextIds.remove(listingId);
      }
      state = state.copyWith(ids: nextIds);
    } finally {
      if (ref.read(authProvider).user?.userId == ownerId) {
        final nextPending = Set<String>.from(state.pending)..remove(listingId);
        state = state.copyWith(pending: nextPending);
      }
    }
  }
}

final favoritesProvider = NotifierProvider<FavoritesNotifier, FavoritesState>(
  FavoritesNotifier.new,
);
