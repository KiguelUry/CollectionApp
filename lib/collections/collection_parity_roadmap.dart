import '../models/collection_category.dart';

/// Matrice de parité : ce que chaque catégorie doit aligner sur
/// **Livres** + **Jeux de société** (références matures).
///
/// Utilisé pour orchestrer le backlog des autres collections sans
/// reinventer un hub / wishlist / social / lieux à chaque fois.
enum CollectionParityFeature {
  hubScreen,
  discoverSearch,
  wishlist,
  whereabouts,
  groupShare,
  socialActivity,
  ratingsNotes,
  duplicatesCopies,
  categorySpecific,
}

/// État d'implémentation pour une feature × catégorie.
enum ParityStatus {
  /// Référence à suivre (livres / jeux).
  reference,
  /// Déjà utilisable au quotidien.
  ready,
  /// Esquisse / partiel — à aligner sur le template.
  partial,
  /// Pas commencé.
  todo,
}

class CollectionParityRow {
  final CollectionCategory category;
  final Map<CollectionParityFeature, ParityStatus> features;
  final String nextFocus;

  const CollectionParityRow({
    required this.category,
    required this.features,
    required this.nextFocus,
  });
}

/// Priorité de chantier : films → JV → vinyles → cartes → le reste.
const collectionParityRoadmap = <CollectionParityRow>[
  CollectionParityRow(
    category: CollectionCategory.boardgame,
    features: {
      CollectionParityFeature.hubScreen: ParityStatus.reference,
      CollectionParityFeature.discoverSearch: ParityStatus.reference,
      CollectionParityFeature.wishlist: ParityStatus.reference,
      CollectionParityFeature.whereabouts: ParityStatus.reference,
      CollectionParityFeature.groupShare: ParityStatus.reference,
      CollectionParityFeature.socialActivity: ParityStatus.reference,
      CollectionParityFeature.ratingsNotes: ParityStatus.reference,
      CollectionParityFeature.duplicatesCopies: ParityStatus.reference,
      CollectionParityFeature.categorySpecific: ParityStatus.reference,
    },
    nextFocus: 'Référence — parties, BGG, exemplaires.',
  ),
  CollectionParityRow(
    category: CollectionCategory.book,
    features: {
      CollectionParityFeature.hubScreen: ParityStatus.reference,
      CollectionParityFeature.discoverSearch: ParityStatus.reference,
      CollectionParityFeature.wishlist: ParityStatus.reference,
      CollectionParityFeature.whereabouts: ParityStatus.partial,
      CollectionParityFeature.groupShare: ParityStatus.ready,
      CollectionParityFeature.socialActivity: ParityStatus.ready,
      CollectionParityFeature.ratingsNotes: ParityStatus.ready,
      CollectionParityFeature.duplicatesCopies: ParityStatus.ready,
      CollectionParityFeature.categorySpecific: ParityStatus.reference,
    },
    nextFocus: 'Référence séries / tomes — lieux & prêts à renforcer.',
  ),
  CollectionParityRow(
    category: CollectionCategory.movie,
    features: {
      CollectionParityFeature.hubScreen: ParityStatus.ready,
      CollectionParityFeature.discoverSearch: ParityStatus.partial,
      CollectionParityFeature.wishlist: ParityStatus.ready,
      CollectionParityFeature.whereabouts: ParityStatus.partial,
      CollectionParityFeature.groupShare: ParityStatus.partial,
      CollectionParityFeature.socialActivity: ParityStatus.partial,
      CollectionParityFeature.ratingsNotes: ParityStatus.partial,
      CollectionParityFeature.duplicatesCopies: ParityStatus.todo,
      CollectionParityFeature.categorySpecific: ParityStatus.ready,
    },
    nextFocus: 'Enrichissement réalisateur TMDB + notes amis.',
  ),
  CollectionParityRow(
    category: CollectionCategory.videogame,
    features: {
      CollectionParityFeature.hubScreen: ParityStatus.ready,
      CollectionParityFeature.discoverSearch: ParityStatus.ready,
      CollectionParityFeature.wishlist: ParityStatus.ready,
      CollectionParityFeature.whereabouts: ParityStatus.partial,
      CollectionParityFeature.groupShare: ParityStatus.partial,
      CollectionParityFeature.socialActivity: ParityStatus.partial,
      CollectionParityFeature.ratingsNotes: ParityStatus.partial,
      CollectionParityFeature.duplicatesCopies: ParityStatus.todo,
      CollectionParityFeature.categorySpecific: ParityStatus.ready,
    },
    nextFocus: 'Boîtiers / édition + match notes sur rawg_id.',
  ),
  CollectionParityRow(
    category: CollectionCategory.media,
    features: {
      CollectionParityFeature.hubScreen: ParityStatus.ready,
      CollectionParityFeature.discoverSearch: ParityStatus.partial,
      CollectionParityFeature.wishlist: ParityStatus.ready,
      CollectionParityFeature.whereabouts: ParityStatus.partial,
      CollectionParityFeature.groupShare: ParityStatus.partial,
      CollectionParityFeature.socialActivity: ParityStatus.partial,
      CollectionParityFeature.ratingsNotes: ParityStatus.todo,
      CollectionParityFeature.duplicatesCopies: ParityStatus.todo,
      CollectionParityFeature.categorySpecific: ParityStatus.partial,
    },
    nextFocus: 'Découverte Discogs populaires + état / pressing.',
  ),
  CollectionParityRow(
    category: CollectionCategory.card,
    features: {
      CollectionParityFeature.hubScreen: ParityStatus.partial,
      CollectionParityFeature.discoverSearch: ParityStatus.todo,
      CollectionParityFeature.wishlist: ParityStatus.partial,
      CollectionParityFeature.whereabouts: ParityStatus.todo,
      CollectionParityFeature.groupShare: ParityStatus.partial,
      CollectionParityFeature.socialActivity: ParityStatus.partial,
      CollectionParityFeature.ratingsNotes: ParityStatus.todo,
      CollectionParityFeature.duplicatesCopies: ParityStatus.partial,
      CollectionParityFeature.categorySpecific: ParityStatus.todo,
    },
    nextFocus: 'Sets / extensions + condition + scan API (Pokémon/MTG).',
  ),
];

/// Catégories encore hors matrice détaillée — même template générique.
const collectionParityDeferred = <CollectionCategory>[
  CollectionCategory.car,
  CollectionCategory.stamp,
  CollectionCategory.coin,
  CollectionCategory.lego,
  CollectionCategory.watch,
  CollectionCategory.wildlife,
  CollectionCategory.restaurant,
  CollectionCategory.tech,
  CollectionCategory.custom,
];
