import 'package:flutter/material.dart';
import '../models/tech_subcategory.dart';
import '../models/card_physical_lang.dart';
import '../models/card_subcategory.dart';
import '../models/category_metadata.dart';
import '../models/discogs_grade.dart';
import '../models/figure_line.dart';
import '../models/lego_build_kind.dart';
import '../models/miniature_system.dart';
import '../models/movie_watch_status.dart';
import '../models/paint_status.dart';
import '../models/perfume_concentration_bucket.dart';
import '../models/sneaker_brand_family.dart';
import '../models/sneaker_wear.dart';
import '../models/spirit_kind.dart';
import '../models/collection_category.dart';
import '../utils/lego_build_progress.dart';

/// Formulaire des champs spécifiques par catégorie (stockés dans `metadata`).
class CategoryMetadataFields extends StatefulWidget {
  final CollectionCategory category;
  final CardSubcategory? initialCardSubcategory;
  final MediaFormat? initialMediaFormat;
  final LegoBuildKind? initialLegoKind;
  final MiniatureSystem? initialMiniatureSystem;
  final bool lockCardSubcategory;
  final bool lockMediaFormat;
  final bool lockLegoKind;
  final bool lockMiniatureSystem;

  final TechSubcategory? initialTechSubcategory;
  final bool lockTechSubcategory;
  final SneakerBrandFamily? initialSneakerBrandFamily;
  final PerfumeConcentrationBucket? initialPerfumeBucket;
  final SpiritKind? initialSpiritKind;
  final FigureLine? initialFigureLine;
  final bool lockSneakerBrandFamily;
  final bool lockPerfumeBucket;
  final bool lockSpiritKind;
  final bool lockFigureLine;

  const CategoryMetadataFields({
    super.key,
    required this.category,
    this.initialCardSubcategory,
    this.initialMediaFormat,
    this.initialLegoKind,
    this.initialMiniatureSystem,
    this.initialTechSubcategory,
    this.initialSneakerBrandFamily,
    this.initialPerfumeBucket,
    this.initialSpiritKind,
    this.initialFigureLine,
    this.lockCardSubcategory = false,
    this.lockMediaFormat = false,
    this.lockLegoKind = false,
    this.lockMiniatureSystem = false,
    this.lockTechSubcategory = false,
    this.lockSneakerBrandFamily = false,
    this.lockPerfumeBucket = false,
    this.lockSpiritKind = false,
    this.lockFigureLine = false,
  });

  @override
  State<CategoryMetadataFields> createState() => CategoryMetadataFieldsState();
}

class CategoryMetadataFieldsState extends State<CategoryMetadataFields> {
  // Cartes
  late CardSubcategory _cardType =
      widget.initialCardSubcategory ?? CardSubcategory.pokemon;
  CardCondition _condition = CardCondition.nearMint;
  String _cardLang = 'fr';
  bool _isGraded = false;
  GradingCompany _gradingCompany = GradingCompany.psa;
  final _gradeController = TextEditingController();

  // Voiture
  final _mileageController = TextEditingController();
  final _maintenanceController = TextEditingController();
  final _logbookController = TextEditingController();

  // Timbres / monnaies
  final _countryController = TextEditingController();
  final _mintController = TextEditingController();
  final _rarityController = TextEditingController();

  // Média
  late MediaFormat _mediaFormat =
      widget.initialMediaFormat ?? MediaFormat.vinyl;
  final _discColorController = TextEditingController();
  bool _limitedEdition = false;
  PressingType _pressing = PressingType.original;
  final _barcodeController = TextEditingController();
  DiscogsGrade _mediaCondition = DiscogsGrade.unknown;
  DiscogsGrade _sleeveCondition = DiscogsGrade.unknown;

  // Lego
  late LegoBuildKind _legoKind =
      widget.initialLegoKind ?? LegoBuildKind.lego;
  final _setNumberController = TextEditingController();
  final _pieceCountController = TextEditingController();
  double _buildProgress = 0;
  bool _boxIncluded = true;

  // Montres
  final _watchBrandController = TextEditingController();
  final _watchModelController = TextEditingController();
  final _watchRefController = TextEditingController();
  final _watchYearController = TextEditingController();

  // Jeux vidéo
  final _gamePlatformController = TextEditingController();
  final _gameYearController = TextEditingController();

  // Films
  final _movieYearController = TextEditingController();
  final _movieDirectorController = TextEditingController();
  String _movieKind = 'movie';
  MoviePhysicalFormat _movieFormat = MoviePhysicalFormat.bluray;
  MovieWatchStatus _movieWatchStatus = MovieWatchStatus.toWatch;
  final _gameHoursController = TextEditingController();

  // High-Tech
  late TechSubcategory _techSub =
      widget.initialTechSubcategory ?? TechSubcategory.audio;
  final _techBrandController = TextEditingController();
  final _techModelController = TextEditingController();
  final _techPlatformController = TextEditingController();
  final _techBatteryController = TextEditingController();
  final _techStorageController = TextEditingController();
  final _techScreenController = TextEditingController();
  String _techDeviceKind = 'headphone';
  String _techPanelType = 'oled';
  bool _techNoiseCancelling = false;

  // Miniatures / Warhammer
  late MiniatureSystem _miniSystem =
      widget.initialMiniatureSystem ?? MiniatureSystem.wh40k;
  PaintStatus _paintStatus = PaintStatus.unassembled;
  final _factionController = TextEditingController();
  final _unitTypeController = TextEditingController();
  final _pointsController = TextEditingController();

  // Sneakers
  late final TextEditingController _sneakerBrandController =
      TextEditingController(
    text: widget.initialSneakerBrandFamily?.hintBrand ?? '',
  );
  final _sneakerModelController = TextEditingController();
  final _sneakerColorwayController = TextEditingController();
  final _sneakerSizeController = TextEditingController();
  SneakerWear _sneakerWear = SneakerWear.deadstock;

  // Parfums
  final _perfumeBrandController = TextEditingController();
  final _perfumeNotesController = TextEditingController();
  final _perfumeSizeController = TextEditingController();
  late String _perfumeConcentration =
      widget.initialPerfumeBucket?.defaultConcentration ?? 'edp';

  // Spiritueux
  late SpiritKind _spiritKind =
      widget.initialSpiritKind ?? SpiritKind.whisky;
  final _distilleryController = TextEditingController();
  final _spiritAgeController = TextEditingController();
  final _abvController = TextEditingController();
  final _tastingNotesController = TextEditingController();
  bool _spiritOpened = false;
  int _tastingScore = 0;

  // Figurines
  late FigureLine _figureLine =
      widget.initialFigureLine ?? FigureLine.hotToys;
  final _figureCharacterController = TextEditingController();
  final _figureScaleController = TextEditingController();
  final _figureMakerController = TextEditingController();

  @override
  void dispose() {
    _gradeController.dispose();
    _mileageController.dispose();
    _maintenanceController.dispose();
    _logbookController.dispose();
    _countryController.dispose();
    _mintController.dispose();
    _rarityController.dispose();
    _discColorController.dispose();
    _barcodeController.dispose();
    _setNumberController.dispose();
    _pieceCountController.dispose();
    _watchBrandController.dispose();
    _watchModelController.dispose();
    _watchRefController.dispose();
    _watchYearController.dispose();
    _gamePlatformController.dispose();
    _gameYearController.dispose();
    _gameHoursController.dispose();
    _movieYearController.dispose();
    _movieDirectorController.dispose();
    _techBrandController.dispose();
    _techModelController.dispose();
    _techPlatformController.dispose();
    _techBatteryController.dispose();
    _techStorageController.dispose();
    _techScreenController.dispose();
    _factionController.dispose();
    _unitTypeController.dispose();
    _pointsController.dispose();
    _sneakerBrandController.dispose();
    _sneakerModelController.dispose();
    _sneakerColorwayController.dispose();
    _sneakerSizeController.dispose();
    _perfumeBrandController.dispose();
    _perfumeNotesController.dispose();
    _perfumeSizeController.dispose();
    _distilleryController.dispose();
    _spiritAgeController.dispose();
    _abvController.dispose();
    _tastingNotesController.dispose();
    _figureCharacterController.dispose();
    _figureScaleController.dispose();
    _figureMakerController.dispose();
    super.dispose();
  }

  String? get subcategory {
    if (widget.category == CollectionCategory.card) {
      return _cardType.storageDbValue;
    }
    if (widget.category == CollectionCategory.tech) return _techSub.dbValue;
    if (widget.category == CollectionCategory.miniature) {
      return _miniSystem.dbValue;
    }
    if (widget.category == CollectionCategory.spirit) return _spiritKind.dbValue;
    if (widget.category == CollectionCategory.figure) return _figureLine.dbValue;
    return null;
  }

  Map<String, dynamic> _techMetadataBase() {
    return {
      if (_techBrandController.text.trim().isNotEmpty)
        'brand': _techBrandController.text.trim(),
      if (_techModelController.text.trim().isNotEmpty)
        'model': _techModelController.text.trim(),
      'device_kind': _techDeviceKind,
    };
  }

  Map<String, dynamic> buildMetadata() {
    switch (widget.category) {
      case CollectionCategory.card:
        return {
          'condition': _condition.dbValue,
          'is_graded': _isGraded,
          'card_universe': _cardType.dbValue,
          'card_lang': _cardLang,
          if (_isGraded) ...{
            'grading_company': _gradingCompany.dbValue,
            'grade': _gradeController.text.trim(),
          },
        };
      case CollectionCategory.car:
        return {
          if (_mileageController.text.trim().isNotEmpty)
            'mileage_km': int.tryParse(_mileageController.text.trim()),
          if (_maintenanceController.text.trim().isNotEmpty)
            'maintenance_history': _maintenanceController.text.trim(),
          if (_logbookController.text.trim().isNotEmpty)
            'logbook': _logbookController.text.trim(),
        };
      case CollectionCategory.stamp:
      case CollectionCategory.coin:
        return {
          if (_countryController.text.trim().isNotEmpty)
            'country': _countryController.text.trim(),
          if (_mintController.text.trim().isNotEmpty)
            'mint': _mintController.text.trim(),
          if (_rarityController.text.trim().isNotEmpty)
            'rarity_tirage': _rarityController.text.trim(),
        };
      case CollectionCategory.media:
        return {
          'format': _mediaFormat.dbValue,
          if (_discColorController.text.trim().isNotEmpty)
            'disc_color': _discColorController.text.trim(),
          'limited_edition': _limitedEdition,
          'pressing': _pressing.dbValue,
          if (_barcodeController.text.trim().isNotEmpty)
            'barcode': _barcodeController.text.trim(),
          if (_mediaCondition != DiscogsGrade.unknown)
            'media_condition': _mediaCondition.dbValue,
          if (_sleeveCondition != DiscogsGrade.unknown)
            'sleeve_condition': _sleeveCondition.dbValue,
        };
      case CollectionCategory.lego:
        return {
          'lego_kind': _legoKind.dbValue,
          if (_setNumberController.text.trim().isNotEmpty)
            'set_number': _setNumberController.text.trim(),
          if (_pieceCountController.text.trim().isNotEmpty)
            'piece_count': int.tryParse(_pieceCountController.text.trim()),
          ...legoBuildMetadataPatch(_buildProgress.round()),
          'box_included': _boxIncluded,
        };
      case CollectionCategory.watch:
        return {
          if (_watchBrandController.text.trim().isNotEmpty)
            'brand': _watchBrandController.text.trim(),
          if (_watchModelController.text.trim().isNotEmpty)
            'model': _watchModelController.text.trim(),
          if (_watchRefController.text.trim().isNotEmpty)
            'reference': _watchRefController.text.trim(),
          if (_watchYearController.text.trim().isNotEmpty)
            'year': _watchYearController.text.trim(),
        };
      case CollectionCategory.videogame:
        return {
          if (_gamePlatformController.text.trim().isNotEmpty)
            'platform': _gamePlatformController.text.trim(),
          if (_gameYearController.text.trim().isNotEmpty)
            'year': _gameYearController.text.trim(),
          if (_gameHoursController.text.trim().isNotEmpty)
            'hours_played': double.tryParse(
              _gameHoursController.text.trim().replaceAll(',', '.'),
            ),
        };
      case CollectionCategory.movie:
        return {
          'media_kind': _movieKind,
          'physical_format': _movieFormat.dbValue,
          'watch_status': _movieWatchStatus.dbValue,
          if (_movieYearController.text.trim().isNotEmpty)
            'year': _movieYearController.text.trim(),
          if (_movieDirectorController.text.trim().isNotEmpty)
            'director': _movieDirectorController.text.trim(),
        };
      case CollectionCategory.tech:
        return switch (_techSub) {
          TechSubcategory.audio => {
              ..._techMetadataBase(),
              if (_techBatteryController.text.trim().isNotEmpty)
                'battery_hours':
                    int.tryParse(_techBatteryController.text.trim()),
              'noise_cancelling': _techNoiseCancelling,
            },
          TechSubcategory.gaming => {
              ..._techMetadataBase(),
              if (_techPlatformController.text.trim().isNotEmpty)
                'platform': _techPlatformController.text.trim(),
            },
          TechSubcategory.mobile => {
              ..._techMetadataBase(),
              if (_techStorageController.text.trim().isNotEmpty)
                'storage_gb': int.tryParse(_techStorageController.text.trim()),
            },
          TechSubcategory.tvVideo => {
              ..._techMetadataBase(),
              if (_techScreenController.text.trim().isNotEmpty)
                'screen_inches':
                    int.tryParse(_techScreenController.text.trim()),
              'panel_type': _techPanelType,
            },
        };
      case CollectionCategory.miniature:
        return {
          'paint_status': _paintStatus.dbValue,
          if (_factionController.text.trim().isNotEmpty)
            'faction': _factionController.text.trim(),
          if (_unitTypeController.text.trim().isNotEmpty)
            'unit_type': _unitTypeController.text.trim(),
          if (_pointsController.text.trim().isNotEmpty)
            'points': int.tryParse(_pointsController.text.trim()),
        };
      case CollectionCategory.sneaker:
        return {
          if (_sneakerBrandController.text.trim().isNotEmpty)
            'brand': _sneakerBrandController.text.trim(),
          if (_sneakerModelController.text.trim().isNotEmpty)
            'model': _sneakerModelController.text.trim(),
          if (_sneakerColorwayController.text.trim().isNotEmpty)
            'colorway': _sneakerColorwayController.text.trim(),
          if (_sneakerSizeController.text.trim().isNotEmpty)
            'size_eu': _sneakerSizeController.text.trim(),
          'wear': _sneakerWear.dbValue,
        };
      case CollectionCategory.perfume:
        return {
          if (_perfumeBrandController.text.trim().isNotEmpty)
            'brand': _perfumeBrandController.text.trim(),
          'concentration': _perfumeConcentration,
          if (_perfumeSizeController.text.trim().isNotEmpty)
            'size_ml': int.tryParse(_perfumeSizeController.text.trim()),
          if (_perfumeNotesController.text.trim().isNotEmpty)
            'notes': _perfumeNotesController.text.trim(),
        };
      case CollectionCategory.spirit:
        return {
          if (_distilleryController.text.trim().isNotEmpty)
            'distillery': _distilleryController.text.trim(),
          if (_spiritAgeController.text.trim().isNotEmpty)
            'age_years': int.tryParse(_spiritAgeController.text.trim()),
          if (_abvController.text.trim().isNotEmpty)
            'abv': double.tryParse(
              _abvController.text.trim().replaceAll(',', '.'),
            ),
          'opened': _spiritOpened,
          if (_tastingNotesController.text.trim().isNotEmpty)
            'tasting_notes': _tastingNotesController.text.trim(),
          if (_tastingScore > 0) 'tasting_score': _tastingScore,
        };
      case CollectionCategory.figure:
        return {
          if (_figureCharacterController.text.trim().isNotEmpty)
            'character': _figureCharacterController.text.trim(),
          if (_figureScaleController.text.trim().isNotEmpty)
            'scale': _figureScaleController.text.trim(),
          if (_figureMakerController.text.trim().isNotEmpty)
            'manufacturer': _figureMakerController.text.trim(),
        };
      default:
        return {};
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: switch (widget.category) {
        CollectionCategory.card => _cardFields(),
        CollectionCategory.car => _carFields(),
        CollectionCategory.stamp || CollectionCategory.coin => _numismaticFields(),
        CollectionCategory.media => _mediaFields(),
        CollectionCategory.lego => _legoFields(),
        CollectionCategory.watch => _watchFields(),
        CollectionCategory.videogame => _gameFields(),
        CollectionCategory.movie => _movieFields(),
        CollectionCategory.tech => _techFields(),
        CollectionCategory.miniature => _miniatureFields(),
        CollectionCategory.sneaker => _sneakerFields(),
        CollectionCategory.perfume => _perfumeFields(),
        CollectionCategory.spirit => _spiritFields(),
        CollectionCategory.figure => _figureFields(),
        _ => const [],
      },
    );
  }

  List<Widget> _cardFields() => [
        if (widget.lockCardSubcategory)
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Univers'),
            child: Text(_cardType.label),
          )
        else
          DropdownButtonFormField<CardSubcategory>(
            initialValue: _cardType,
            decoration: const InputDecoration(labelText: 'Univers / série'),
            items: CardSubcategory.values
                .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                .toList(),
            onChanged: (v) => setState(() => _cardType = v ?? _cardType),
          ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _cardLang,
          decoration: const InputDecoration(labelText: 'Langue de la carte'),
          items: [
            for (final lang in CardPhysicalLang.all)
              DropdownMenuItem(
                value: lang,
                child: Text(CardPhysicalLang.label(lang)),
              ),
          ],
          onChanged: (v) => setState(() => _cardLang = v ?? _cardLang),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<CardCondition>(
          initialValue: _condition,
          decoration: const InputDecoration(labelText: 'État'),
          items: CardCondition.values
              .map((c) => DropdownMenuItem(value: c, child: Text(c.label)))
              .toList(),
          onChanged: (v) => setState(() => _condition = v ?? _condition),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Carte gradée'),
          value: _isGraded,
          onChanged: (v) => setState(() => _isGraded = v),
        ),
        if (_isGraded) ...[
          DropdownButtonFormField<GradingCompany>(
            initialValue: _gradingCompany,
            decoration: const InputDecoration(labelText: 'Société'),
            items: GradingCompany.values
                .map((g) => DropdownMenuItem(value: g, child: Text(g.label)))
                .toList(),
            onChanged: (v) => setState(() => _gradingCompany = v ?? _gradingCompany),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _gradeController,
            decoration: const InputDecoration(
              labelText: 'Note (ex: 10, 9.5)',
            ),
          ),
        ],
      ];

  List<Widget> _carFields() => [
        TextField(
          controller: _mileageController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Kilométrage (km)',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _maintenanceController,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Historique d\'entretien',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _logbookController,
          maxLines: 2,
          decoration: const InputDecoration(labelText: 'Carnet de bord'),
        ),
      ];

  List<Widget> _numismaticFields() => [
        TextField(
          controller: _countryController,
          decoration: const InputDecoration(labelText: 'Pays d\'origine'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _mintController,
          decoration: const InputDecoration(labelText: 'Atelier de frappe'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _rarityController,
          decoration: const InputDecoration(
            labelText: 'Rareté / tirage',
            hintText: 'ex: 500 exemplaires',
          ),
        ),
      ];

  List<Widget> _mediaFields() => [
        if (widget.lockMediaFormat)
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Format'),
            child: Text(_mediaFormat.label),
          )
        else
          DropdownButtonFormField<MediaFormat>(
            initialValue: _mediaFormat,
            decoration: const InputDecoration(labelText: 'Format'),
            items: MediaFormat.values
                .map((f) => DropdownMenuItem(value: f, child: Text(f.label)))
                .toList(),
            onChanged: (v) => setState(() => _mediaFormat = v ?? _mediaFormat),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _discColorController,
          decoration: const InputDecoration(
            labelText: 'Couleur du disque',
            hintText: 'ex: Noir, Vinyle coloré',
          ),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Édition limitée'),
          value: _limitedEdition,
          onChanged: (v) => setState(() => _limitedEdition = v),
        ),
        DropdownButtonFormField<PressingType>(
          initialValue: _pressing,
          decoration: const InputDecoration(labelText: 'Pressage'),
          items: PressingType.values
              .map((p) => DropdownMenuItem(value: p, child: Text(p.label)))
              .toList(),
          onChanged: (v) => setState(() => _pressing = v ?? _pressing),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _barcodeController,
          decoration: const InputDecoration(
            labelText: 'Code-barres (manuel)',
            hintText: 'Saisie manuelle du code',
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<DiscogsGrade>(
          initialValue: _mediaCondition,
          decoration: const InputDecoration(labelText: 'État média / sillon'),
          items: [
            for (final g in DiscogsGrade.values)
              DropdownMenuItem(value: g, child: Text(g.label)),
          ],
          onChanged: (v) =>
              setState(() => _mediaCondition = v ?? _mediaCondition),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<DiscogsGrade>(
          initialValue: _sleeveCondition,
          decoration: const InputDecoration(labelText: 'État pochette'),
          items: [
            for (final g in DiscogsGrade.values)
              DropdownMenuItem(value: g, child: Text(g.label)),
          ],
          onChanged: (v) =>
              setState(() => _sleeveCondition = v ?? _sleeveCondition),
        ),
      ];

  List<Widget> _legoFields() => [
        if (widget.lockLegoKind)
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Type'),
            child: Text(_legoKind.label),
          )
        else
          DropdownButtonFormField<LegoBuildKind>(
            initialValue: _legoKind,
            decoration: const InputDecoration(labelText: 'Type'),
            items: LegoBuildKind.values
                .map((k) => DropdownMenuItem(value: k, child: Text(k.label)))
                .toList(),
            onChanged: (v) => setState(() => _legoKind = v ?? _legoKind),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _setNumberController,
          decoration: const InputDecoration(labelText: 'N° de set'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _pieceCountController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Nombre de pièces'),
        ),
        const SizedBox(height: 8),
        Text(
          'Progression montage · ${_buildProgress.round()} %',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Slider(
          value: _buildProgress,
          max: 100,
          divisions: 20,
          label: '${_buildProgress.round()} %',
          onChanged: (v) => setState(() => _buildProgress = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Boîte d\'origine'),
          value: _boxIncluded,
          onChanged: (v) => setState(() => _boxIncluded = v),
        ),
      ];

  List<Widget> _miniatureFields() => [
        if (widget.lockMiniatureSystem)
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Univers'),
            child: Text(_miniSystem.label),
          )
        else
          DropdownButtonFormField<MiniatureSystem>(
            initialValue: _miniSystem,
            decoration: const InputDecoration(labelText: 'Univers'),
            items: MiniatureSystem.values
                .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                .toList(),
            onChanged: (v) => setState(() => _miniSystem = v ?? _miniSystem),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _factionController,
          decoration: const InputDecoration(
            labelText: 'Faction / armée',
            hintText: 'Space Marines, Stormcast…',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _unitTypeController,
          decoration: const InputDecoration(
            labelText: 'Type d’unité',
            hintText: 'Infanterie, véhicule, héros…',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _pointsController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Points (datasheet)',
            hintText: '85',
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<PaintStatus>(
          initialValue: _paintStatus,
          decoration: const InputDecoration(labelText: 'Statut peinture'),
          items: PaintStatus.values
              .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
              .toList(),
          onChanged: (v) => setState(() => _paintStatus = v ?? _paintStatus),
        ),
      ];

  List<Widget> _sneakerFields() => [
        TextField(
          controller: _sneakerBrandController,
          readOnly: widget.lockSneakerBrandFamily &&
              (widget.initialSneakerBrandFamily?.hintBrand.isNotEmpty ?? false),
          decoration: const InputDecoration(labelText: 'Marque'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _sneakerModelController,
          decoration: const InputDecoration(labelText: 'Modèle'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _sneakerColorwayController,
          decoration: const InputDecoration(labelText: 'Colorway'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _sneakerSizeController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Pointure EU'),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<SneakerWear>(
          initialValue: _sneakerWear,
          decoration: const InputDecoration(labelText: 'Usure'),
          items: SneakerWear.values
              .map((w) => DropdownMenuItem(value: w, child: Text(w.label)))
              .toList(),
          onChanged: (v) => setState(() => _sneakerWear = v ?? _sneakerWear),
        ),
      ];

  List<Widget> _perfumeFields() => [
        TextField(
          controller: _perfumeBrandController,
          decoration: const InputDecoration(labelText: 'Maison / marque'),
        ),
        const SizedBox(height: 12),
        if (widget.lockPerfumeBucket)
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Concentration'),
            child: Text(
              PerfumeConcentrationBucket.fromConcentration(_perfumeConcentration)
                  .label,
            ),
          )
        else
          DropdownButtonFormField<String>(
            initialValue: _perfumeConcentration,
            decoration: const InputDecoration(labelText: 'Concentration'),
            items: const [
              DropdownMenuItem(
                value: 'extrait',
                child: Text('Extrait / Parfum'),
              ),
              DropdownMenuItem(value: 'edp', child: Text('Eau de Parfum')),
              DropdownMenuItem(value: 'edt', child: Text('Eau de Toilette')),
              DropdownMenuItem(value: 'edc', child: Text('Cologne / EDC')),
              DropdownMenuItem(value: 'other', child: Text('Autre / décan')),
            ],
            onChanged: (v) => setState(
              () => _perfumeConcentration = v ?? _perfumeConcentration,
            ),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _perfumeSizeController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Volume (ml)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _perfumeNotesController,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Notes',
            hintText: 'Tête / cœur / fond',
          ),
        ),
      ];

  List<Widget> _spiritFields() => [
        if (widget.lockSpiritKind)
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Type'),
            child: Text(_spiritKind.label),
          )
        else
          DropdownButtonFormField<SpiritKind>(
            initialValue: _spiritKind,
            decoration: const InputDecoration(labelText: 'Type'),
            items: SpiritKind.values
                .map((k) => DropdownMenuItem(value: k, child: Text(k.label)))
                .toList(),
            onChanged: (v) => setState(() => _spiritKind = v ?? _spiritKind),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _distilleryController,
          decoration: const InputDecoration(
            labelText: 'Distillerie / domaine',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _spiritAgeController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Âge (ans)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _abvController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Degré (ABV %)'),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Bouteille ouverte'),
          value: _spiritOpened,
          onChanged: (v) => setState(() => _spiritOpened = v),
        ),
        TextField(
          controller: _tastingNotesController,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Notes de dégustation',
            hintText: 'Nez / bouche / finale…',
          ),
        ),
        const SizedBox(height: 8),
        InputDecorator(
          decoration: const InputDecoration(
            labelText: 'Note dégustation /5',
            border: OutlineInputBorder(),
          ),
          child: Row(
            children: [
              for (var s = 1; s <= 5; s++)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(
                    () => _tastingScore = _tastingScore == s ? 0 : s,
                  ),
                  icon: Icon(
                    s <= _tastingScore ? Icons.star : Icons.star_border,
                    color: Colors.amber.shade800,
                  ),
                ),
            ],
          ),
        ),
      ];

  List<Widget> _figureFields() => [
        if (widget.lockFigureLine)
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Ligne'),
            child: Text(_figureLine.label),
          )
        else
          DropdownButtonFormField<FigureLine>(
            initialValue: _figureLine,
            decoration: const InputDecoration(labelText: 'Ligne'),
            items: FigureLine.values
                .map((l) => DropdownMenuItem(value: l, child: Text(l.label)))
                .toList(),
            onChanged: (v) => setState(() => _figureLine = v ?? _figureLine),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _figureCharacterController,
          decoration: const InputDecoration(labelText: 'Personnage'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _figureScaleController,
          decoration: const InputDecoration(
            labelText: 'Échelle',
            hintText: '1/6, 1/7…',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _figureMakerController,
          decoration: const InputDecoration(labelText: 'Fabricant'),
        ),
      ];

  List<Widget> _watchFields() => [
        TextField(
          controller: _watchBrandController,
          decoration: const InputDecoration(labelText: 'Marque'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _watchModelController,
          decoration: const InputDecoration(labelText: 'Modèle'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _watchRefController,
          decoration: const InputDecoration(labelText: 'Référence'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _watchYearController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Année'),
        ),
      ];

  List<Widget> _gameFields() => [
        TextField(
          controller: _gamePlatformController,
          decoration: const InputDecoration(
            labelText: 'Plateforme',
            hintText: 'PS5, Switch, PC…',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _gameYearController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Année de sortie'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _gameHoursController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Heures jouées (optionnel)',
          ),
        ),
      ];

  List<Widget> _movieFields() => [
        DropdownButtonFormField<String>(
          initialValue: _movieKind,
          decoration: const InputDecoration(labelText: 'Type'),
          items: const [
            DropdownMenuItem(value: 'movie', child: Text('Film')),
            DropdownMenuItem(value: 'series', child: Text('Série')),
          ],
          onChanged: (v) => setState(() => _movieKind = v ?? 'movie'),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<MoviePhysicalFormat>(
          initialValue: _movieFormat,
          decoration: const InputDecoration(labelText: 'Support'),
          items: [
            for (final f in MoviePhysicalFormat.values)
              DropdownMenuItem(value: f, child: Text(f.label)),
          ],
          onChanged: (v) =>
              setState(() => _movieFormat = v ?? MoviePhysicalFormat.bluray),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<MovieWatchStatus>(
          initialValue: _movieWatchStatus,
          decoration: const InputDecoration(labelText: 'Visionnage'),
          items: MovieWatchStatus.values
              .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
              .toList(),
          onChanged: (v) =>
              setState(() => _movieWatchStatus = v ?? _movieWatchStatus),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _movieYearController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Année'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _movieDirectorController,
          decoration: const InputDecoration(labelText: 'Réalisateur / créateur'),
        ),
      ];

  List<Widget> _techFields() => [
        if (widget.lockTechSubcategory)
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Univers'),
            child: Text(_techSub.label),
          )
        else
          DropdownButtonFormField<TechSubcategory>(
            initialValue: _techSub,
            decoration: const InputDecoration(labelText: 'Univers'),
            items: TechSubcategory.values
                .map(
                  (s) => DropdownMenuItem(value: s, child: Text(s.label)),
                )
                .toList(),
            onChanged: (v) => setState(() {
              _techSub = v ?? _techSub;
              _techDeviceKind = _defaultDeviceKind(_techSub);
            }),
          ),
        const SizedBox(height: 12),
        ..._techKindSpecificFields(),
        const SizedBox(height: 12),
        TextField(
          controller: _techBrandController,
          decoration: const InputDecoration(labelText: 'Marque'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _techModelController,
          decoration: const InputDecoration(labelText: 'Modèle'),
        ),
      ];

  String _defaultDeviceKind(TechSubcategory sub) => switch (sub) {
        TechSubcategory.audio => 'headphone',
        TechSubcategory.gaming => 'controller',
        TechSubcategory.mobile => 'smartphone',
        TechSubcategory.tvVideo => 'tv',
      };

  List<Widget> _techKindSpecificFields() {
    return switch (_techSub) {
      TechSubcategory.audio => [
          DropdownButtonFormField<String>(
            initialValue: _techDeviceKind,
            decoration: const InputDecoration(labelText: 'Type'),
            items: const [
              DropdownMenuItem(value: 'headphone', child: Text('Casque')),
              DropdownMenuItem(value: 'earbud', child: Text('Écouteurs')),
              DropdownMenuItem(value: 'speaker', child: Text('Enceinte')),
              DropdownMenuItem(value: 'turntable', child: Text('Platine')),
            ],
            onChanged: (v) =>
                setState(() => _techDeviceKind = v ?? _techDeviceKind),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _techBatteryController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Autonomie (h)',
              hintText: 'Optionnel',
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Réduction de bruit active'),
            value: _techNoiseCancelling,
            onChanged: (v) => setState(() => _techNoiseCancelling = v),
          ),
        ],
      TechSubcategory.gaming => [
          DropdownButtonFormField<String>(
            initialValue: _techDeviceKind,
            decoration: const InputDecoration(labelText: 'Type'),
            items: const [
              DropdownMenuItem(value: 'console', child: Text('Console')),
              DropdownMenuItem(value: 'controller', child: Text('Manette')),
              DropdownMenuItem(value: 'vr', child: Text('Casque VR')),
              DropdownMenuItem(value: 'mouse', child: Text('Souris')),
              DropdownMenuItem(value: 'keyboard', child: Text('Clavier')),
              DropdownMenuItem(value: 'headset', child: Text('Casque gaming')),
              DropdownMenuItem(value: 'other', child: Text('Autre')),
            ],
            onChanged: (v) =>
                setState(() => _techDeviceKind = v ?? _techDeviceKind),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _techPlatformController,
            decoration: const InputDecoration(
              labelText: 'Plateforme / usage',
              hintText: 'PS5, PC, Xbox…',
            ),
          ),
        ],
      TechSubcategory.mobile => [
          DropdownButtonFormField<String>(
            initialValue: _techDeviceKind,
            decoration: const InputDecoration(labelText: 'Type'),
            items: const [
              DropdownMenuItem(value: 'smartphone', child: Text('Smartphone')),
              DropdownMenuItem(value: 'tablet', child: Text('Tablette')),
              DropdownMenuItem(
                value: 'smartwatch',
                child: Text('Montre connectée'),
              ),
            ],
            onChanged: (v) =>
                setState(() => _techDeviceKind = v ?? _techDeviceKind),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _techStorageController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Stockage (Go)',
              hintText: '128, 256…',
            ),
          ),
        ],
      TechSubcategory.tvVideo => [
          DropdownButtonFormField<String>(
            initialValue: _techDeviceKind,
            decoration: const InputDecoration(labelText: 'Type'),
            items: const [
              DropdownMenuItem(value: 'tv', child: Text('Téléviseur')),
              DropdownMenuItem(value: 'projector', child: Text('Projecteur')),
              DropdownMenuItem(value: 'stream_box', child: Text('Box TV')),
            ],
            onChanged: (v) =>
                setState(() => _techDeviceKind = v ?? _techDeviceKind),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _techScreenController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Taille écran (pouces)',
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _techPanelType,
            decoration: const InputDecoration(labelText: 'Dalle / technologie'),
            items: const [
              DropdownMenuItem(value: 'oled', child: Text('OLED')),
              DropdownMenuItem(value: 'qled', child: Text('QLED')),
              DropdownMenuItem(value: 'led', child: Text('LED')),
              DropdownMenuItem(value: 'other', child: Text('Autre')),
            ],
            onChanged: (v) => setState(() => _techPanelType = v ?? _techPanelType),
          ),
        ],
    };
  }
}
