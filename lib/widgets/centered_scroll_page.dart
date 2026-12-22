import 'package:flutter/material.dart';

import '../theme/paloma_surface.dart';
import 'centered_content_container.dart';

/// Liste pleine largeur dont le contenu est borné à 1200 px.
///
/// Le [ListView] enveloppe le [CenteredContentContainer] pour que la
/// molette PC fonctionne aussi dans les marges latérales.
class CenteredScrollPage extends StatelessWidget {
  const CenteredScrollPage({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 32),
    this.physics,
    this.controller,
  });

  final List<Widget> children;
  final EdgeInsets padding;
  final ScrollPhysics? physics;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: controller,
      physics: physics ?? const AlwaysScrollableScrollPhysics(),
      children: [
        CenteredContentContainer(
          maxWidth: PalomaSurface.maxContentWidth,
          child: Padding(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    );
  }
}
