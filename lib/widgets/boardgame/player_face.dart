import 'package:flutter/material.dart';

import '../../models/friend_choice.dart';
import '../../services/friend_service.dart';
import '../../services/player_alias_service.dart';
import '../../services/profile_service.dart';
import '../profile_avatar.dart';

/// Photo de profil d'un joueur relié à un compte.
typedef PlayerPhoto = ({String url, String? accent});

/// Photos par identité (id) : la tienne pour « c'est moi », celles des amis
/// pour les identités liées.
Future<({Map<String, PlayerPhoto> photos, List<FriendChoice> friends})>
    loadPlayerPhotos() async {
  final photos = <String, PlayerPhoto>{};
  var friends = <FriendChoice>[];
  try {
    await PlayerAliasService.instance.ensureLoaded();
    final identities = PlayerAliasService.instance.identities;
    if (identities.any((i) => i.isMe)) {
      try {
        final me = await ProfileService().fetchCurrentProfile();
        final url = me.avatarUrl;
        if (url != null && url.isNotEmpty) {
          for (final i in identities.where((i) => i.isMe)) {
            photos[i.id] = (url: url, accent: me.accentColor);
          }
        }
      } catch (_) {}
    }
    friends = [
        for (final row in await FriendService().fetchFriends())
          FriendChoice.fromFriendRow(row),
    ];
    for (final i in identities.where((i) => i.isLinkedToFriend)) {
        final friend =
            friends.where((f) => f.profileId == i.friendProfileId).firstOrNull;
      final url = friend?.avatarUrl;
      if (url != null && url.isNotEmpty) {
        photos[i.id] = (url: url, accent: friend!.accentColor);
      }
    }
  } catch (_) {}
  return (photos: photos, friends: friends);
}

/// Photo du joueur, sinon un pion à sa couleur.
class PlayerFace extends StatelessWidget {
  final String name;
  final PlayerPhoto? photo;
  final Color color;
  final double size;

  const PlayerFace({
    super.key,
    required this.name,
    required this.photo,
    required this.color,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    final picture = photo;
    if (picture == null) {
      return CustomPaint(
        size: Size.square(size),
        painter: _MeeplePainter(color),
      );
    }
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 2),
      ),
      child: ProfileAvatar(
        avatarUrl: picture.url,
        accentColorHex: picture.accent,
        fallbackInitial: name,
        radius: size / 2 - 2,
      ),
    );
  }
}

/// Le pion en bois des jeux de société.
class _MeeplePainter extends CustomPainter {
  final Color color;

  const _MeeplePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final body = Path()
      ..moveTo(w * .50, h * .32)
      ..cubicTo(w * .66, h * .32, w * .98, h * .44, w * .96, h * .56)
      ..cubicTo(w * .95, h * .66, w * .78, h * .62, w * .72, h * .64)
      ..lineTo(w * .88, h * .92)
      ..quadraticBezierTo(w * .90, h * .97, w * .84, h * .97)
      ..lineTo(w * .63, h * .97)
      ..lineTo(w * .50, h * .76)
      ..lineTo(w * .37, h * .97)
      ..lineTo(w * .16, h * .97)
      ..quadraticBezierTo(w * .10, h * .97, w * .12, h * .92)
      ..lineTo(w * .28, h * .64)
      ..cubicTo(w * .22, h * .62, w * .05, h * .66, w * .04, h * .56)
      ..cubicTo(w * .02, h * .44, w * .34, h * .32, w * .50, h * .32)
      ..close()
      ..addOval(
        Rect.fromCircle(center: Offset(w * .50, h * .20), radius: w * .18),
      );
    canvas.drawShadow(body, Colors.black, 3, false);
    canvas.drawPath(body, Paint()..color = color);
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.white.withValues(alpha: .75),
    );
  }

  @override
  bool shouldRepaint(_MeeplePainter old) => old.color != color;
}
