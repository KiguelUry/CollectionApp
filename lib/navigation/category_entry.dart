import 'package:flutter/material.dart';

import '../models/collection_category.dart';
import '../screens/boardgame/boardgame_collection_screen.dart';
import '../screens/books_collection_screen.dart';
import '../screens/cards_collection_screen.dart';
import '../screens/home_screen.dart';
import '../screens/lego_collection_screen.dart';
import '../screens/media_collection_screen.dart';
import '../screens/movie_collection_screen.dart';
import '../screens/restaurant/restaurant_collection_screen.dart';
import '../screens/videogame_collection_screen.dart';
import '../screens/wildlife/wildlife_collection_screen.dart';

/// Écran d’entrée d’une catégorie depuis l’accueil.
///
/// Les catégories outillées ouvrent leur hub dédié ; les grilles
/// Collection / Wishlist restent des destinations du hub.
Widget collectionCategoryEntryScreen(CollectionCategory category) {
  return switch (category) {
    CollectionCategory.boardgame => const BoardgameCollectionScreen(),
    CollectionCategory.book => const BooksCollectionScreen(),
    CollectionCategory.card => const CardsCollectionScreen(),
    CollectionCategory.media => const MediaCollectionScreen(),
    CollectionCategory.lego => const LegoCollectionScreen(),
    CollectionCategory.videogame => const VideogameCollectionScreen(),
    CollectionCategory.movie => const MovieCollectionScreen(),
    CollectionCategory.watch => const HomeScreen(
      category: CollectionCategory.watch,
      screenTitle: 'Montres',
    ),
    CollectionCategory.wildlife => const WildlifeCollectionScreen(),
    CollectionCategory.restaurant => const RestaurantCollectionScreen(),
    CollectionCategory.tech => const HomeScreen(
      category: CollectionCategory.tech,
      screenTitle: 'High-Tech',
      accentOverride: Color(0xFF3949AB),
    ),
    CollectionCategory.miniature ||
    CollectionCategory.sneaker ||
    CollectionCategory.perfume ||
    CollectionCategory.spirit ||
    CollectionCategory.figure => HomeScreen(
      category: category,
      screenTitle: category.label,
      accentOverride: category.color,
    ),
    _ => HomeScreen(category: category),
  };
}
