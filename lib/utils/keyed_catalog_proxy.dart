import 'package:flutter/foundation.dart';

import '../config/catalog_proxy_config.dart';

/// Hôtes dont le Worker injecte le secret. Le client Web n'envoie aucune clé.
const keyedCatalogHosts = {
  'api.discogs.com',
  'api.themoviedb.org',
  'rebrickable.com',
  'www.rebrickable.com',
  'api.swu-db.com',
};

const _secretQueryKeys = {'api_key', 'key', 'token'};

/// URI d'appel catalogue.
///
/// Hors Web : l'URL d'origine. Sur Web : le proxy Cloudflare, après avoir
/// retiré toute clé éventuellement présente dans la query.
Uri catalogApiUri(Uri target, {bool? web}) {
  final onWeb = web ?? kIsWeb;
  if (!onWeb) return target;
  final host = target.host.toLowerCase();
  if (!keyedCatalogHosts.contains(host)) return target;

  final kept = <String, String>{
    for (final entry in target.queryParameters.entries)
      if (!_secretQueryKeys.contains(entry.key.toLowerCase()))
        entry.key: entry.value,
  };
  final cleaned = target.replace(queryParameters: kept.isEmpty ? null : kept);
  return buildCatalogProxyUri(cleaned.toString());
}

/// Sur le Web, le proxy suffit : aucune clé client n'est requise.
bool catalogUsesServerSecret({bool? web}) {
  final onWeb = web ?? kIsWeb;
  return onWeb && usesCloudflareCatalogProxy;
}
