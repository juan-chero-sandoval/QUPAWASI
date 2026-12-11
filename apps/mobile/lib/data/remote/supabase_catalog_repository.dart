import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/remote_catalog.dart';
import 'supabase_account_repository.dart';

class SupabaseCatalogRepository implements RemoteCatalogRepository {
  SupabaseCatalogRepository(this._client, String userId)
    : _account = SupabaseAccountRepository(_client, userId);
  final SupabaseClient _client;
  final SupabaseAccountRepository _account;

  Future<T> _admin<T>(Future<T> Function() operation) async {
    final profile = await _account.profile();
    if (profile['role'] != 'admin') {
      throw const AccountFailure(
        'Solo una cuenta administradora puede editar el catálogo.',
      );
    }
    // A switch of account while awaiting the role must not use the new session.
    if (_client.auth.currentUser?.id != _account.userId) {
      throw const AccountFailure('La cuenta cambió. Vuelve a iniciar sesión.');
    }
    return operation().timeout(const Duration(seconds: 15));
  }

  String _table(RemoteCatalogKind kind) =>
      kind == RemoteCatalogKind.points ? 'recycle_points' : 'rewards';
  String _columns(RemoteCatalogKind kind) => kind == RemoteCatalogKind.points
      ? 'id,name,note,hours,lat,lng,enabled,mobile_revision'
      : 'id,title,detail,partner,cost,stock,category_id,icon,enabled,mobile_revision';
  RemoteCatalogItem _item(Map<String, dynamic> row) => RemoteCatalogItem(
    row['id'] as String,
    (row['mobile_revision'] as num).toInt(),
    row,
  );

  @override
  Future<List<RemoteCatalogItem>> list(RemoteCatalogKind kind) =>
      _admin(() async {
        final rows = await _client
            .from(_table(kind))
            .select(_columns(kind))
            .order(kind == RemoteCatalogKind.points ? 'name' : 'title');
        return rows.map(_item).toList(growable: false);
      });

  @override
  Future<RemoteCatalogItem?> get(RemoteCatalogKind kind, String id) =>
      _admin(() async {
        final row = await _client
            .from(_table(kind))
            .select(_columns(kind))
            .eq('id', id)
            .maybeSingle();
        return row == null ? null : _item(row);
      });

  @override
  Future<Map<String, String>> categories() => _admin(() async {
    final rows = await _client
        .from('categories')
        .select('id,name')
        .order('name');
    return {for (final row in rows) row['id'] as String: row['name'] as String};
  });

  @override
  Future<void> save(
    String id,
    int? revision,
    RemoteCatalogInput input,
  ) => _admin(() async {
    await _client.rpc(
      'mobile_admin_save_${input.kind == RemoteCatalogKind.points ? 'point' : 'reward'}',
      params: {
        'p_id': id,
        'p_expected_revision': revision,
        'p_document': input.values,
      },
    );
  });

  @override
  Future<bool> delete(RemoteCatalogKind kind, String id, int revision) =>
      _admin(() async {
        final result = await _client.rpc(
          'mobile_admin_delete_catalog',
          params: {
            'p_kind': kind.name,
            'p_id': id,
            'p_expected_revision': revision,
          },
        );
        return result == 'disabled';
      });
}
