import '../utils/boardgame_display.dart';
import '../utils/lego_build_progress.dart';
import 'collection_category.dart';
import '../utils/tech_warranty.dart';
import 'book_subcategory.dart';
import 'card_physical_lang.dart';
import 'card_subcategory.dart';
import 'figure_line.dart';
import 'movie_watch_status.dart';
import 'sneaker_wear.dart';
import '../utils/videogame_metadata.dart';
import 'miniature_system.dart';
import 'paint_status.dart';
import 'spirit_kind.dart';
import 'tech_subcategory.dart';
import 'collection_item.dart';

enum CardCondition {
  mint,
  nearMint,
  excellent,
  good,
  played,
  poor;

  String get dbValue => switch (this) {
        CardCondition.mint => 'mint',
        CardCondition.nearMint => 'near_mint',
        CardCondition.excellent => 'excellent',
        CardCondition.good => 'good',
        CardCondition.played => 'played',
        CardCondition.poor => 'poor',
      };

  String get label => switch (this) {
        CardCondition.mint => 'Mint',
        CardCondition.nearMint => 'Near Mint',
        CardCondition.excellent => 'Excellent',
        CardCondition.good => 'Good',
        CardCondition.played => 'Played',
        CardCondition.poor => 'Poor',
      };

  static CardCondition fromDbValue(String? v) {
    if (v == null) return CardCondition.good;
    return CardCondition.values.firstWhere(
      (e) => e.dbValue == v,
      orElse: () => CardCondition.good,
    );
  }
}

enum GradingCompany {
  psa,
  pca,
  bgs,
  other;

  String get dbValue => name;

  String get label => switch (this) {
        GradingCompany.psa => 'PSA',
        GradingCompany.pca => 'PCA',
        GradingCompany.bgs => 'BGS',
        GradingCompany.other => 'Autre',
      };

  static GradingCompany fromDbValue(String? v) {
    if (v == null) return GradingCompany.psa;
    return GradingCompany.values.firstWhere(
      (e) => e.dbValue == v,
      orElse: () => GradingCompany.other,
    );
  }
}

enum MediaFormat {
  vinyl,
  cd,
  cassette;

  String get dbValue => name;

  String get label => switch (this) {
        MediaFormat.vinyl => 'Vinyle',
        MediaFormat.cd => 'CD',
        MediaFormat.cassette => 'Cassette',
      };

  static MediaFormat fromDbValue(String? v) {
    if (v == null) return MediaFormat.vinyl;
    return MediaFormat.values.firstWhere(
      (e) => e.dbValue == v,
      orElse: () => MediaFormat.vinyl,
    );
  }
}

/// Support physique d'un film (stocké dans `metadata.physical_format`).
enum MoviePhysicalFormat {
  bluray,
  dvd,
  steelbook,
  other;

  String get dbValue => name;

  String get label => switch (this) {
        MoviePhysicalFormat.bluray => 'Blu-ray',
        MoviePhysicalFormat.dvd => 'DVD',
        MoviePhysicalFormat.steelbook => 'Steelbook',
        MoviePhysicalFormat.other => 'Autre',
      };

  static MoviePhysicalFormat fromDbValue(String? v) {
    final raw = v?.trim().toLowerCase();
    if (raw == null || raw.isEmpty || raw == 'physical') {
      return MoviePhysicalFormat.bluray;
    }
    if (raw == 'blu-ray' || raw == 'blu_ray' || raw == 'br') {
      return MoviePhysicalFormat.bluray;
    }
    return MoviePhysicalFormat.values.firstWhere(
      (e) => e.dbValue == raw,
      orElse: () => MoviePhysicalFormat.other,
    );
  }
}

enum PressingType {
  original,
  reissue;

  String get dbValue => name;

  String get label => switch (this) {
        PressingType.original => 'Original',
        PressingType.reissue => 'Rééd.',
      };

  String get longLabel => switch (this) {
        PressingType.original => 'Pressage original',
        PressingType.reissue => 'Réédition',
      };

  static PressingType fromDbValue(String? v) {
    if (v == null) return PressingType.original;
    return PressingType.values.firstWhere(
      (e) => e.dbValue == v,
      orElse: () => PressingType.original,
    );
  }
}

/// Champs spécifiques stockés en JSON (`metadata`) dans Supabase.
class CategoryMetadata {
  static Map<String, dynamic>? parse(dynamic raw) {
    if (raw == null) return null;
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return null;
  }

  static String? subtitle(CollectionItem item) {
    switch (item.category) {
      case CollectionCategory.boardgame:
        final parts = <String>[];
        final players = formatPlayerCount(item.minPlayers, item.maxPlayers);
        if (players != null) parts.add(players);
        final time = formatPlayingTime(item.playingTime);
        if (time != null) parts.add(time);
        return parts.isEmpty ? null : parts.join(' · ');
      case CollectionCategory.book:
        final author = item.metadata?['author'] as String?;
        if (author != null && author.isNotEmpty) return author;
        if (item.subcategory != null) {
          return BookSubcategory.fromDbValue(item.subcategory).label;
        }
        return null;
      case CollectionCategory.card:
        if (item.subcategory != null) {
          return CardSubcategory.fromDbValue(item.subcategory).label;
        }
        return null;
      case CollectionCategory.car:
        final km = item.metadata?['mileage_km'];
        if (km != null) return '$km km';
        return null;
      case CollectionCategory.media:
        final artistRaw = item.metadata?['artist']?.toString() ?? '';
        final artist = artistRaw
            .replaceFirst(RegExp(r'\*+$'), '')
            .replaceFirst(RegExp(r'\s*\(\d+\)\s*$'), '')
            .trim();
        final fmtLabel = MediaFormat.fromDbValue(
          item.metadata?['format']?.toString(),
        ).label;
        if (artist.isNotEmpty) return '$artist · $fmtLabel';
        return fmtLabel;
      case CollectionCategory.lego:
        final parts = <String>[];
        final kind = item.metadata?['lego_kind']?.toString();
        if (kind == 'maquette') {
          parts.add('Maquette');
        } else {
          final setNum = item.metadata?['set_number']?.toString();
          if (setNum != null && setNum.isNotEmpty) parts.add('Set $setNum');
        }
        final build = legoBuildProgress(item.metadata);
        if (build != null) {
          parts.add(build >= 100 ? 'Monté' : 'Monté $build %');
        }
        return parts.isEmpty ? null : parts.join(' · ');
      case CollectionCategory.watch:
        final brand = item.metadata?['brand']?.toString();
        final model = item.metadata?['model']?.toString();
        if (brand != null && brand.isNotEmpty) {
          if (model != null && model.isNotEmpty) return '$brand · $model';
          return brand;
        }
        return model;
      case CollectionCategory.videogame:
        final platform = item.metadata?['platform']?.toString();
        final playtime = videogamePlaytimeLabel(item.metadata);
        final parts = <String>[
          if (platform != null && platform.isNotEmpty) platform,
          if (playtime != 'Pas encore chronométré') playtime,
        ];
        return parts.isEmpty ? null : parts.join(' · ');
      case CollectionCategory.movie:
        final fmt = MoviePhysicalFormat.fromDbValue(
          item.metadata?['physical_format']?.toString(),
        );
        final watch = MovieWatchStatus.fromDbValue(
          item.metadata?['watch_status']?.toString(),
        );
        final year = item.metadata?['year']?.toString().trim();
        final yearOrig = item.metadata?['year_original']?.toString().trim();
        final y = (year != null && year.isNotEmpty)
            ? year
            : (yearOrig != null && yearOrig.isNotEmpty ? yearOrig : null);
        final parts = <String>[
          fmt.label,
          ?y,
          watch.shortLabel,
        ];
        return parts.join(' · ');
      case CollectionCategory.wildlife:
        return item.metadata?['scientific_name']?.toString();
      case CollectionCategory.restaurant:
        final addr = item.metadata?['address']?.toString();
        if (addr != null && addr.isNotEmpty) return addr;
        return item.metadata?['city']?.toString();
      case CollectionCategory.tech:
        final brand = item.metadata?['brand']?.toString();
        final model = item.metadata?['model']?.toString();
        final parts = <String>[];
        if (item.subcategory != null) {
          parts.add(TechSubcategory.fromDbValue(item.subcategory).label);
        }
        if (brand != null && brand.isNotEmpty) {
          parts.add(model != null && model.isNotEmpty ? '$brand $model' : brand);
        } else if (model != null && model.isNotEmpty) {
          parts.add(model);
        }
        final warranty = warrantySubtitle(
          item.metadata?['warranty_end']?.toString(),
        );
        if (warranty != null) parts.add(warranty);
        return parts.isEmpty ? null : parts.join(' · ');
      case CollectionCategory.miniature:
        final parts = <String>[];
        if (item.subcategory != null) {
          parts.add(MiniatureSystem.fromDbValue(item.subcategory).shortLabel);
        }
        final faction = item.metadata?['faction']?.toString();
        if (faction != null && faction.isNotEmpty) parts.add(faction);
        final pts = item.metadata?['points'];
        final ptsInt = pts is num
            ? pts.round()
            : int.tryParse(pts?.toString() ?? '');
        if (ptsInt != null && ptsInt > 0) parts.add('$ptsInt pts');
        parts.add(
          PaintStatus.fromDbValue(item.metadata?['paint_status']?.toString())
              .shortLabel,
        );
        return parts.join(' · ');
      case CollectionCategory.sneaker:
        final brand = item.metadata?['brand']?.toString();
        final size = item.metadata?['size_eu']?.toString();
        final wear = SneakerWear.fromDbValue(
          item.metadata?['wear']?.toString(),
        );
        final parts = <String>[
          if (brand != null && brand.isNotEmpty) brand,
          if (size != null && size.isNotEmpty) 'EU $size',
          wear.shortLabel,
        ];
        return parts.isEmpty ? null : parts.join(' · ');
      case CollectionCategory.perfume:
        final brand = item.metadata?['brand']?.toString();
        final conc = item.metadata?['concentration']?.toString();
        final parts = <String>[
          if (brand != null && brand.isNotEmpty) brand,
          if (conc != null && conc.isNotEmpty) conc.toUpperCase(),
        ];
        return parts.isEmpty ? null : parts.join(' · ');
      case CollectionCategory.spirit:
        final parts = <String>[];
        if (item.subcategory != null) {
          parts.add(SpiritKind.fromDbValue(item.subcategory).label);
        }
        final dist = item.metadata?['distillery']?.toString();
        if (dist != null && dist.isNotEmpty) parts.add(dist);
        if (item.metadata?['opened'] == true) parts.add('Ouverte');
        final score = (item.metadata?['tasting_score'] as num?)?.toInt();
        if (score != null && score > 0) parts.add('$score/5');
        return parts.isEmpty ? null : parts.join(' · ');
      case CollectionCategory.figure:
        final parts = <String>[];
        if (item.subcategory != null) {
          parts.add(FigureLine.fromDbValue(item.subcategory).label);
        }
        final character = item.metadata?['character']?.toString();
        if (character != null && character.isNotEmpty) parts.add(character);
        return parts.isEmpty ? null : parts.join(' · ');
      case CollectionCategory.custom:
        return item.metadata?['custom_type_name']?.toString();
      default:
        return null;
    }
  }

  static List<MapEntry<String, String>> detailRows(CollectionItem item) {
    final m = item.metadata ?? {};
    final rows = <MapEntry<String, String>>[];

    switch (item.category) {
      case CollectionCategory.boardgame:
        final year = m['year_published'] ?? m['year'];
        if (year != null && year.toString().isNotEmpty) {
          rows.add(MapEntry('Parution', year.toString()));
        }
        final minAge = m['min_age'];
        if (minAge != null) {
          rows.add(MapEntry('Âge', '$minAge+'));
        }
        break;
      case CollectionCategory.book:
        if ((m['author'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Auteur', m['author'].toString()));
        }
        final yearFr = m['year']?.toString().trim();
        final yearOrig = m['year_original']?.toString().trim();
        if (yearFr != null && yearFr.isNotEmpty) {
          rows.add(MapEntry('Année', yearFr));
        } else if (yearOrig != null && yearOrig.isNotEmpty) {
          rows.add(MapEntry('Parution origine', yearOrig));
        }
        if (item.subcategory != null) {
          rows.add(MapEntry(
            'Type',
            BookSubcategory.fromDbValue(item.subcategory).label,
          ));
        }
        break;
      case CollectionCategory.card:
        if (item.subcategory != null) {
          rows.add(MapEntry(
            'Univers',
            (item.cardSubcategory ?? CardSubcategory.other).label,
          ));
        }
        final block = m['block_name'] ?? m['series_name'];
        if (block != null && block.toString().trim().isNotEmpty) {
          rows.add(MapEntry('Bloc', block.toString().trim()));
        }
        if (m['set_name'] != null && m['set_name'].toString().trim().isNotEmpty) {
          rows.add(MapEntry('Série', m['set_name'].toString().trim()));
        }
        final cardNum = m['card_number'] ?? m['number'];
        final setTotal = m['set_total'];
        if (cardNum != null && cardNum.toString().trim().isNotEmpty) {
          final numLabel = setTotal != null && setTotal.toString().trim().isNotEmpty
              ? '${cardNum.toString().trim()}/${setTotal.toString().trim()}'
              : cardNum.toString().trim();
          rows.add(MapEntry('Numéro', numLabel));
        }
        if (m['rarity'] != null && m['rarity'].toString().trim().isNotEmpty) {
          rows.add(MapEntry('Rareté', m['rarity'].toString().trim()));
        }
        if (m['card_lang'] != null && m['card_lang'].toString().isNotEmpty) {
          rows.add(MapEntry(
            'Langue',
            CardPhysicalLang.label(
              CardPhysicalLang.normalize(m['card_lang'].toString()),
            ),
          ));
        }
        if (m['condition'] != null) {
          rows.add(MapEntry('État', CardCondition.fromDbValue(m['condition'].toString()).label));
        }
        if (m['is_graded'] == true) {
          final company = GradingCompany.fromDbValue(m['grading_company']?.toString()).label;
          final grade = m['grade']?.toString() ?? '?';
          rows.add(MapEntry('Gradation', '$company — $grade'));
        } else {
          rows.add(const MapEntry('Gradation', 'Non gradée'));
        }
        break;
      case CollectionCategory.car:
        if (m['mileage_km'] != null) {
          rows.add(MapEntry('Kilométrage', '${m['mileage_km']} km'));
        }
        if ((m['maintenance_history'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Entretien', m['maintenance_history'].toString()));
        }
        if ((m['logbook'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Carnet de bord', m['logbook'].toString()));
        }
        break;
      case CollectionCategory.stamp:
      case CollectionCategory.coin:
        if ((m['country'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Pays', m['country'].toString()));
        }
        if ((m['mint'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Atelier de frappe', m['mint'].toString()));
        }
        if ((m['rarity_tirage'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Tirage / rareté', m['rarity_tirage'].toString()));
        }
        break;
      case CollectionCategory.media:
        final artist = (m['artist']?.toString() ?? '')
            .replaceFirst(RegExp(r'\*+$'), '')
            .replaceFirst(RegExp(r'\s*\(\d+\)\s*$'), '')
            .trim();
        if (artist.isNotEmpty) {
          rows.add(MapEntry('Artiste', artist));
        }
        rows.add(MapEntry(
          'Format',
          MediaFormat.fromDbValue(m['format']?.toString()).label,
        ));
        if ((m['year']?.toString() ?? '').isNotEmpty) {
          rows.add(MapEntry('Année', m['year'].toString()));
        }
        rows.add(MapEntry(
          'Pressage',
          PressingType.fromDbValue(m['pressing']?.toString()).longLabel,
        ));
        if ((m['rpm']?.toString() ?? '').isNotEmpty) {
          rows.add(MapEntry('Vitesse', m['rpm'].toString()));
        }
        // N’affiche « Édition limitée » que si Oui (évite le « i → Non » bizarre).
        if (m['limited_edition'] == true) {
          rows.add(const MapEntry('Édition limitée', 'Oui'));
        }
        if ((m['disc_color'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Couleur du disque', m['disc_color'].toString()));
        }
        if ((m['barcode'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('EAN / ISBN', m['barcode'].toString()));
        }
        if ((m['catalog_number'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('N° catalogue', m['catalog_number'].toString()));
        }
        if ((m['label'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Label', m['label'].toString()));
        }
        final mediaGrade = (m['media_condition']?.toString() ?? '').trim();
        final sleeveGrade = (m['sleeve_condition']?.toString() ?? '').trim();
        if (mediaGrade.isNotEmpty || sleeveGrade.isNotEmpty) {
          rows.add(
            MapEntry(
              'État Discogs',
              [
                if (mediaGrade.isNotEmpty) 'Média $mediaGrade',
                if (sleeveGrade.isNotEmpty) 'Poche $sleeveGrade',
              ].join(' · '),
            ),
          );
        }
        break;
      case CollectionCategory.lego:
        if ((m['set_number'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('N° de set', m['set_number'].toString()));
        }
        if (m['piece_count'] != null) {
          rows.add(MapEntry('Pièces', m['piece_count'].toString()));
        }
        final progress = m['build_progress'];
        final progressInt = progress is num
            ? progress.round()
            : int.tryParse('$progress');
        if (progressInt != null) {
          rows.add(MapEntry('Monté', '$progressInt %'));
        } else {
          rows.add(MapEntry('Monté', m['is_built'] == true ? 'Oui' : 'Non'));
        }
        rows.add(MapEntry('Boîte', m['box_included'] == true ? 'Oui' : 'Non'));
        break;
      case CollectionCategory.watch:
        if ((m['brand'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Marque', m['brand'].toString()));
        }
        if ((m['model'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Modèle', m['model'].toString()));
        }
        if ((m['reference'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Référence', m['reference'].toString()));
        }
        if ((m['year'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Année', m['year'].toString()));
        }
        break;
      case CollectionCategory.videogame:
        if ((m['platform'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Plateforme', m['platform'].toString()));
        }
        if ((m['year'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Année', m['year'].toString()));
        }
        final hours = videogameHoursPlayed(m);
        if (hours != null && hours > 0) {
          rows.add(MapEntry('Heures', hours.toString()));
        }
        final sessions = videogamePlaySessions(m);
        if (sessions > 0) {
          rows.add(MapEntry('Sessions', '$sessions'));
        }
        break;
      case CollectionCategory.movie:
        rows.add(MapEntry(
          'Support',
          MoviePhysicalFormat.fromDbValue(m['physical_format']?.toString())
              .label,
        ));
        rows.add(MapEntry(
          'Visionnage',
          MovieWatchStatus.fromDbValue(m['watch_status']?.toString()).label,
        ));
        if ((m['year'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Année', m['year'].toString()));
        }
        if ((m['director'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Réalisateur', m['director'].toString()));
        }
        break;
      case CollectionCategory.tech:
        if (item.subcategory != null) {
          rows.add(MapEntry(
            'Univers',
            TechSubcategory.fromDbValue(item.subcategory).label,
          ));
        }
        if ((m['brand'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Marque', m['brand'].toString()));
        }
        if ((m['model'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Modèle', m['model'].toString()));
        }
        if ((m['device_kind'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Type', _techDeviceKindLabel(m['device_kind'].toString())));
        }
        if (m['platform'] != null && m['platform'].toString().isNotEmpty) {
          rows.add(MapEntry('Plateforme', m['platform'].toString()));
        }
        if (m['battery_hours'] != null) {
          rows.add(MapEntry('Autonomie', '${m['battery_hours']} h'));
        }
        if (m['noise_cancelling'] == true) {
          rows.add(const MapEntry('Réduction de bruit', 'Oui'));
        }
        if (m['storage_gb'] != null) {
          rows.add(MapEntry('Stockage', '${m['storage_gb']} Go'));
        }
        if (m['screen_inches'] != null) {
          rows.add(MapEntry('Écran', '${m['screen_inches']}"'));
        }
        if ((m['panel_type'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Dalle', m['panel_type'].toString().toUpperCase()));
        }
        if ((m['merchant'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Marchand', m['merchant'].toString()));
        }
        if ((m['warranty_end'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry(
            'Fin de garantie',
            warrantySubtitle(m['warranty_end'].toString()) ??
                m['warranty_end'].toString(),
          ));
        }
        break;
      case CollectionCategory.miniature:
        if (item.subcategory != null) {
          rows.add(MapEntry(
            'Univers',
            MiniatureSystem.fromDbValue(item.subcategory).label,
          ));
        }
        if ((m['faction'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Faction', m['faction'].toString()));
        }
        if ((m['unit_type'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Type', m['unit_type'].toString()));
        }
        final pts = m['points'];
        final ptsInt = pts is num
            ? pts.round()
            : int.tryParse(pts?.toString() ?? '');
        if (ptsInt != null && ptsInt > 0) {
          rows.add(MapEntry('Points', '$ptsInt'));
        }
        rows.add(MapEntry(
          'Peinture',
          PaintStatus.fromDbValue(m['paint_status']?.toString()).label,
        ));
        break;
      case CollectionCategory.sneaker:
        if ((m['brand'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Marque', m['brand'].toString()));
        }
        if ((m['model'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Modèle', m['model'].toString()));
        }
        if ((m['colorway'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Colorway', m['colorway'].toString()));
        }
        if ((m['size_eu'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Pointure EU', m['size_eu'].toString()));
        }
        rows.add(MapEntry(
          'Usure',
          SneakerWear.fromDbValue(m['wear']?.toString()).label,
        ));
        break;
      case CollectionCategory.perfume:
        if ((m['brand'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Maison', m['brand'].toString()));
        }
        if ((m['concentration'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry(
            'Concentration',
            m['concentration'].toString().toUpperCase(),
          ));
        }
        if (m['size_ml'] != null) {
          rows.add(MapEntry('Volume', '${m['size_ml']} ml'));
        }
        if ((m['notes'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Notes', m['notes'].toString()));
        }
        break;
      case CollectionCategory.spirit:
        if (item.subcategory != null) {
          rows.add(MapEntry(
            'Type',
            SpiritKind.fromDbValue(item.subcategory).label,
          ));
        }
        if ((m['distillery'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Distillerie', m['distillery'].toString()));
        }
        if (m['age_years'] != null) {
          rows.add(MapEntry('Âge', '${m['age_years']} ans'));
        }
        if (m['abv'] != null) {
          rows.add(MapEntry('ABV', '${m['abv']} %'));
        }
        rows.add(MapEntry('Ouverte', m['opened'] == true ? 'Oui' : 'Non'));
        final tastingScore = (m['tasting_score'] as num?)?.toInt();
        if (tastingScore != null && tastingScore > 0) {
          rows.add(MapEntry('Dégustation', '$tastingScore/5'));
        }
        if ((m['tasting_notes'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Notes dégustation', m['tasting_notes'].toString()));
        }
        break;
      case CollectionCategory.figure:
        if (item.subcategory != null) {
          rows.add(MapEntry(
            'Ligne',
            FigureLine.fromDbValue(item.subcategory).label,
          ));
        }
        if ((m['character'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Personnage', m['character'].toString()));
        }
        if ((m['scale'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Échelle', m['scale'].toString()));
        }
        if ((m['manufacturer'] as String?)?.isNotEmpty == true) {
          rows.add(MapEntry('Fabricant', m['manufacturer'].toString()));
        }
        break;
      default:
        break;
    }
    return rows;
  }

  static String _techDeviceKindLabel(String kind) => switch (kind) {
        'headphone' => 'Casque',
        'earbud' => 'Écouteurs',
        'speaker' => 'Enceinte',
        'turntable' => 'Platine',
        'console' => 'Console',
        'controller' => 'Manette',
        'vr' => 'Casque VR',
        'mouse' => 'Souris',
        'keyboard' => 'Clavier',
        'headset' => 'Casque gaming',
        'smartphone' => 'Smartphone',
        'tablet' => 'Tablette',
        'smartwatch' => 'Montre connectée',
        'tv' => 'Téléviseur',
        'projector' => 'Projecteur',
        'stream_box' => 'Box TV',
        _ => kind,
      };
}
